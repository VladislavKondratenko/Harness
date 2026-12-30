# CI/CD pipeline rules (`CI*`)

> Managed Harness file: do not edit in the project. Project supplement: `docs/engineering/local/pipelines.md`, if
> present; it wins on conflict.

The rules (2026-12-20) apply to the platform repository and to the projects it deploys. Written for GitHub Actions.
A project repository is moved to them by its own session, not by the platform session.

## Layout

- **CI1. A `pipelines/` folder in the root**, next to `src/`, `web/`, `tools/`. In it:
  - `pipelines/<component>/action.yml`: the pipeline of one component (service, platform layer, app);
    the folder name is the component name in `snake_case`, e.g. `pipelines/orders_service/`;
  - `pipelines/components/<action>/action.yml`: shared components with parameters (`inputs`): image build, Kustomize
    check, tag write and so on.
- **CI2. `.github/workflows/ci.yml` is only a coordinator**: triggers, component selection, job permissions and
  environments. It has no build or deployment steps, only `uses: ./pipelines/<component>`. GitHub reads workflows only
  from `.github/workflows/`, so we create no other files there, except separate coordinators with another schedule
  (e.g. nightly tasks), and those likewise only call `pipelines/`.
- **CI3. A component pipeline is a composite action** (`runs: using: composite`). Stages (`validate`, `build`, `deploy`)
  are selected by the `STAGE` input; each stage is a call to a component from `pipelines/components/`.

## Formatting

- **CI4. The first line is a header comment**: what the pipeline does and how it is deployed
  (`# Validate & deploy Orders …`).
- **CI5. Variables in a block at the start**: in the coordinator `env:`/`inputs`; in a component pipeline `inputs` with
  `default` under a `# Variables` comment: project name, paths, deployment files. Pipeline input names are
  `UPPER_SNAKE_CASE`, like `DEPLOY_PROJECT`, `DEPLOY_ENV`; shared component inputs are `snake_case`.
- **CI6. Repetition through YAML anchors** (`&name` / `*name`), where the syntax supports them (path filters, lists).
- **CI7. Comments in English**, identifiers, job and step names in English. Old Ukrainian comments are translated only
  when the code next to them changes. Coordinator jobs: `changes`, `common`, `trigger_<component>`,
  `deploy_<component>`; for components whose image this same repository builds, also `build_<component>` between them:
  the only job with `packages: write`.

## Triggers

- **CI8. Automatically by changed paths**: a `changes` job (`dorny/paths-filter`) with a path list for each component,
  including its folder in `pipelines/` and the shared components it uses.
- **CI9. Manually: `workflow_dispatch` with a choice**: `DEPLOY_PROJECT` (`*` for all, or one component), `DEPLOY_ENV`,
  if needed `DEPLOY_TAG`. The option list is the full list of components.
- **CI10. Deployment only from the release branch** (typically `main`) and only in the `deploy_<component>` job with the
  `environment:` of the matching environment. With GitOps deployment is a tag commit into the platform repository, and
  the controller syncs.

## Security and resources

- **CI11. Least privilege**: `permissions: contents: read` for the whole workflow; write only in the job that needs it
  (deployment, image publishing).
- **CI12. Event data and secrets only through `env:`**, never `${{ }}` directly in `run:`; external data (tags, branch
  names) is checked against a pattern before use (tag: `^[0-9a-f]{40}$`).
- **CI13. Every job has `timeout-minutes`**; deployments have `concurrency` without cancellation.
- **CI14. Versions are pinned**: actions (`actions/checkout@v7`), runner images (`ubuntu-24.04`, not `ubuntu-latest`),
  tools. A new version is a separate change with a reason.
- **CI15. A self-hosted runner** (if any) runs only jobs from the release branch, never from `pull_request`.

## Check

`actionlint` for `.github/workflows/`; for `pipelines/**/action.yml`, a look in review
(`@@prefix@@-devops-reviewer`) and a green CI run after push.
