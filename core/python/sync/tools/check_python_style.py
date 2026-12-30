"""Static Python style checker: what ruff and mypy do not see.

Managed Harness file: do not edit in the project.

Checks P5 (only `import *`), P7, P11, P12, P24, P25, P32 (`docs/engineering/code-style-python.md`)
and C1 (`code-principles.md`);
does not change the disk. Run: `python tools/check_python_style.py [paths...] [--summary]`; Python 3.12+.
Without paths it checks the current directory. Exit code: 0 — no findings, 1 — findings, 2 — argument error.
"""

import argparse
import ast
import sys
from collections.abc import Callable, Iterable, Iterator
from dataclasses import dataclass
from pathlib import Path

DEFAULT_ROOT = Path(".")
SKIPPED_DIRECTORY_NAMES = frozenset({".git", ".venv", "__pycache__", "generated", "node_modules"})  # generated — P6
MAX_MODULE_LINES = 500  # P24
MAX_FUNCTION_LINES = 40  # P12
MAX_NESTING_DEPTH = 2  # P12
MAX_INDEX_LOOP_LINES = 3  # P11: exception for `i` in a short loop
INDEX_NAME = "i"
MAX_SHORT_NAME_LENGTH = 2  # P11
RULE_ORDER = ("SYNTAX", "P5", "P7", "P11", "P12", "P24", "P25", "P32", "C1")
SELF_NAMES = frozenset({"self", "cls"})
FORBIDDEN_CALLS = frozenset({"sys.path.insert", "sys.path.append"})
EXEMPT_DECORATORS = frozenset({"fixture", "property", "cached_property", "setter", "getter", "deleter"})
NUMBER_TYPES = (int, float, complex)

FunctionNode = ast.FunctionDef | ast.AsyncFunctionDef
FOR_TYPES = (ast.For, ast.AsyncFor)
TRY_TYPES = (ast.Try, ast.TryStar)
CONTROL_TYPES = (ast.If, ast.For, ast.AsyncFor, ast.While, ast.With, ast.AsyncWith, ast.Try, ast.TryStar)
SIMPLE_LEAF_TYPES = (ast.Name, ast.Constant, ast.Lambda)
LITERAL_SEQUENCE_TYPES = (ast.List, ast.Tuple, ast.Set)
ATTRIBUTE_LIKE_TYPES = (ast.Attribute, ast.Starred)
UNARY_ACTION_TYPES = (ast.Not, ast.Invert, ast.USub)
INDEX_ARITHMETIC_TYPES = (ast.Add, ast.Sub, ast.Mult, ast.Div, ast.FloorDiv, ast.Mod)

BANNED_NAME_MESSAGES = {
    "df": "name `df` is forbidden: name the table by what its rows hold (`order_rows`) or `table`",
    "y": "name `y` is forbidden: name the measured value by meaning (`actual_minutes`)",
    "y_hat": "name `y_hat` is forbidden: name the predicted value by meaning (`predicted_minutes`)",
}

# The first word of a function name must be one of these verbs (C1). Vague `process`, `handle`, `do` are left out.
ALLOWED_VERB_TEXT = (
    "add append apply assert build can check close collect compare compute configure contains convert count create "
    "decode delete describe detect draw drop encode ensure estimate evaluate expand extract fill filter find fit "
    "flatten format from get group has is iterate join list load locate main make match measure merge next normalize "
    "open parse plot predict prepare print publish rank read remove render report require reset resolve run save scan "
    "score search select send set should skip sort split start stop strip summarize test to train transform update "
    "validate walk write"
)
ALLOWED_VERBS = frozenset(ALLOWED_VERB_TEXT.split())


@dataclass(frozen=True, slots=True)
class Finding:
    """One finding: file, line, rule and message."""

    path: str
    line: int
    rule: str
    message: str


@dataclass(frozen=True, slots=True)
class DefinedName:
    """A name the code introduces (variable, parameter, loop target) and its line."""

    name: str
    line: int


def _walk_functions(tree: ast.Module) -> list[FunctionNode]:
    return [node for node in ast.walk(tree) if isinstance(node, FunctionNode)]


def _list_parameters(args: ast.arguments) -> list[ast.arg]:
    parameters = [*args.posonlyargs, *args.args, *args.kwonlyargs, args.vararg, args.kwarg]
    return [item for item in parameters if item is not None]


