---
name: harness-connect-project
description: Build the first harness for a project and connect it to this repository - understand what the project is for and what its goals are, interview the user about whatever is missing, agree on modules, rules, MCP servers and tools, install a minimal harness, and schedule a review after the first real work. Also brings an existing project's rules under management. Use when the user says "підключи проєкт", "зроби harness для нового проєкту", "додай проєкт у harness".
---

# Build a harness for a project

A harness exists for the project's goals. First understand what is being built and why, then choose the least that
helps. A set of
templates "just in case" does harm: agents read the unnecessary and follow rules that give nothing here.

## 1. Understand the project

Read what already exists: README, idea description, documents, code, git history, existing `CLAUDE.md` and `.claude/`.
Fill in the
project brief:

| Question | What it affects |
| --- | --- |
| What is it, for whom, what result counts as success? | `CLAUDE.md`, what the review looks at |
| Stage: idea, experiment, prototype, product with users? | how much process and how many gates |
| How long will it live, will the scope change? | boundaries, architecture rules |
| Stack: decided or being chosen? | modules, implementers |
| Who works: one person, a team, a designer, other agents? | branches, owners, `pipeline`, `design` |
| What is the most expensive mistake: money, data, security, time, a wrong conclusion? | gates, review, what needs the user's word |
| Where does it run and who deploys? | `services`, `devops`, secrets |
| Which external systems do agents need? | MCP and tools (step 3) |
| What does the project deliberately not do? | boundaries, so that agents do not invent |

Do not ask what the files already answer: show it as an assumption. Ask the rest, up to four questions at a time, the
most
influential first, with options and a recommendation. Without a goal or a result do not go further: a harness without
them is
guesswork. Other unknowns go into the brief as open questions.

The user defines the global architecture and System Design. If they are missing, write that down as a question instead
of
proposing a ready scheme.

Save the brief in `private/projects/<project>.md`: it is about another project and does not go into the public
repository.

## 2. Choose the parts

Propose a table: what we take, **which goal or risk it covers**, what we do not take and why. No answer to "why" — not
taken.

- `base` always; stack modules only for languages already in use or starting in the first stage.
- `pipeline` when ideas are still being collected or there are several participants; `design` when there are screens;
  `services`
  when there really are several services.
- A managed file that is unnecessary at this stage goes to `exclude`.
- What the core lacks but the project needs (its own domain, data checks) goes to the project's
  `docs/engineering/local/`. When a
  second project needs it, it moves to the core.

## 3. Approve MCP and tools

The user approves the list of MCP servers and of dangerous or expensive tools, for each project separately. Procedure:
`harness-optimize`, section "MCP and tools". A server without a need named in the brief is not enabled.

## 4. Registry

`projects.local.json` is ignored by git. If it is missing, copy `projects.example.json` from this skill's folder to
the repository
root.

| Field | What to write |
| --- | --- |
| `path` | local folder, with `/` slashes |
| `source` | branch where the newest rules appear (`origin/develop`, `main`) |
| `collected` | commit up to which edits are collected; empty for a new project |
| `vars` | variables from `docs/harness-format.md`; all five |
| `modules`, `exclude` | the parts from step 2; an `exclude` entry ending with `/` is a whole folder |
| `mcp` | approved MCP servers; an empty list means none |
| `review` | date of the first review (step 7) |
| `private_terms` | the name in all spellings, domain, people, servers, recognizable entities |

`private_terms` protects the public repository: an extra word is better than a missed one. Do not add a common word
(`server`); add a
compound one (`acme-server`).

Check: `python tools/harness.py status <project> -v` and `python tools/private_scan.py`.

## 5. Install the first harness

On the user's word, in a separate branch of the project. **New project:** `apply <project>`, then `seed <project>`;
fill `CLAUDE.md`
from the brief — goal, boundaries, stack, what needs the user's word. The unknown stays a question, not an invention.
Delete seed files
that did not fit.

**Project with its own rules:** `status -v` shows them as `diverged`, `apply` does not touch them. For each file:

1. `python tools/harness.py diff <project> <path>`.
2. General and better than the core → into the core (skill `harness-collect`).
3. Its own → into the project's `docs/engineering/local/` by the table in `docs/harness-format.md`.
4. Only when the managed file has nothing needed left → `apply <project> --take-core <path>`.

Before item 4 show the user: what moved to the core, what to `local/`, what disappears. Clean up the old: a file the
core named
differently, and copies of rules in `CLAUDE.md`. Set `collected` to the commit you compared.

The user enables hooks in the clone: `git config core.hooksPath .githooks`.

## 6. Check

The project's gates and one real small task through the skill `<prefix>-implement`: did the agent understand the goal,
were the rules
enough, what was unnecessary. If the project is empty, this check moves to the first review.

## 7. Plan improvements

The first harness is a hypothesis. Schedule a review right away: after the first finished stage or 5–10 tasks, but
within two weeks.
The date goes to `review` in the registry, and what we check goes to the brief:

- which rules worked and which did not; where agents erred without a rule;
- which of the user's remarks repeated;
- where work waited or cost a lot (`harness-optimize`);
- whether the goal, stage or team changed;
- which MCP servers and tools were really used.

As a result: a rule, skill or check — `harness-build`; the unnecessary is removed; the next review date is set.
