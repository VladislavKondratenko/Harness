"""Тести перевірника стилю `tools/check_python_style.py`: на кожне правило — порушення й дозволений випадок.

Керований файл Harness: у проєкті не правити.
Запуск: `uv run --no-project --with pytest pytest tools/tests/test_check_python_style.py`.
"""

import importlib.util
import sys
import textwrap
from pathlib import Path

import pytest

# Каталог `tools/` не пакет і не в `pyproject.toml`, тому модуль вантажимо за шляхом файла.
MODULE_PATH = Path(__file__).resolve().parents[1] / "check_python_style.py"
MODULE_SPEC = importlib.util.spec_from_file_location("check_python_style", MODULE_PATH)
style = importlib.util.module_from_spec(MODULE_SPEC)
sys.modules["check_python_style"] = style
MODULE_SPEC.loader.exec_module(style)


def find_findings(source: str, rule: str) -> list:
    """Знахідки одного правила для тексту модуля, зібраного в тесті."""
    findings = style.check_source(textwrap.dedent(source), "sample.py")
    return [finding for finding in findings if finding.rule == rule]


def make_function(statement_count: int) -> str:
    """Функція з `statement_count` однаковими операторами; разом із `def` це `statement_count + 1` рядків."""
    body = "    value = 1\n" * statement_count
    return f"def build_value() -> None:\n{body}"


# ---------------------------------------------------------------- P24


def test_p24_flags_module_over_500_lines() -> None:
    source = "VALUE_ONE = 1\n" * 501

    findings = find_findings(source, "P24")

    assert len(findings) == 1
    assert findings[0].line == 1


def test_p24_allows_module_of_exactly_500_lines() -> None:
    source = "VALUE_ONE = 1\n" * 500

    findings = find_findings(source, "P24")

    assert findings == []


# ---------------------------------------------------------------- P25


@pytest.mark.parametrize(
    "source",
    [
        "import sys\nsys.path.insert(0, 'x')\n",
        "import sys\nsys.path.append('x')\n",
    ],
)
def test_p25_flags_sys_path_changes(source: str) -> None:
    findings = find_findings(source, "P25")

    assert len(findings) == 1


@pytest.mark.parametrize("source", ["from catalog.products import *\n", "from . import *\n"])
def test_p5_flags_star_import(source: str) -> None:
    findings = find_findings(source, "P5")

    assert len(findings) == 1


@pytest.mark.parametrize(
    "source",
    [
        "import sys\nsys.argv.append('x')\n",
        "paths = []\npaths.insert(0, 'x')\n",
        "from catalog.products import load_rows\n",
        "import numpy as np\n",
    ],
)
def test_p5_and_p25_allow_regular_imports_and_other_inserts(source: str) -> None:
    findings = [*find_findings(source, "P5"), *find_findings(source, "P25")]

    assert findings == []


# ---------------------------------------------------------------- P7


def test_p7_flags_parameter_without_annotation() -> None:
    source = """
    def build_rows(rows, limit: int) -> None:
        pass
    """

    findings = find_findings(source, "P7")

    assert len(findings) == 1
    assert "`rows`" in findings[0].message


def test_p7_flags_missing_return_annotation() -> None:
    source = """
    def build_rows(rows: list[int]):
        pass
    """

    findings = find_findings(source, "P7")

    assert len(findings) == 1
    assert "результату" in findings[0].message


def test_p7_flags_vararg_kwarg_and_keyword_only() -> None:
    source = """
    def build_rows(*args, flag=1, **kwargs) -> None:
        pass
    """

    findings = find_findings(source, "P7")

    assert len(findings) == 3


def test_p7_allows_annotated_signature_and_self_cls() -> None:
    source = """
    class Report:
        def write_all(self, rows: list[int]) -> None:
            pass

        @classmethod
        def build_new(cls, size: int) -> "Report":
            pass
    """

    findings = find_findings(source, "P7")

    assert findings == []


# ---------------------------------------------------------------- P12