def _build_dotted_name(node: ast.expr) -> str | None:
    """Dotted name `a.b.c` for an attribute chain starting at a name; otherwise `None`."""
    parts: list[str] = []
    current = node
    while isinstance(current, ast.Attribute):
        parts.append(current.attr)
        current = current.value
    if not isinstance(current, ast.Name):
        return None
    parts.append(current.id)
    parts.reverse()
    return ".".join(parts)


def _extract_call_name(func: ast.expr) -> str:
    dotted = _build_dotted_name(func)
    if dotted is None and isinstance(func, ast.Attribute):
        return func.attr
    return dotted or "(unnamed)"


def _check_annotations(tree: ast.Module, path: str) -> Iterator[Finding]:
    for node in _walk_functions(tree):
        parameters = _list_parameters(node.args)
        missing = [item for item in parameters if item.annotation is None and item.arg not in SELF_NAMES]
        for parameter in missing:
            message = f"parameter `{parameter.arg}` of function `{node.name}` has no type annotation"
            yield Finding(path, parameter.lineno, "P7", message)
        if node.returns is None:
            message = f"function `{node.name}` has no return annotation"
            yield Finding(path, node.lineno, "P7", message)


def _count_function_lines(node: FunctionNode) -> int:
    """Function length in lines, without the docstring."""
    total = node.end_lineno - node.lineno + 1
    if ast.get_docstring(node, clean=False) is None:
        return total
    docstring = node.body[0]
    docstring_lines = docstring.end_lineno - docstring.lineno + 1
    return total - docstring_lines


def _iterate_child_bodies(statement: ast.stmt) -> Iterator[list[ast.stmt]]:
    """Nested bodies of a control statement; `elif` stays at the level of its `if`."""
    yield statement.body
    if isinstance(statement, TRY_TYPES):
        for handler in statement.handlers:
            yield handler.body
    orelse = getattr(statement, "orelse", [])
    is_elif = isinstance(statement, ast.If) and len(orelse) == 1 and isinstance(orelse[0], ast.If)
    if is_elif:
        yield from _iterate_child_bodies(orelse[0])
    else:
        yield orelse
    yield getattr(statement, "finalbody", [])


def _iterate_deep_statements(statements: list[ast.stmt], depth: int) -> Iterator[ast.stmt]:
    """Control statements deeper than the limit; nested functions are counted separately."""
    for statement in statements:
        if not isinstance(statement, CONTROL_TYPES):
            continue
        inner_depth = depth + 1
        if inner_depth > MAX_NESTING_DEPTH:
            yield statement
            continue
        for body in _iterate_child_bodies(statement):
            yield from _iterate_deep_statements(body, inner_depth)


def _check_function_size(tree: ast.Module, path: str) -> Iterator[Finding]:
    for node in _walk_functions(tree):
        line_count = _count_function_lines(node)
        if line_count > MAX_FUNCTION_LINES:
            message = f"function `{node.name}` has {line_count} lines, limit {MAX_FUNCTION_LINES}"
            yield Finding(path, node.lineno, "P12", message)
        deep_statements = _iterate_deep_statements(node.body, 0)
        deep_statement = next(deep_statements, None)
        if deep_statement is not None:
            message = f"function `{node.name}` nests control statements deeper than {MAX_NESTING_DEPTH}"
            yield Finding(path, deep_statement.lineno, "P12", message)


def _find_exempt_targets(node: ast.AST) -> list[ast.Name]:
    """Names `i` in the target of a short loop (P11 exception); a comprehension body counts as one line."""
    if isinstance(node, ast.comprehension):
        target = node.target
        body_lines = 1
    elif isinstance(node, FOR_TYPES):
        target = node.target
        body_lines = node.body[-1].end_lineno - node.body[0].lineno + 1
    else:
        return []
    if body_lines > MAX_INDEX_LOOP_LINES:
        return []
    names = [item for item in ast.walk(target) if isinstance(item, ast.Name)]
    return [item for item in names if item.id == INDEX_NAME]


