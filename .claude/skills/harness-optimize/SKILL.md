---
name: harness-optimize
description: Optimize a harness against measured parameters - context size, reading in small pieces, cache use, number and size of subagents, model choice, command output, MCP servers and tools, duplicated or stale rules. Measures first, proposes cuts, applies approved ones, records what was learned. Use when the user says "оптимізуй harness", "забагато токенів", "які MCP використовуються", "налаштуй MCP", "скоротити правила", or asks for a harness audit.
---

# Optimize a harness

The goal is the same quality for less money and time. A rule that catches real mistakes costs less than the mistake.

Knowledge here **only accumulates**: a new measurement or technique is a line in the table below or in `O*`, with a
date and a
number. If a number is outdated, replace it and say what changed; never remove the topic itself.

## Parameters

The limits are guidelines from measurements, not a law. Rules for project agents are `O8`–`O10` in
`core/base/sync/docs/engineering/orchestration.md`; here is what we watch.

| Parameter | Guideline | Sign of a problem |
| --- | --- | --- |
| **Reading** | a file over ~150 lines in parts: `Grep -n`, then `Read` with `offset`/`limit`; do not reread | many oversized `Read` responses, `cat` of several files at once |
| **Command output** | up to 12,000 characters; longer goes to a file, a summary into context | Bash tops the list of oversized responses; many "whole reads of saved command output" (15 per agent on 2026-12-31: the limit alone saves nothing) |
| **Agent context** | ≤ ~200k, up to ~60 calls | more — the unit should have been split |
| **Main chat context** | compaction at 400k; `/compact` between phases from ~250k | every call reads the whole history |
| **Cache** | main chat 1 hour, subagent 5 minutes; do not change the common beginning mid-work | cache writes are large compared to reads; an agent waits for a long build |
| **Number of subagents** | agents pay off from two independent units of 10+ files each, or when reading would fill the context; a start costs 60–80k | an agent for 1–3 files; or one agent for everything with context over 200k |
| **Unit size** | 10–20 files of one module and ~40 calls; > 25 files or > ~8 requirements — split, < ~5 — merge | many fixes after the report |
| **Model and effort** | work by a sample — Sonnet; Opus with a named reason | most implementers run on Opus |
| **Wake-ups** | a sub-session writes only when done, blocked or needing a decision | many short reports |
| **Permanent context** | `CLAUDE.md` has only what every conversation needs; the rest is in skills and rules on demand | rules retold in `CLAUDE.md`, agent and skill |
| **Language** | what agents read is English: the same rules take 18% fewer tokens than in Ukrainian (Opus, 2026-12-30) | Ukrainian text in rules or skills |
| **Rules an agent reads** | the language style always, architecture by the table "What to read": a C# implementer starts with 14–21k tokens of rules instead of 35k (Opus, 2026-12-30) | an agent is told to read a rules file "in full"; "agents that opened no rules file" is not near zero: a softer text saved tokens because 16 of 25 implementers skipped the rules (2026-12-31) |
| **MCP and tools** | only those approved for the project | a server is available but has zero calls |
| **Repeated work** | quick gates for a merge where a full run goes every night, otherwise full ones once before the report and once after the merge (`O10`) | every agent runs the same tests |

## 1. Measure

```sh
python tools/session_usage.py [project…] --days 7 > private/usage/<project>.txt
```

It gives tokens by model, the largest context, oversized responses, agents over the limit, MCP servers available and
really called, agents that opened no rules file and saved output read whole.
Logs can take gigabytes, so run it in the background; never read the logs themselves into context. The window is by
file date: an old
session used this week counts in full.

Size of what is always read: `wc -c` for `CLAUDE.md`, agents, skills. In a live session: `/context`.

Usefulness of rules: which numbers reviews and fixes mention. No hits makes a rule a candidate for review, not a
verdict.

## 2. Find

Compare the measurements with the table. `harness-auditor` checks rules and agents: contradictions, duplicates, stale
content,
boundaries, cost.

| Sign | What to do |
| --- | --- |
| the same in several files | keep one place, the rest refers to the number |
| a machine already checks the rule | shorten to the name of the check |
| a machine could check the rule | build the check, shorten the text |
| a skill or agent retells rules | remove the retelling |
| two rules contradict | ask the user, then keep one |
| change history in a rule's text | move to `docs/decisions.md` |

## 3. MCP and tools

Every server adds tool names and its instructions to the context, even when full descriptions load on demand. It is
also outside
access. So **the user approves** the list for each project: when connecting, at every review and when a new server
appears.

1. Take from the measurement: available, used, zero calls.
2. Ask the user with a table: server — why this project needs it — what it can change outside — recommendation. Show
   the app's own
   servers (`ccd_*`, `terminal`, `Claude_Browser`) separately: orchestration uses them.
3. Write what is approved to `mcp` in the registry (`projects.local.json`); an empty list means none.
4. Configure the project, on the user's word:

| What | Where |
| --- | --- |
| a server the project needs | the project's `.mcp.json` and `enabledMcpjsonServers` in `.claude/settings.json` |
| turn off a server from `.mcp.json` | `disabledMcpjsonServers` |
| remove a user, plugin or connector server | `permissions.deny`: `"mcp__<server>"` — its tools leave the context too |
| keep a server, forbid an action | `permissions.deny`: `"mcp__<server>__<tool>"` |
| give a server to one agent only | `mcpServers` in the agent's frontmatter |
| agents need no MCP | explicit `tools` without `mcp__*` |

Claude Code has no "only these servers" key for a project, so a new user server is visible everywhere until denied:
`session_usage.py` shows it as not approved. Tokens and keys live only in environment variables, not in `.mcp.json`.
Source:
[MCP](https://code.claude.com/docs/en/mcp.md), [permissions](https://code.claude.com/docs/en/permissions.md); checked
2026-12-30.

## 4. Apply

1. Proposals as a table: what, how much it saves (measured or estimated), what it risks. Deleting or weakening a rule
   needs the user's
   word; an exact duplicate can be removed without asking.
2. One kind of change at a time, otherwise you cannot see what made the work worse.
3. Never reuse the number of a cancelled rule.
4. Check with the gates, and a skill or agent with the same task before and after.
5. Decisions and numbers go to `docs/decisions.md`, without project names. Measure again in one or two weeks and
   compare; if it did not
   help, revert.