def test_p12_flags_function_over_40_lines() -> None:
    source = make_function(40)

    findings = find_findings(source, "P12")

    assert len(findings) == 1
    assert "41 рядків" in findings[0].message


def test_p12_allows_function_of_exactly_40_lines() -> None:
    source = make_function(39)

    findings = find_findings(source, "P12")

    assert findings == []


def test_p12_does_not_count_docstring_lines() -> None:
    docstring_body = "    Рядок документації.\n" * 60
    source = f'def build_value() -> None:\n    """\n{docstring_body}    """\n    value = 1\n'

    findings = find_findings(source, "P12")

    assert findings == []


def test_p12_flags_nesting_deeper_than_two() -> None:
    source = """
    def build_value(rows: list[int]) -> None:
        for row in rows:
            if row:
                while row:
                    use_value(row)
    """

    findings = find_findings(source, "P12")

    assert len(findings) == 1
    assert findings[0].line == 5
    assert "вкладеність" in findings[0].message


def test_p12_counts_try_and_with_as_nesting() -> None:
    source = """
    def build_value(path: str) -> None:
        with open(path) as handle:
            try:
                if handle:
                    use_value(handle)
            except OSError:
                pass
    """

    findings = find_findings(source, "P12")

    assert len(findings) == 1


def test_p12_allows_nesting_of_exactly_two() -> None:
    source = """
    def build_value(rows: list[int]) -> None:
        for row in rows:
            if row:
                use_value(row)
    """

    findings = find_findings(source, "P12")

    assert findings == []


def test_p12_does_not_count_elif_as_extra_level() -> None:
    source = """
    def build_value(row: int) -> None:
        for _ in range(3):
            if row == 1:
                use_value(row)
            elif row == 2:
                use_value(row)
            else:
                use_value(row)
    """

    findings = find_findings(source, "P12")

    assert findings == []


def test_p12_counts_nested_function_separately() -> None:
    source = """
    def build_outer(rows: list[int]) -> None:
        for row in rows:
            def build_inner(items: list[int]) -> None:
                for item in items:
                    if item:
                        use_value(item)
    """

    findings = find_findings(source, "P12")

    assert findings == []


# ---------------------------------------------------------------- P11


@pytest.mark.parametrize(
    ("source", "fragment"),
    [
        ("df = 1\n", "`df`"),
        ("def build_value(df: int) -> None:\n    pass\n", "`df`"),
        ("y = 1\n", "`y`"),
        ("y_hat = 1\n", "`y_hat`"),
        ("ab = 1\n", "`ab`"),
        ("tr = 1\n", "`tr`"),
        ("def build_value(m: int) -> None:\n    pass\n", "`m`"),
        ("for k in range(3):\n    pass\n", "`k`"),
        ("with open(path) as f:\n    pass\n", "`f`"),
        ("try:\n    pass\nexcept ValueError as e:\n    pass\n", "`e`"),
        ("rows = [x for x in items]\n", "`x`"),
        ("for i in range(3):\n    a = 1\n    b = 2\n    c = 3\n    d = 4\n", "`i`"),
        ("i = 1\n", "`i`"),
    ],
)
def test_p11_flags_forbidden_and_short_names(source: str, fragment: str) -> None:
    findings = find_findings(source, "P11")

    messages = [finding.message for finding in findings]
    assert any(fragment in message for message in messages)


@pytest.mark.parametrize(
    "source",
    [
        "for i in range(3):\n    total = i\n",
        "for i in range(3):\n    first = i\n    second = i\n    third = i\n",
        "for i, row in enumerate(rows):\n    use_value(row)\n",
        "rows = [i for i in items]\n",
        "ordered = sorted(rows, key=lambda r: r.start)\n",
        "convert = lambda x, y: x\n",
        "import numpy as np\nimport pandas as pd\nimport matplotlib.pyplot as plt\n",
        "_ = 1\n",
        "for _ in range(3):\n    pass\n",
        "train_rows = 1\n",
        "def build_value(table: int, *args: int, **kwargs: int) -> None:\n    pass\n",
    ],
)
def test_p11_allows_exceptions_and_descriptive_names(source: str) -> None:
    findings = find_findings(source, "P11")

    assert findings == []