def _list_defined_names(node: ast.AST, exempt_keys: set[int]) -> list[DefinedName]:
    """Names the node introduces: variable, function parameters, the `except ... as` variable."""
    if isinstance(node, ast.Name) and isinstance(node.ctx, ast.Store):
        target_key = id(node)
        if target_key in exempt_keys:
            return []
        return [DefinedName(node.id, node.lineno)]
    if isinstance(node, FunctionNode):
        parameters = _list_parameters(node.args)
        return [DefinedName(parameter.arg, parameter.lineno) for parameter in parameters]
    if isinstance(node, ast.ExceptHandler) and node.name:
        return [DefinedName(node.name, node.lineno)]
    return []


def _check_names(tree: ast.Module, path: str) -> Iterator[Finding]:
    exempt_keys = {id(target) for node in ast.walk(tree) for target in _find_exempt_targets(node)}
    defined_names = [item for node in ast.walk(tree) for item in _list_defined_names(node, exempt_keys)]
    for defined in defined_names:
        name = defined.name
        message = BANNED_NAME_MESSAGES.get(name)
        is_short = len(name) <= MAX_SHORT_NAME_LENGTH and name.strip("_") != ""
        if message is None and is_short:
            message = f"name `{name}` is too short: name it by meaning (`order_rows`, `total_by_customer`)"
        if message is not None:
            yield Finding(path, defined.line, "P11", message)


def _is_exempt_function(node: FunctionNode) -> bool:
    """Dunder methods, `main`, tests, pytest hooks (`pytest_*`), fixtures, properties."""
    name = node.name
    is_dunder = name.startswith("__") and name.endswith("__")
    if is_dunder or name.startswith(("test_", "pytest_")) or name == "main":
        return True
    for decorator in node.decorator_list:
        target = decorator.func if isinstance(decorator, ast.Call) else decorator
        dotted = _build_dotted_name(target) or ""
        if dotted.rsplit(".", 1)[-1] in EXEMPT_DECORATORS:
            return True
    return False


def _check_function_names(tree: ast.Module, path: str) -> Iterator[Finding]:
    for node in _walk_functions(tree):
        words = node.name.lstrip("_").split("_")
        first_word = words[0].lower()
        if first_word == "" or first_word in ALLOWED_VERBS or _is_exempt_function(node):
            continue
        message = f"function name `{node.name}` does not start with a verb"
        yield Finding(path, node.lineno, "C1", message)


def _check_script_hygiene(tree: ast.Module, path: str) -> Iterator[Finding]:
    """P25: no `sys.path.insert` / `sys.path.append`; P5: no `from x import *`."""
    nodes = list(ast.walk(tree))
    calls = [node for node in nodes if isinstance(node, ast.Call)]
    for call in calls:
        dotted = _build_dotted_name(call.func)
        if dotted in FORBIDDEN_CALLS:
            message = f"call `{dotted}` is forbidden: run scripts as modules (`python -m ...`)"
            yield Finding(path, call.lineno, "P25", message)
    imports = [node for node in nodes if isinstance(node, ast.ImportFrom)]
    for statement in imports:
        imported_names = [alias.name for alias in statement.names]
        if "*" in imported_names:
            module = "." * statement.level + (statement.module or "")
            message = f"star import `from {module} import *`"
            yield Finding(path, statement.lineno, "P5", message)


def _is_every_expression_simple(nodes: Iterable[ast.expr | None]) -> bool:
    """All expressions are simple; `None` (a `**x` key in a dict, an empty slice bound) is skipped."""
    simple_flags = [_is_simple_expression(node) for node in nodes if node is not None]
    return all(simple_flags)


def _list_substitutions(node: ast.JoinedStr) -> list[ast.expr]:
    return [part.value for part in node.values if isinstance(part, ast.FormattedValue)]


def _is_simple_expression(node: ast.expr) -> bool:
    """Simple value (P32): name, constant, lambda, access chain, literal of simple values."""
    if isinstance(node, SIMPLE_LEAF_TYPES):
        return True
    if isinstance(node, ast.UnaryOp):
        operand = node.operand
        is_number = isinstance(operand, ast.Constant) and isinstance(operand.value, NUMBER_TYPES)
        return isinstance(node.op, ast.USub) and is_number
    if isinstance(node, ATTRIBUTE_LIKE_TYPES):
        return _is_simple_expression(node.value)
    if isinstance(node, ast.Subscript):
        return _is_simple_expression(node.value) and _is_simple_index(node.slice)
    if isinstance(node, ast.Slice):
        return _is_simple_index(node.lower) and _is_simple_index(node.upper) and _is_simple_index(node.step)
    if isinstance(node, ast.JoinedStr):
        return _is_every_expression_simple(_list_substitutions(node))
    if isinstance(node, LITERAL_SEQUENCE_TYPES):
        return _is_every_expression_simple(node.elts)
    if isinstance(node, ast.Dict):
        return _is_every_expression_simple([*node.keys, *node.values])
    return False


