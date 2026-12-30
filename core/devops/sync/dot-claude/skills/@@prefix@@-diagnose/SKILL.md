---
name: @@prefix@@-diagnose
description: Read-only diagnosis of the server and k3s cluster — pods in CrashLoopBackOff or Pending, OOMKilled, memory or disk pressure, site not reachable through the tunnel or ingress, GitOps out of sync, node or hardware health. Uses only reading commands (kubectl get/describe/logs/top/events, journalctl, free, df); returns the cause and a proposed fix that the user approves. Use when something on the server or in the cluster misbehaves.
argument-hint: "What is wrong, e.g. 'the orders pod is in CrashLoopBackOff'"
user-invocable: true
---

# Server and cluster diagnosis (read only)

> Managed Harness file. First read the supplement `docs/engineering/local/skill-diagnose.md`, if present; it wins on
> conflict.

## Input

```text
$ARGUMENTS
```

How to connect to the server is in the supplement or in the project's `CLAUDE.md`; if neither, ask, do not guess. Change
nothing: neither in the cluster, nor in the system, nor in files. You propose a fix; it is applied on the user's word,
through Git (K1, K3) or by hand after `kubectl diff` (K2).

## Commands

Allowed:

- `kubectl get|describe|logs|top|events|diff|auth can-i`, `kubectl get ... -o yaml`, except Secrets: do not read or
  print their contents (K4);
- `systemctl status`, `journalctl -u <unit> --since ...`, `free -h`, `df -h`, `du -sh`, `uptime`, `sensors`,
  `ss -ltnp`, `crictl ps|logs|images`;
- `sudo -n` only for reading and only for commands the user has already permitted (e.g. `smartctl -a`).

Forbidden: `apply`, `delete`, `patch`, `edit`, `rollout`, `scale`, `exec`, `cp`, any editing and restarting.

Logs contain tokens and personal data: in the report only the needed line, sensitive parts masked.

## Procedure

1. Symptom → snapshot: `kubectl get nodes,pods -A -o wide`, `kubectl top nodes`, `kubectl top pods -A`,
   `kubectl get events -A --sort-by=.lastTimestamp | tail -40`.
2. Narrow to the object: `describe` (restart reason, `OOMKilled`, `FailedScheduling`, probes), `logs --previous`.
3. Resources: whether the pod hits its `limits`, whether the namespace quota is enough, whether the node is under
   `MemoryPressure`/`DiskPressure` (K6–K9).
4. Entry from outside, along the chain: DNS → tunnel or proxy → ingress controller → Service/Endpoints → pod.
5. Deployment: what GitOps applied last, whether it matches Git, how the migration Job ended.
6. Hardware: power, temperature, disk state.

## Report

```text
Symptom: <what we see>
Cause: <cause with evidence: command and output line>
Fix: <what to change: a file in Git (of which repository) or a server action; kubectl diff command to check>
Rollback: <how to revert>
Needs the user: <which action needs the user's word; or "none">
Not checked: <what could not be checked and why>
```

Cause in application code or image: the fix is in the project repository; say in which and which file. If the problem
repeats, propose a rule.