def test_p11_df_and_y_have_dedicated_messages() -> None:
    source = "df = 1\ny = 2\ny_hat = 3\n"

    findings = find_findings(source, "P11")

    messages = [finding.message for finding in findings]
    assert "order_rows" in messages[0]
    assert "actual_minutes" in messages[1]
    assert "predicted_minutes" in messages[2]


def test_p11_does_not_flag_attribute_or_usage() -> None:
    source = "rows = 1\nprint(df)\nself.ab = 1\n"

    findings = find_findings(source, "P11")

    assert findings == []


# ---------------------------------------------------------------- C1


@pytest.mark.parametrize(
    "source",
    [
        "def rows() -> None:\n    pass\n",
        "def process_rows() -> None:\n    pass\n",
        "def _trend() -> None:\n    pass\n",
        "class Report:\n    def total(self) -> int:\n        return 1\n",
    ],
)
def test_c1_flags_names_without_verb(source: str) -> None:
    findings = find_findings(source, "C1")

    assert len(findings) == 1


@pytest.mark.parametrize(
    "source",
    [
        "def compute_rows() -> None:\n    pass\n",
        "def _build_rows() -> None:\n    pass\n",
        "def send_order() -> None:\n    pass\n",
        "def is_ready() -> bool:\n    return True\n",
        "def has_leak() -> bool:\n    return True\n",
        "def to_json() -> str:\n    return ''\n",
        "def main() -> None:\n    pass\n",
        "def test_rows_are_sorted() -> None:\n    pass\n",
        "class Report:\n    def __init__(self) -> None:\n        pass\n",
        "@pytest.fixture\ndef sample_rows() -> int:\n    return 1\n",
        "@pytest.fixture(scope='session')\ndef sample_rows() -> int:\n    return 1\n",
        "@fixture\ndef sample_rows() -> int:\n    return 1\n",
        "class Report:\n    @property\n    def total(self) -> int:\n        return 1\n",
    ],
)
def test_c1_allows_verbs_and_exempt_functions(source: str) -> None:
    findings = find_findings(source, "C1")

    assert findings == []


# ---------------------------------------------------------------- P32: аргументи виклику

P32_ALLOWED_CALLS = [
    # просте значення
    "f(value)",
    "f(1)",
    "f('text')",
    "f(None)",
    "f(True)",
    "f(...)",
    "f(-1)",
    "f(-1.5)",
    "f(order.id)",
    "f(a.b.c)",
    "f(rows[TARGET])",
    "f(rows['x'])",
    "f(rows[a.b])",
    "f(rows[mask])",
    "f(rows[a + 1])",
    "f(rows[a + 1:])",
    "f(rows[count - 1].name)",
    "f(rows[a][b + 1])",
    "f(rows[col].values)",
    "f(rows[a][b])",
    "f(self.rows[key])",
    "f(table.loc[key, 'n'])",
    "f(rows[a, b])",
    "f(rows[1:])",
    "f(rows[low:high])",
    "f(key=rows[TARGET])",
    "f(key=lambda row: row.start)",
    "f(lambda: g(h(1)))",
    "f(*args)",
    "f(**kwargs)",
    "f([a, b])",
    "f((a, 1))",
    "f({a, b})",
    "f([])",
    "f({})",
    "f([[a, b], [c]])",
    "f({'k': value, 'n': 2})",
    "f({**base, 'n': 2})",
    "obj.method(value)",
    # одна бінарна операція чи одне порівняння з простими операндами
    "f(DATA_DIR / 'x.tsv')",
    "f(count + 1)",
    "f(a * 2)",
    "f(rows[a] - rows[b])",
    "f(month >= START_MONTH)",
    "f(a < b)",
    "f(key=count + 1)",
    # унарна дія над простим значенням
    "f(not flag)",
    "f(~flag)",
    "f(-value)",
    "f(not rows[mask])",
    # один виклик із простим ланцюжком і простими аргументами
    "f(len(rows))",
    "f(rows[col].mean())",
    "f(np.log(ratios))",
    "f(text.split(';'))",
    "f(a.b())",
    "f(key=g(x))",
    "f(g(x, y, option=z))",
    "f(g(*args, **kwargs))",
    "f(obj.method(rows[TARGET], lambda row: row.start))",
    # f-рядок, кожна підстановка якого в межах правил
    "f(f'{order.id}')",
    "f(f'{value:.3f}')",
    "f(f'{len(rows)}')",
    "f(f'{price_growth.max():.1%}')",
    "f(f'{count + 1}')",
]