def _is_simple_index(node: ast.expr | None) -> bool:
    """Index or slice bound: a simple value or plain arithmetic on simple ones (`rows[a + 1]`), not a filter."""
    if isinstance(node, ast.BinOp) and isinstance(node.op, INDEX_ARITHMETIC_TYPES):
        return _is_every_expression_simple([node.left, node.right])
    return node is None or _is_simple_expression(node)


def _is_single_action(node: ast.expr) -> bool:
    """One action on simple values: operation, comparison, unary operation or a call of a simple chain."""
    if isinstance(node, ast.BinOp):
        return _is_every_expression_simple([node.left, node.right])
    if isinstance(node, ast.Compare):
        return len(node.ops) == 1 and _is_every_expression_simple([node.left, *node.comparators])
    if isinstance(node, ast.UnaryOp):
        return isinstance(node.op, UNARY_ACTION_TYPES) and _is_simple_expression(node.operand)
    if isinstance(node, ast.Call):
        keyword_values = [keyword.value for keyword in node.keywords]
        arguments_are_simple = _is_every_expression_simple([*node.args, *keyword_values])
        return _is_simple_expression(node.func) and arguments_are_simple
    return False


def _is_acceptable_expression(node: ast.expr) -> bool:
    """Allowed as a call argument or f-string substitution: a simple value or one action (P32)."""
    if isinstance(node, ast.JoinedStr):
        flags = [_is_acceptable_expression(value) for value in _list_substitutions(node)]
        return all(flags)
    return _is_simple_expression(node) or _is_single_action(node)


def _check_call_arguments(node: ast.Call, path: str) -> Iterator[Finding]:
    """P32: one finding per argument with two actions or more; f-strings are checked by `_check_fstring`."""
    call_name = _extract_call_name(node.func)
    keyword_values = [keyword.value for keyword in node.keywords]
    for argument in [*node.args, *keyword_values]:
        if isinstance(argument, ast.JoinedStr) or _is_acceptable_expression(argument):
            continue
        message = f"more than one action in an argument of `{call_name}`: move it into a variable named by meaning"
        yield Finding(path, argument.lineno, "P32", message)


def _check_fstring(node: ast.JoinedStr, path: str) -> Iterator[Finding]:
    for value in _list_substitutions(node):
        if not _is_acceptable_expression(value):
            message = "more than one action in an f-string substitution: move it into a variable named by meaning"
            yield Finding(path, value.lineno, "P32", message)


def _check_nested_expressions(tree: ast.Module, path: str) -> Iterator[Finding]:
    for node in ast.walk(tree):
        if isinstance(node, ast.Call):
            yield from _check_call_arguments(node, path)
        elif isinstance(node, ast.JoinedStr):
            yield from _check_fstring(node, path)


TREE_CHECKERS: tuple[Callable[[ast.Module, str], Iterator[Finding]], ...] = (
    _check_annotations,
    _check_function_size,
    _check_names,
    _check_function_names,
    _check_script_hygiene,
    _check_nested_expressions,
)


def _iterate_findings(tree: ast.Module, source: str, path: str) -> Iterator[Finding]:
    source_lines = source.splitlines()
    line_count = len(source_lines)
    if line_count > MAX_MODULE_LINES:
        message = f"module has {line_count} lines, limit {MAX_MODULE_LINES}: split it by subject"
        yield Finding(path, 1, "P24", message)
    for checker in TREE_CHECKERS:
        yield from checker(tree, path)


def check_source(source: str, path: str) -> list[Finding]:
    """Checks module text; a file that does not parse gives a `SYNTAX` finding, not an error."""
    try:
        tree = ast.parse(source)
    except SyntaxError as error:
        line = error.lineno or 1
        message = f"file does not parse: {error.msg}"
        return [Finding(path, line, "SYNTAX", message)]
    return list(_iterate_findings(tree, source, path))


