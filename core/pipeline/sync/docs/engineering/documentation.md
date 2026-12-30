# Documentation pipeline

> Managed Harness file: do not edit in the project. Project supplement: `docs/engineering/local/documentation.md`, if
> present; it wins on conflict.

`DOC*` rules: how an idea becomes a feature, architecture, plan and code. Mandatory for all participants and agents
that write documents. Documents are written in Ukrainian; identifiers in English. A **participant** is a person working
on the project; the **product owner** is the participant who has the last word on the product. Who they are is written
by the project in the supplement; if there is one participant, all roles are theirs.

## DOC1. Pipeline stages

Every feature passes the stages in order; skipping is not allowed, going back is.

| № | Stage | Where it lives | Agent | Skill | Stage output |
| --- | --- | --- | --- | --- | --- |
| 1 | Intent | `docs/intent/` | `intent-writer` | `intent` | agreed description of feature `F-NNN` |
| 2 | Architecture | `docs/architecture/` | `architecture-writer` | `architecture` | components, contracts, ADR |
| 3 | Plan | `ROADMAP.md`, `docs/NN-<stage>/README.md` | `roadmap-writer` | `roadmap` | stages, tracks, contracts |
| 4 | Step description | `docs/NN-<stage>/MM-<step>.md` | `doc-writer` | `describe-step` | step algorithm before code |
| 5 | Code | code folders | stack implementer (O4) | `implement`, if present | code, tests, gates |
| 6 | Stage report | `docs/NN-<stage>.md` | main chat | `stage-report` | check against the plan |

The full name of an agent or skill has the prefix `@@prefix@@-`. Design (mockups, `docs/design/`) goes in parallel with
stages 2–4.

When the user describes a feature: stage 1 right away, even if the story is incomplete: record what was said, put the
rest into open questions.

## DOC2. Intent is the user's words, not the agent's invention

- The source of intent is the participant's words in chat. The agent structures them but adds no rules that were not
  said.
- Everything missing for completeness goes to «Відкриті питання», with options and a recommendation.
- Every intent has an author and date. Quotes of key wording are verbatim.
- A main feature is a folder `docs/intent/NN-<slug>/` (2026-12-21): the main spec `00-spec.md` brings together all
  detail documents `F-NNN-<slug>.md` in that folder. What has been worked out is not deleted or compressed, only
  deepened; a new detail is a new `F-NNN` in its feature's folder. A direction that fits no feature is a new folder
  with the next number.

## DOC3. Identifiers and tracing

| Prefix | What it is | Where defined |
| --- | --- | --- |
| `FG-NN` | main feature (folder) | `docs/intent/NN-<slug>/00-spec.md` |
| `F-NNN` | feature detail document | `docs/intent/NN-<slug>/F-NNN-<slug>.md` |
| `G-<term>` | glossary term | `docs/intent/glossary.md` |
| `ADR-NNN` | architecture decision | `docs/architecture/adr/ADR-NNN-<slug>.md` |
| `K-NNN` | contract between tracks: API, schema, design tokens, mockup | `docs/architecture/contracts.md` |
| `S<N>.<T>` | stage N, track T | `ROADMAP.md` |
| `X<N>` | cross-cutting decision that is not architecture | `docs/decisions.md` |

Numbers are not reused: a cancelled feature stays with the mark «скасовано». A document of a lower stage refers to the
identifiers of higher ones (step → track → ADR → `F-NNN`). The traceability matrix `F-NNN → components → tracks` is in
`docs/architecture/traceability.md`.

`G-<term>` and `S<N>.<T>` are document identifiers; the rules `G1`, `S1` in `docs/engineering/` are something else.

## DOC4. Statuses

- Intent: `чернетка` → `узгоджено` → `в архітектурі` → `в плані` → `реалізовано` (or `відкладено`, `скасовано`).
- ADR: `запропоновано` → `прийнято` → `замінено ADR-NNN`.
- Step description: `проєкт` → `узгоджено` → `реалізовано`.
- `узгоджено` and `прийнято` are set only on the user's word. The agent writes `чернетка`, `запропоновано`, `проєкт`.

## DOC5. Several participants

- Everyone may write intents. A feature described by someone other than the product owner needs their approval (line
  «Погоджено: хто, дата»); a design feature is also approved by the designer.
- A contract `K-NNN` is approved by everyone whose tracks it concerns.
- A document has one owner at the time of editing: whoever took the file into work edits it; others write remarks in
  «Відкриті питання» or in the PR.
- Changes to shared files (`docs/intent/README.md`, `ROADMAP.md`, `contracts.md`, `glossary.md`) go in small separate
  commits, so that branch merges do not conflict.

## DOC6. Plan parallelism

- A ROADMAP stage consists of tracks. A track has one owner (a specific participant or "anyone"), its input (`F-NNN`,
  `K-NNN`), its output and a "done" criterion.
- A dependency between tracks goes only through a contract `K-NNN`. The contract is fixed as the first separate step;
  after that the tracks run in parallel (the consumer against a mock of the contract).
- Two tracks of one stage do not write the same files. If they have to, it is one track or first a contract.
- A track is sized for one branch and one chain of sub-sessions; a bigger one is split.

## DOC7. Size and format

- Intent: 60–200 lines. Architecture document: up to 300. ADR: up to 120. Step description: 150–350.
- Format: gates `python tools/check_markdown.py <files>` (MD1–MD5), 0 findings.
- Diagrams are Mermaid in a code block (renders on GitHub).
- Duplicate nothing: refer to the file and identifier.

## DOC8. Deferred items and decisions

- Deferred ("later", "after the first version"): right away into `docs/deferred.md` with a reference to `F-NNN`.
- A decision made by an agent or the coordinator for the user goes into the decision log (`docs/decisions.md` or ADR)
  with the mark «на перегляд».