@pytest.mark.parametrize("snippet", P32_ALLOWED_CALLS)
def test_p32_allows_simple_value_or_one_action(snippet: str) -> None:
    findings = find_findings(snippet, "P32")

    assert findings == []


P32_FORBIDDEN_CALLS = [
    # виклик, аргумент якого сам є дією
    "f(g(h(x)))",
    "f(int((~agree).sum()))",
    "f(g(a + b))",
    "f(g(x).h())",
    # операція, операнд якої — дія
    "f(len(rows) - skipped)",
    "f(a + b + c)",
    "f(g(x) + 1)",
    "f(a < b + 1)",
    "f(not g(x))",
    "f(-g(x))",
    "f(a < b < c)",
    # ланцюжок методів: виклик на результаті виклику
    "f(rows.groupby(key).mean())",
    "f(g(x)())",
    # індексація з дією в індексі: дві дії
    "f(rows[rows[col] == 1])",
    "f(rows[mask & flag])",
    "f(rows[g(x)])",
    "f(rows[g(x):])",
    # решта
    "f(a and b)",
    "f(a or b)",
    "f(a if b else c)",
    "f([x for x in y])",
    "f({x for x in y})",
    "f({x: 1 for x in y})",
    "f(x for x in y)",
    "f([g(x) + 1])",
    "f((a, b + 1))",
    "f({'k': g(x)})",
    "f(key=g(h(x)))",
    "f(key=len(rows) - skipped)",
    "f(*g(h(x)))",
]


@pytest.mark.parametrize("snippet", P32_FORBIDDEN_CALLS)
def test_p32_flags_more_than_one_action_in_argument(snippet: str) -> None:
    findings = find_findings(snippet, "P32")

    assert len(findings) >= 1
    assert "більше однієї дії в аргументі виклику `f`" in findings[0].message
    assert "винеси в змінну з назвою за змістом" in findings[0].message


def test_p32_flags_fstring_argument_with_two_actions_once() -> None:
    findings = find_findings("f(f'{len(rows) - skipped}')", "P32")

    assert len(findings) == 1
    assert "підстановці f-рядка" in findings[0].message


def test_p32_reports_one_finding_per_argument_not_per_nested_node() -> None:
    findings = find_findings("f(a + b + c + d)", "P32")

    assert len(findings) == 1


def test_p32_reports_each_complex_argument_once() -> None:
    findings = find_findings("f(a + b + c, b, key=g(h(c)))", "P32")

    assert len(findings) == 2


def test_p32_flags_only_the_outer_call_of_nested_calls() -> None:
    findings = find_findings("f(g(h(x)))", "P32")

    assert len(findings) == 1
    assert "`f`" in findings[0].message


def test_p32_message_names_dotted_callee() -> None:
    findings = find_findings("obj.method(a * 2 * 3)", "P32")

    assert len(findings) == 1
    assert "`obj.method`" in findings[0].message


def test_p32_message_for_call_result_without_name() -> None:
    findings = find_findings("make()(a + b + c)", "P32")

    assert len(findings) == 1
    assert "(без назви)" in findings[0].message


def test_p32_flags_decorator_call_arguments() -> None:
    source = """
    @decorate(a + b + c)
    def build_value() -> None:
        pass
    """

    findings = find_findings(source, "P32")

    assert len(findings) == 1


