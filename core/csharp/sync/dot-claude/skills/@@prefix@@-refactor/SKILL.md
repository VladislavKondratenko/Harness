---
name: @@prefix@@-refactor
description: Refactor existing C# code to the rules in docs/engineering without changing behaviour — snapshot the behaviour (build + tests), plan waves and units, delegate them to @@prefix@@-refactorer workers, gate every wave on the behaviour lock, structure and style checks, review with @@prefix@@-reviewer. Use for any task that reshapes existing code (sub-case folders, renames, extracting variables, splitting long methods) rather than adding behaviour.
argument-hint: "Scope to refactor (project, slice, folder or wave number from refactoring-backlog.md)"
user-invocable: true
---

# Refactoring existing code

> Managed Harness file. First read the supplement `docs/engineering/local/skill-refactor.md`, if present; it wins on
> conflict.

## Input

```text
$ARGUMENTS
```

You are the coordinator. You write only small things yourself (1–3 files), the rest goes to `@@prefix@@-refactorer`
agents. One condition outweighs all style rules: **behaviour does not change**.

**Other languages.** Waves, gates and review are the same, but the implementer is that language's agent with the words
"refactoring without changing visible behaviour" in the brief, instead of `behavior-lock.sh` — the language's full gates
with green existing tests, the rules are its style file.

## 0. One wave — one session

The coordinator re-reads the session history on every step, so a long session costs more than all agents together.

- A wave starts in a fresh session: `/@@prefix@@-refactor wave N`. If other work has already been done in this
  session, do not start:
  the coordinator launches a new sub-session.
- The only memory between waves is files: `docs/engineering/refactoring-backlog.md` (plan, numbers, lessons, open
  questions; none — create it on the first wave) and the behavior lock. Once the wave is closed (§8), stop.
- Command output is short: `--summary`, `tail`, `grep`; a long log goes into a file.

**Parallel tracks** (if the backlog names them) — each in its own session and worktree with a branch from `@@branch@@`:

- first `sh tools/prepare-worktree.sh`, if present; the lock in a worktree is taken separately, because it is bound to a
  commit;
- give every `--artifacts-path` its own track suffix, otherwise parallel builds overwrite each other's DLLs;
- touch only the projects of your track; a rename that goes beyond them goes into open questions;
- in the backlog append only your wave's line; new verbs of the `CSharpStyleCheck` vocabulary go in a separate commit.
  A conflict in these files is resolved by whoever merges second;
- no more than two or three full `verify` at once per machine.

## 1. Rules and plan

Read: in the backlog — «План хвиль» (wave plan; the backlog is written in Ukrainian) and "Rule gaps";
`docs/engineering/refactoring-rules-digest.md`; for the structure step — item A2 in `architecture.md`. Full rule files —
precisely.

Rules are not changed during refactoring. A rule contradicts another or does not work on real code — write it in "Rule
gaps" and ask the user.

## 2. Whether you may start

Stop and ask the user if:

- the scope has foreign uncommitted changes or another session works with the same files;
- a public contract between projects, `.proto`, database schema, message format, exit codes, configuration keys or API
  paths have to change;
- there is no lock and it cannot be taken: does not build, tests are red, services for database tests are missing.

The branch is from a fresh `@@branch@@`.

## 3. Behavior lock

Once, before the first wave, from a clean tree on the commit the branch starts from:

```sh
sh tools/behavior-lock.sh snapshot
sh tools/check-structure.sh --summary
dotnet run --project tools/CSharpStyleCheck --artifacts-path "${TMPDIR:-${TEMP:-/tmp}}/@@prefix@@-csstyle" \
  -- src tests --summary
```

The lock stores the number of build warnings (layer `build`) and green tests (layer `test`). The rest are starting
numbers for the backlog.

- Tests with external services must really run, not be skipped: a skipped one means an incomplete lock. Tell the user
  what is not covered, and do not start the waves this affects.
- The result — files, calculations or reports — is not covered by tests? Add a layer with their hashes on fixed input
  data.