def check_file(file: Path, display_path: str) -> list[Finding]:
    """Reads a file as UTF-8 and checks it; an unreadable file is a `SYNTAX` finding."""
    try:
        source = file.read_text(encoding="utf-8-sig")
    except (UnicodeDecodeError, OSError) as error:
        message = f"file cannot be read: {error}"
        return [Finding(display_path, 1, "SYNTAX", message)]
    return check_source(source, display_path)


def _expand_path(path: Path) -> Iterator[Path]:
    """A file as is; a directory — all `.py` except directories in `SKIPPED_DIRECTORY_NAMES`."""
    if path.is_file():
        yield path
        return
    for candidate in path.rglob("*.py"):
        relative = candidate.relative_to(path)
        parts = set(relative.parts)
        if parts.isdisjoint(SKIPPED_DIRECTORY_NAMES):
            yield candidate


def collect_python_files(paths: list[Path]) -> list[Path]:
    """Expands files and directories into a sorted list of `.py` files without duplicates."""
    files = {file for path in paths for file in _expand_path(path)}
    return sorted(files)


def _format_path(path: Path) -> str:
    absolute = path.resolve()
    current = Path.cwd()
    if absolute.is_relative_to(current):
        return absolute.relative_to(current).as_posix()
    return absolute.as_posix()


def check_paths(paths: list[Path]) -> list[Finding]:
    """Checks all files under the paths; findings are sorted by path and line."""
    findings: list[Finding] = []
    for file in collect_python_files(paths):
        display_path = _format_path(file)
        found = check_file(file, display_path)
        findings.extend(found)
    findings.sort(key=lambda item: (item.path, item.line, item.rule, item.message))
    return findings


def format_finding(finding: Finding) -> str:
    """Finding line: `path:line [RULE] message`."""
    return f"{finding.path}:{finding.line} [{finding.rule}] {finding.message}"


def count_by_rule(findings: list[Finding]) -> dict[str, int]:
    """Number of findings per rule in a fixed order."""
    rules = [finding.rule for finding in findings]
    return {rule: rules.count(rule) for rule in RULE_ORDER if rule in rules}


def _format_rule_cells(findings: list[Finding]) -> str:
    counts = count_by_rule(findings)
    cells = [f"{rule}={number}" for rule, number in counts.items()]
    return ", ".join(cells)


def format_totals(findings: list[Finding]) -> str:
    """Totals: count per rule and overall."""
    total = len(findings)
    if total == 0:
        return "Summary: no findings; total: 0"
    cells = _format_rule_cells(findings)
    return f"Summary: {cells}; total: {total}"


def render_summary_table(findings: list[Finding]) -> list[str]:
    """Table "file → count per rule"."""
    grouped: dict[str, list[Finding]] = {}
    for finding in findings:
        grouped.setdefault(finding.path, []).append(finding)
    lengths = [len(path) for path in grouped]
    width = max(lengths, default=0)
    lines = []
    for path, file_findings in grouped.items():
        cells = _format_rule_cells(file_findings)
        total = len(file_findings)
        lines.append(f"{path:<{width}}  {cells}  total={total}")
    return lines


def parse_arguments(argv: list[str] | None) -> argparse.Namespace:
    """Parses command-line arguments; an argument error ends the process with code 2."""
    parser = argparse.ArgumentParser(description="Python style check per docs/engineering/code-style-python.md")
    parser.add_argument("paths", nargs="*", type=Path, help="files or directories; the current directory by default")
    parser.add_argument("--summary", action="store_true", help="only the table 'file → count per rule'")
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    """Entry point: 0 — no findings, 1 — findings, 2 — argument error."""
    for stream in (sys.stdout, sys.stderr):  # UTF-8 output whatever the Windows console encoding
        reconfigure = getattr(stream, "reconfigure", None)
        if reconfigure is not None:
            reconfigure(encoding="utf-8")
    arguments = parse_arguments(argv)
    roots = arguments.paths or [DEFAULT_ROOT]
    missing = [root for root in roots if not root.exists()]
    for root in missing:
        message = f"Error: path does not exist: {root}"
        print(message, file=sys.stderr)
    if missing:
        return 2
    findings = check_paths(roots)
    if arguments.summary:
        lines = render_summary_table(findings)
    else:
        lines = [format_finding(finding) for finding in findings]
    for line in lines:
        print(line)
    print(format_totals(findings))
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