# ---------------------------------------------------------------- P32: f-рядки

P32_ALLOWED_FSTRINGS = [
    "text = f'{order.id}'",
    "text = f'{value:.3f}'",
    "text = f'{rows[\"a\"]}'",
    "text = f'{rows[KEY]}'",
    "text = f'{rows[col].values}'",
    "text = f'{value:{width}}'",
    "text = f'{first} and {second.third}'",
    "text = f'{-1}'",
    "text = f'{len(rows)}'",
    "text = f'{price_growth.max():.1%}'",
    "text = f'{rows[col].mean():.2f}'",
    "text = f'{count + 1}'",
    "text = f'{month >= START_MONTH}'",
    "text = f'{not flag}'",
    "text = 'no substitution'",
]


@pytest.mark.parametrize("snippet", P32_ALLOWED_FSTRINGS)
def test_p32_allows_simple_value_or_one_action_in_fstring(snippet: str) -> None:
    findings = find_findings(snippet, "P32")

    assert findings == []


P32_FORBIDDEN_FSTRINGS = [
    "text = f'{len(rows) - skipped}'",
    "text = f'{int((~agree).sum())}'",
    "text = f'{g(h(x))}'",
    "text = f'{a + b + c}'",
    "text = f\"{prices['growth'].mean().max():.1%}\"",
    "text = f'{rows.groupby(key).mean()}'",
    "text = f'{a if b else c}'",
    "text = f'{a and b}'",
    "text = f'{rows[rows[col] == 1]}'",
    "text = f'{[g for g in rows]}'",
    "text = f'{value:{a + b + c}}'",
]


@pytest.mark.parametrize("snippet", P32_FORBIDDEN_FSTRINGS)
def test_p32_flags_more_than_one_action_in_fstring(snippet: str) -> None:
    findings = find_findings(snippet, "P32")

    assert len(findings) >= 1
    assert "підстановці f-рядка" in findings[0].message


def test_p32_fstring_inside_call_gives_single_finding() -> None:
    findings = find_findings("print(f'{a + b + c}')", "P32")

    assert len(findings) == 1
    assert "f-рядка" in findings[0].message


def test_p32_allows_fstring_with_single_actions_as_call_argument() -> None:
    findings = find_findings("print(f'{len(rows)} з {count + 1}', file=sys.stderr)", "P32")

    assert findings == []


# ---------------------------------------------------------------- SYNTAX


def test_syntax_error_becomes_finding_not_exception() -> None:
    findings = style.check_source("def broken(:\n", "broken.py")

    assert [finding.rule for finding in findings] == ["SYNTAX"]
    assert findings[0].path == "broken.py"
    assert findings[0].line == 1


def test_undecodable_file_becomes_syntax_finding(tmp_path: Path) -> None:
    broken_file = tmp_path / "broken.py"
    broken_file.write_bytes(b"value = '\xff\xfe'\n")

    findings = style.check_file(broken_file, "broken.py")

    assert [finding.rule for finding in findings] == ["SYNTAX"]


# ---------------------------------------------------------------- Файли, виклик, вивід


def test_collect_skips_venv_and_pycache(tmp_path: Path) -> None:
    for relative in ("pkg/ok.py", ".venv/lib/bad.py", "pkg/__pycache__/bad.py", "top.py"):
        target = tmp_path / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text("VALUE = 1\n", encoding="utf-8")

    files = style.collect_python_files([tmp_path])

    names = sorted(file.relative_to(tmp_path).as_posix() for file in files)
    assert names == ["pkg/ok.py", "top.py"]


def test_collect_accepts_explicit_file_without_duplicates(tmp_path: Path) -> None:
    target = tmp_path / "one.py"
    target.write_text("VALUE = 1\n", encoding="utf-8")

    files = style.collect_python_files([target, tmp_path])

    assert files == [target]


