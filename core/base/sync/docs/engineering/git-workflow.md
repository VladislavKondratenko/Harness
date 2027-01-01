# Working with Git

> Managed Harness file: do not edit in the project. Project supplement: `docs/engineering/local/git-workflow.md`,
> if present; it wins on conflict.

The single place for rules on branches, commits, merging, push and pull request (`G*`). Read before the first such
action in a chat. Other documents, skills and agents only refer to these rules.

| Branch | Purpose | How code gets there |
| --- | --- | --- |
| `@@branch@@` | working branch: tasks start from it | merge of a task branch (G5–G9) |
| `main` | verified versions | if the working branch is different, only a release (G12–G14) |
| `feature/…`, `fix/…` | one task | commits |

In a project with only `main`, it is the working branch itself: G5–G9 apply to it, there is no G12 release, and G13
applies before every push. The project writes in the supplement what a push to `main` triggers (deployment,
migrations, CI, nothing). If it is not written, ask the user before the first push.

## Task branch

- **G1. From a fresh `@@branch@@`.** A new task is a new branch. Do not commit directly to shared branches (the first
  two rows of the table).

  ```sh
  git fetch --prune origin
  git switch @@branch@@
  git merge --ff-only origin/@@branch@@
  git switch -c feature/order-history
  ```

- **G2. Name**: `feature/<what>` for new, `fix/<what>` for a fix, `design/<what>` for the designer's work: in English,
  lowercase, hyphenated.
- **G3. Commits**: the message is in English, the first word is an action: `Add the order history`. Commit on the
  user's word; a sub-session commits to its own branch by itself. Others' uncommitted changes, `.DS_Store`, secrets and
  personal data are not committed.
- **G4. Sub-sessions.** A sub-session's `source_branch` is the coordinator's task branch, and for a separate task
  `@@branch@@`. Sub-sessions and subagents do not push and do not merge. The coordinator itself merges their branches
  into its task branch, `--no-ff`.

## Merging into `@@branch@@`

- **G5. On the user's word.** The word «зливай» ("merge") allows merging this branch, pushing `@@branch@@` and
  deleting the branch per G9. No PR is needed for this. The user may record standing consent in the project supplement.
- **G6. Checks first**: `sh tools/gates.sh --full` (or quick ones, if O10 allows it here) on the branch with `@@branch@@` pulled in; if only documents
  changed, `python tools/check_markdown.py` is enough. Name to the user what cannot be run on this computer (no SDK or
  Docker). If CI checks this part on a PR, propose a PR.
- **G7. Order.** Always `--no-ff`: history shows what arrived together.

  ```sh
  git fetch --prune origin
  git merge origin/@@branch@@              # in the task branch; conflict: G8
  sh tools/gates.sh --full                 # or quick: G6
  git switch @@branch@@
  git merge --ff-only origin/@@branch@@
  git merge --no-ff feature/order-history
  git push origin @@branch@@
  ```

- **G8. Conflict: stop and show the user:** the file, what is in `@@branch@@`, what is in the branch, and a
  recommendation. Resolve after their answer.
- **G9. After merging, delete the branch** locally and on GitHub, together with sub-session worktrees. First make sure
  all commits are already in `@@branch@@`, the worktree has nothing uncommitted, and what is needed from ignored files
  has been moved (O12).

  ```sh
  git merge-base --is-ancestor feature/order-history origin/@@branch@@ && echo merged
  git branch -d feature/order-history    # refused: do not switch to -D, find out why
  git push origin --delete feature/order-history
  ```

## Pull request

- **G10. Only when the user asked directly.** Base is `@@branch@@`. Merge when GitHub checks are green and the user
  allowed it; then G9. Exception: a release (G12), where a PR is mandatory.
- **G11. Push of a task branch** on the user's word; a request for a PR includes it. `--force` and `--no-verify` only
  on the user's separate word.

## Release and push to `main`

- **G12. A release goes only through a PR** from the working branch into `main` and only when the user directly said
  to release. There is no direct push to `main` then. If there are several people, they agree on a release among
  themselves: the chat does not assume another's consent but asks the user about it. Before it, always full gates (O10).
- **G13. Only the coordinator chat merges and pushes into `main`.** Before that, check the account:
  `gh api user --jq .login` against the owner from `git remote get-url origin` (case does not matter). Not the owner or
  the account is unknown: warn the user what exactly the push will trigger (project supplement) and that everyone will
  get the changes at once. Proceed only after their "yes" to this warning. If a push deploys production, the word for
  it is also consent to migrations: say so directly.
- **G14. Do not delete shared branches**, including in the release PR.

## Hooks

- **G15. In a new clone** enable once: `git config core.hooksPath .githooks`. Not enabled: propose it to the user, do
  not change the config yourself. The `pre-push` hook warns about a push to `main` not by the repository owner. This is
  a warning, not protection: without branch rules on GitHub the order rests on these rules.