- Do not retake the lock in the middle of a refactoring: a new one after changes proves nothing.

## 4. Order of work

1. **Automatic.** `dotnet format` for what the analyzer fixes. A separate commit.
2. **Structure** (A2, S3) — by script, without an agent. Put the plan "old path → new path" (a line per file, together
   with mirrored tests) into a temporary file, check with `sh tools/move-to-subcase.sh <plan> --dry-run`, execute. Then
   `verify` and a separate commit.
3. **Names** (C1): variables, parameters, private and `internal` methods.
4. **Expressions and sections** (S22, S26).
5. **Size** (S11, S12, S32): splitting long methods, extracting nested ones.

Projects go from the leaves (gateway, entry points) to the shared ones, so that a move in shared code does not break
waves still in progress. Services that do not reference each other may go in separate tracks.

## 5. Units and launch (O9)

- A unit is one subcase or slice: 10–20 files together with tests. Units of a wave have no common files.
  A rename that touches others' files — one unit at a time.
- "Hot" files (`Registrations.cs`, `Program.cs`, `.csproj`) are in one unit of a wave.
- You decide the folder layout — by dependencies, not by file names; agree an unusual one with the user. There are no
  single-file folders.
- Sonnet by default; `model: opus` — only with the line "Opus because: …": to split the code one has to understand
  computations or state (O2).
- Show the plan as a table and continue. All agents of a wave go in one message:

```text
Task: <what to bring to the rules: rule numbers and steps from §4>
Files: <paths that may be changed>
Facts read: <who uses the types being changed; names not to touch>
Do not touch: <public contracts, texts, order of computations in specific places>
Gates: gates allowed | no gates; artifacts folder suffix: <A-1>
Opus because: <reason>                                        (only if model: opus)
```

Do not retell rules in your own words: a retelling diverges from the text. Write numbers. Require the style check
numbers before and after in the report.

## 6. Wave gates

```sh
sh tools/behavior-lock.sh verify
sh tools/check-structure.sh --summary
dotnet run --project tools/CSharpStyleCheck --artifacts-path "${TMPDIR:-${TEMP:-/tmp}}/@@prefix@@-csstyle" \
  -- <wave folders> --summary
```

- Inside a wave — only the affected layer: `LAYERS="build" sh tools/behavior-lock.sh verify`. A full `verify` — once at
  the end of the wave, in the background and by your hands, not an agent's.
- A divergence is a change of behaviour. **Do not adjust the lock:** find the edit (`git bisect` or rolling back units
  one by one) and return it to the implementer.
- The number of violations does not grow, and within the wave's scope drops to zero or to a list of deliberate
  exceptions.
- With red gates do not go further. After review and fixes of the last wave — `sh tools/gates.sh --full` once, if the
  script exists (O10).

## 7. Review after each wave

This is an exception to O10: behaviour change is looked for right away. `@@prefix@@-reviewer`, `changed-code`,
`Context: refactoring`, ≤ 25 files; in the "Gates" line — what the tool has already checked. The reviewer looks for a
change of behaviour and names that are longer but not clearer.

Fixes go to the same agent via `SendMessage` within O9, otherwise to a new one with a `file:line — Fix` list. After the
fixes — selective `sh tools/gates.sh`, and `verify` at the end of the wave.

## 8. After a wave

- Backlog: mark the wave, record numbers before and after, lessons, new "Rule gaps" — so that a fresh session continues
  without this history.
- Folders moved — update old paths in `docs/`, `README.md`, `CLAUDE.md`, the `local/` supplements (`Grep` for the old
  path).
- Separate commits: mechanical, moves, content. This keeps review and `git bisect` possible.

## 9. Report

Which waves are done, numbers before and after, the result of `verify`, what is left, bugs found in the code (they were
not fixed), questions. A wave is not ready if `verify` did not pass or a layer was skipped. The last line is the command
for the next wave: `/@@prefix@@-refactor wave N+1`.
