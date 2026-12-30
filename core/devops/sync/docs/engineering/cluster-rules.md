# Cluster work rules (`K*`)

> Managed Harness file: do not edit in the project. Project supplement: `docs/engineering/local/cluster-rules.md`,
> if present; it wins on conflict.

Mandatory for people, platform repository agents and project agents working with their own namespace. If you want to
break one systematically, change the rule instead of bypassing it.

- **Platform**: the repository that owns the cluster: k3s, shared services, deployment, access.
- **Tenant project**: the application repository deployed on this platform in its own namespace.
- **User**: the platform owner the main chat talks to.

Addresses, names, quota numbers, retention periods and schedules are not written here: their place is the platform
documentation.

## Changes

- **K1. Everything is in Git.** The cluster state is described by the files of the platform repository and project
  repositories. A manual change not repeated in Git counts as a defect.
- **K2. Diff first.** Before any manual apply: `kubectl diff -k <folder>` or `kubectl apply --dry-run=server`; the user
  sees the result before applying.
- **K3. With a GitOps controller, only GitOps.** When Argo CD (or another controller) is installed, changes go through a
  commit; by hand only diagnostics and emergency recovery on the user's word, followed by a commit (K1).
- **K4. Secrets outside Git and prompts.** Manifests hold only Secret names. Values are created on the server from an
  environment file (`kubectl create secret ... --from-env-file`) or stored in Git encrypted with the cluster key;
  the repository holds only `*.example` templates without values. Do not print Secret contents.
- **K5. Versions are pinned.** Versions of k3s, Helm charts and images explicit (no `latest`); an update is a separate
  change with a justification and a link to release notes.

## Resources

- **K6. A namespace per project.** Shared things live in separate platform namespaces. Every project namespace has a
  `ResourceQuota` and a `LimitRange` with default values; the memory distribution is recorded in a platform document.
- **K7. Requests and limits on every container**, without exceptions, including init containers, Jobs and CronJobs.
  Without limits one pod can exhaust node memory and take away SSH access.
- **K8. System reserve.** Kubelet reserves memory for the OS and SSH: `system-reserved`, `kube-reserved`,
  `eviction-hard`. The sum of platform `limits` and project quotas together with the reserve does not exceed physical
  memory.
- **K9. Logs do not fill the disk.** Container log rotation (`container-log-max-size`, `container-log-max-files`),
  a limited systemd journal, log stores with a set retention period.

## Access

- **K10. An agent is not a cluster admin.** A project agent has a kubeconfig with rights only to its namespace
  (Role + RoleBinding on a separate ServiceAccount). `cluster-admin` is only the user's.
- **K11. Bots and automation: least privilege.** A ServiceAccount only in its own namespace, only the needed verbs and
  objects by name where possible; no `exec` and no reading Secrets.
  - Rights are judged by what can be done with them, not by the name: whoever can create a pod or change a pod template
    (`create` Jobs, `patch` deployments) can mount any Secret of that namespace. So such a token is guarded like the
    Secrets themselves, and where only one scenario is allowed, it is narrowed by an admission policy.
  - A project namespace has Pod Security no lower than `baseline`: no privileged pods, `hostPath` or node network.
  - Bot user input is only a choice from a list of allowed names, never command text.
- **K24. Server scripts only with their own credentials.** A script, bot or timer on the node does not use the admin
  kubeconfig: reads and actions go through separate ServiceAccounts (K11).
  - Token files are accessible only to the owner (600); the script refuses to run if permissions are wider.
  - A secret is passed through stdin or a file, not as an argument: arguments are visible in the process list.
  - A systemd unit sees only the folders it needs (an allowlist, not a denylist) and has no container socket.
  - `kubectl` arguments come from settings files, never from message text.

## Data

- **K12. A backup of every database off the server.** A volume on the node disk is not a copy. Every database has a
  CronJob: dump → encryption → storage off the server; a separate folder and encryption key per project. Restore from a
  copy is verified regularly and automatically: an unverified copy does not count. The platform copies, the project is
  added to its list. An exception (cache, queue) only by an explicit decision that records what exactly is lost; whoever
  cannot lose events keeps an outbox in its own database.
- **K13. Migrations with a dump before them.** How to apply them is the project's decision. If the service
  migrates at startup, a separate Job takes the dump before the services, and the startup probe gives migrations time.
  If there is a separate migration Job, it first dumps the database and runs after the database is ready but before
  the services. In Argo CD this is a `Sync`
  hook with wave −1 (database in wave −2); `PreSync` does not fit: on the first deployment there is no database yet.
- **K14. Deleting a PVC, namespace or database** only on the user's word and only after a verified fresh backup.

## Shared data services

- **K17. One instance for all projects.** Databases, cache and broker live in the platform namespace and belong to it. A
  project does not deploy its own database or broker; a new one needed is a platform decision.
- **K18. A project is a guest, not an administrator.** A project has everything of its own separately, and admin
  passwords stay in the data services namespace:

  | Service | Project isolation |
  | --- | --- |
  | PostgreSQL | own database and owner role without superuser; service roles prefixed with the project; `CONNECT` revoked from `PUBLIC` |
  | MongoDB | own user with rights only to its database, which is also `authSource` |
  | Redis | ACL user with only `<project>:*` keys and channels and a list of allowed commands, no admin ones; own database number |
  | RabbitMQ | own vhost and a user without tags with rights only in it |

  - The database and owner are created by a platform Job, not by a person by hand (K1).
  - A project with a database per service (2026-12-25): databases `<project>_<service>`; a service role has access only
    to its own database.
- **K19. Access by namespace label.** A data service NetworkPolicy admits only namespaces with the access label for that
  service; the platform sets the label in the project namespace manifest.
- **K20. Data service resources are in the platform quota**, not the project's; backup of every database separately
  (K12).

## Dashboards and outward exposure

- **K21. Dashboards only from the internal network.** A dashboard Ingress has TLS and a source network restriction. No
  NodePort, LoadBalancer or public name for dashboards.
- **K22. Every dashboard has its own login**, no anonymous access; admin passwords are in the user's password manager,
  initial secrets are deleted after first login.
  Exception (2026-12-20): a Secret from which a dashboard reads the login at every start stays in the cluster as the
  password source; change the password through this Secret, not in the UI.
- **K23. Public only through one entry to a specific name.** The tunnel or reverse proxy knows only the listed public
  domains, without `*` patterns; a new public name is the user's decision. No other ports are opened outward.

## Deployment

- **K15. Probes are mandatory.** Every service with traffic has `readinessProbe` and `livenessProbe`; updates are
  rolling, a new pod gets traffic only after readiness.
  The old pod stops only after `lifecycle.preStop.sleep` (10 s): during this time ingress and kube-proxy remove it from
  endpoints, and requests do not fly to a process already stopping (2026-12-22: without this, 502/504 on every release).
  `terminationGracePeriodSeconds` ≥ preStop + the app's graceful shutdown time (.NET is 30 s by default → 45).
- **K16. The same manifests locally and on the server.** Kustomize: `base` + `local` (k3d) and `prod` overlays;
  differences only in overlays.