def test_check_paths_sorts_by_path_then_line(tmp_path: Path) -> None:
    second = tmp_path / "b_second.py"
    first = tmp_path / "a_first.py"
    second.write_text("df = 1\n", encoding="utf-8")
    first.write_text("VALUE = 1\nVALUE_TWO = 2\ndf = 3\ny = 4\n", encoding="utf-8")

    findings = style.check_paths([tmp_path])

    keys = [(Path(finding.path).name, finding.line) for finding in findings]
    assert keys == [("a_first.py", 3), ("a_first.py", 4), ("b_second.py", 1)]


def test_format_finding_has_path_line_rule_message() -> None:
    finding = style.Finding("a/b.py", 7, "P7", "повідомлення")

    text = style.format_finding(finding)

    assert text == "a/b.py:7 [P7] повідомлення"


def test_count_by_rule_follows_fixed_order() -> None:
    findings = [
        style.Finding("a.py", 1, "C1", "m"),
        style.Finding("a.py", 2, "P7", "m"),
        style.Finding("a.py", 3, "P32", "m"),
        style.Finding("a.py", 4, "P7", "m"),
    ]

    counts = style.count_by_rule(findings)

    assert list(counts.items()) == [("P7", 2), ("P32", 1), ("C1", 1)]
    assert style.format_totals(findings) == "Підсумок: P7=2, P32=1, C1=1; разом: 4"


def test_main_returns_zero_when_clean(tmp_path: Path, capsys: pytest.CaptureFixture[str]) -> None:
    clean_file = tmp_path / "clean.py"
    clean_file.write_text('"""Модуль."""\n\nVALUE_ONE = 1\n', encoding="utf-8")

    exit_code = style.main([str(clean_file)])

    output = capsys.readouterr().out
    assert exit_code == 0
    assert "знахідок немає" in output


def test_main_returns_one_and_prints_findings(tmp_path: Path, capsys: pytest.CaptureFixture[str]) -> None:
    dirty_file = tmp_path / "dirty.py"
    dirty_file.write_text("def build_value(rows):\n    return rows\n", encoding="utf-8")

    exit_code = style.main([str(dirty_file)])

    output = capsys.readouterr().out
    assert exit_code == 1
    assert "dirty.py:1 [P7]" in output
    assert "Підсумок: P7=2; разом: 2" in output


def test_main_summary_prints_table_without_individual_findings(
    tmp_path: Path, capsys: pytest.CaptureFixture[str]
) -> None:
    dirty_file = tmp_path / "dirty.py"
    dirty_file.write_text("def build_value(rows):\n    return rows\n", encoding="utf-8")

    exit_code = style.main([str(dirty_file), "--summary"])

    output = capsys.readouterr().out
    assert exit_code == 1
    assert "dirty.py" in output
    assert "P7=2" in output
    assert "разом=2" in output
    assert "[P7]" not in output


def test_main_returns_two_for_missing_path(tmp_path: Path, capsys: pytest.CaptureFixture[str]) -> None:
    missing_path = tmp_path / "absent.py"

    exit_code = style.main([str(missing_path)])

    error_output = capsys.readouterr().err
    assert exit_code == 2
    assert "не існує" in error_output


def test_main_exits_with_two_for_unknown_option() -> None:
    with pytest.raises(SystemExit) as exit_info:
        style.main(["--no-such-option"])

    assert exit_info.value.code == 2


def test_main_without_paths_checks_default_root(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    (tmp_path / "dirty.py").write_text("df = 1\n", encoding="utf-8")
    monkeypatch.setattr(style, "DEFAULT_ROOT", tmp_path)

    exit_code = style.main([])

    assert exit_code == 1
    assert "[P11]" in capsys.readouterr().out


def test_display_path_is_relative_to_current_directory(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    (tmp_path / "dirty.py").write_text("df = 1\n", encoding="utf-8")
    monkeypatch.chdir(tmp_path)

    findings = style.check_paths([Path("dirty.py")])

    assert findings[0].path == "dirty.py"


def test_checker_script_satisfies_its_own_rules() -> None:
    source = MODULE_PATH.read_text(encoding="utf-8")

    findings = style.check_source(source, "check_python_style.py")

    assert findings == []
