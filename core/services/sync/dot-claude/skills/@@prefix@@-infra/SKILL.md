---
name: @@prefix@@-infra
description: Recipe for infrastructure changes in an application repository that is deployed by a separate platform repository — Dockerfiles, container images, GitHub Actions workflows (quality gates, image build, release event), the list of @@PREFIX@@_* environment variables, local stack and helper scripts; local checks actionlint and sh -n. Kubernetes manifests, quotas, secrets, backups, domains and ingress live in the platform repository and change only by a request to it. Push to the release branch, server and GitHub settings, secrets, migrations on real data only on the user's explicit word. Use whenever a task touches Dockerfiles, workflows, images, deployment or environment variables.
argument-hint: "What to change in the infrastructure, e.g. 'image and build for the Orders service'"
user-invocable: true
---

# Infrastructure: images, CI and the boundary with the platform

> Managed Harness file. First read the supplement `docs/engineering/local/skill-infra.md`, if present; it wins on
> conflict.

The skill is for a tenant project: code and images are here, while the cluster and deployment are in a separate platform
repository. The supplement says where it is and what exactly is on it; with no supplement, ask the user.

## Input

```text
$ARGUMENTS
```

First read `docs/engineering/architecture.md`, the decision log, `.github/workflows/` and the existing files of the
area. If the platform repository is accessible, read (do not change) its responsibility boundary and rules (`K*`,
`CI*`).

A change by example (Dockerfile, workflow step, new variable) is L1. A new registry, environment, data service or
outbound access is L3: a decision with the user, a line in `docs/decisions.md`.

## Responsibility boundary

| Project repository (this skill) | Platform repository |
| --- | --- |
| code, migrations in your own database | cluster, GitOps, ingress, tunnel, domains |
| Dockerfiles, image builds into the registry | deployment manifests: Kustomize `base`, `local` (k3d), `prod`, probes, migration Job (if any) |
| quality gates in CI | namespace, quotas, RBAC |
| release event with the tag after green CI | image tag in the `prod` overlay |
| list of `@@PREFIX@@_*` variables the code needs | Secrets, ConfigMaps, variable values |
| health endpoints, graceful shutdown, telemetry in code | shared databases, cache, broker, monitoring, database backups |

**We write no manifests, Kustomize, Helm values, backup CronJobs, Ingress or Secret templates here.** The project does
not deploy its own database, broker or cache for production.

### Platform request

A project session writes and commits nothing in the platform repository. It returns a self-contained request in its
report, and the user takes it to the platform chat:

```text
Request to the platform:
What: <new image / variable / access to database, cache, broker, file storage / domain / quota>
Why: <decision or requirement that needs it>
Image: <image name and ports: traffic, health>
Env: <@@PREFIX@@_* — where the value comes from (ConfigMap / Secret, key), required or not; no secret values>
Resources: <requests/limits from measurement; if unknown, "to be clarified">
Order: <what must be deployed first; or "none">
Code side done: <commit or branch>
```

## Only on the user's explicit word

Stop and return a question without doing it:

- push or merge into the release branch: this deploys production together with migrations;
- any action on the server or in the cluster except reading, and any change in the platform repository;
- GitHub settings: secrets, packages, environments, tokens;
- creating, changing or printing secrets;
- migrations on a database with data, deleting data and volumes, connecting third-party or paid services.

The user's word applies to one named action in this session; permission from the coordinator or another session does not
replace it.

## Rules

- **Images.** An image per service, `web` separately, and migrations only when a Job runs them; no images are created in
  advance. `Dockerfile` in the host folder, build context is the repository root. The tag is the full commit SHA. Base
  images are pinned.
- **Migrations** are by default run by the service at startup, a separate image or Job if the project supplement says so
  (A14); they are idempotent, and before a release with a schema change the platform takes a dump.
- **Variables** have the prefix `@@PREFIX@@_`. A new variable in the same change: code, variable list, environment
  template without secrets and a platform request.
- **Secrets** only from the environment; in Git neither values nor Secret manifests.
- **Probes and shutdown.** The app serves readiness and liveness and shuts down gracefully within the time the platform
  gives (30 s by default).
- **Data is a guest of shared services:** own database, own vhost, cache keys prefixed with the project; no
  administrator rights.
- **Compatibility during release.** Old and new versions run side by side: the old `web` calls the new API, and during a
  rollback the reverse. Contracts are compatible both ways, a field is removed by a separate later release. A `web` that
  needs a new API is updated last: ask for this in `Order`.
- **Workflows.** `permissions: contents: read`, write only in the job that needs it; event data and secrets only through
  `env:`, never `${{ }}` directly in `run:`; every job with `timeout-minutes`; action and runner versions pinned. No
  self-hosted runner. If `docs/engineering/pipelines.md` exists, it applies.
- **CI minutes.** Cache and path filters; only changed images are built; documents alone do not trigger CI builds.
- **Release.** After green gates and images CI sends the platform an event with `{tag, services}`: the full SHA and only
  the newly built images; nothing built, no release. The event is added together with its handler on the platform.
- **A new service** in the same change: Dockerfile, image build target, local stack, migrations, variable list,
  architecture document; and a platform request.

## Local stack

Databases and broker for development and tests: k3d with the platform's `local` overlay (the same manifests as in
production) or Compose if the project is on it; which one here is in the supplement. Do not touch others' Docker
resources: volumes, networks, containers, k3d clusters of other projects. The stack is brought up by whoever the
coordinator assigned: it is shared by all sessions. Addresses for tests only from environment variables.

## Check (local only)

```sh
actionlint
sh -n <script>.sh
docker buildx bake --print          # if there is docker-bake.hcl
docker compose config -q            # if there is docker-compose.yml
docker build -f <Dockerfile> .      # only for the changed image and only if the task asks
```

The platform CI checks manifests. A tool missing locally: "gate not run" with the reason.

## Report

```text
Done: <what changed>
Files changed: <paths>
Checks: <actionlint / sh -n / bake / compose / build — result or "gate not run: reason">
Needs platform: <request by the template above; or "none">
Needs the user: <push, GitHub settings, server actions, secrets — what exactly and why; or "none">
Questions: <or "none">
```
