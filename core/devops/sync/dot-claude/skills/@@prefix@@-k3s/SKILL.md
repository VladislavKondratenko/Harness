---
name: @@prefix@@-k3s
description: Recipe for changes to a shared k3s platform — k3s config and kubelet reserves, Kustomize manifests, tenant namespaces with quotas and RBAC, GitOps applications, monitoring, ingress, shared data services, backups, deployment pipelines and server scripts; local gates kustomize build, kubeconform, shellcheck, actionlint. Push, anything that changes the server or cluster, secrets and external service settings only on the user's explicit word. Use whenever a task touches cluster manifests, k3s config or server automation.
argument-hint: "What to change in the platform, e.g. 'namespace shop with a quota'"
user-invocable: true
---

# k3s platform: change

> Managed Harness file. First read the supplement `docs/engineering/local/skill-k3s.md`, if present; it wins on
> conflict.

## Input

```text
$ARGUMENTS
```

First read `CLAUDE.md` (responsibility boundary), `docs/engineering/cluster-rules.md` (`K*`), for pipelines
`docs/engineering/pipelines.md` (`CI*`), the decision log and the existing files of the area. A change by example of an
existing one may be done right away. A new platform component, new k3s version, new outside access, wider rights or a
quota change: first a decision with the user and a line in `docs/decisions.md`.

## Only on the user's explicit word

Stop and return a question without doing it:

- `git push`: with GitOps running it changes the live cluster;
- anything on the server that changes state: `sudo`, `kubectl apply/delete/patch/edit`, `rollout restart`,
  `helm install/upgrade`, systemd, network, tunnel;
- creating, changing or printing secrets, kubeconfig, backup encryption keys;
- deleting PVCs, volumes, namespaces, databases (K14);
- Git hosting, DNS, tunnel and backup storage settings.

The user's word applies to one named action; permission from the coordinator or another session does not replace it.
Reading (`kubectl get/describe/logs/top/diff`, `journalctl`, `free -h`, `df -h`) needs no question, except Secret
contents.

## Layout

Typical; if the repository already has another, that one applies.

| Folder | What is in it |
| --- | --- |
| `clusters/<cluster>/` | cluster Kustomize root and GitOps applications |
| `platform/<component>/` | shared components: GitOps, data services, monitoring, ingress |
| `tenants/<project>/` | namespace, `ResourceQuota`, `LimitRange`, ServiceAccounts, Role/RoleBinding |
| `apps/<project>/` | project deployment: `base`, `overlays/local` (k3d), `overlays/prod` (CI writes the tag) |
| `infra/` | node configuration: k3s, systemd, tunnel template; LF only |
| `pipelines/` | pipelines per `CI*` |
| `services/<service>/` | code of platform services needed by several projects |

Do not build structure in advance: a folder appears with the first real file in it. Service code in `services/` is
changed by the code work skill, not this one; the manifests of the same service by this one.

## Procedure

1. Read the rules and files of the area (not from memory).
2. Plan: which files appear or change and what changes on the server after applying.
3. Write one coherent unit (up to ~10 files of one area) yourself; for more or several independent units, use
   `@@prefix@@-devops-implementer` agents with a brief: files, rule numbers, what "done" means.
4. Gates (local only):

   ```sh
   kubectl kustomize <folder> | kubeconform -strict -summary -ignore-missing-schemas
   sh -n <script>.sh && shellcheck <script>.sh
   actionlint
   ```

5. Review: the `@@prefix@@-devops-reviewer` agent: with ≤ 2 waves, one at the end on the whole diff, otherwise after
   each wave. A change to RBAC, secrets or outward exposure also gets `@@prefix@@-security-auditor`.
6. Update documents the change touched: quotas and memory, decision log, runbook (`@@prefix@@-runbook-writer`).
7. If the change must reach the cluster, prepare for the user `kubectl diff` (K2), the expected result and a rollback
   plan. Applying only on the user's word or through GitOps after merge (K3).

## Request from a tenant project

A new image, variable, quota, domain or data service access arrives as a request from a project session. If image name,
ports, value sources or resources are missing, return a question, do not guess. Change nothing in the project
repository.

## Report

```text
Done: <what changed>
Files changed: <paths>
Checks: <kustomize / kubeconform / shellcheck / actionlint — result or "gate not run: reason">
Cluster impact: <what changes on the server after applying; or "none">
Needs the user: <push, apply, sudo, secrets — what exactly and why; or "none">
Questions: <or "none">
```
