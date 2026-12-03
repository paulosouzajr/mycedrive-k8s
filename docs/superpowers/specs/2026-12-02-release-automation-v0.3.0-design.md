# Release Automation Upgrades and v0.3.0 Rollout Design

## Intent

Prepare MyceDrive v0.3.0 for release without putting the existing dashboard
and migration work at risk. Dependabot's stale GitHub Actions upgrades will be
recreated from current `main` as small, independently reversible pull
requests. A release record will make validation, rollout, rollback, and
problem tracking explicit.

## Goals

- Upgrade the supported GitHub Actions dependencies proposed by Dependabot.
- Keep each upgrade group independently reviewable and reversible.
- Preserve the current image, chart, and GitHub Release behaviour.
- Provide a v0.3.0 release and rollback checklist with named health signals
  and a single place to record failures.
- Ensure mutable `latest` image tags are promoted only after all versioned
  artifacts and the release record are available.
- Keep the Go/Kubernetes and container-base upgrades outside this release.

## Non-goals

- Merge any stale Dependabot branch directly.
- Change Go, Kubernetes, controller-runtime, DMTCP, Ubuntu, Alpine, or image
  runtime versions in this release.
- Create a release tag or authorize publication automatically.
- Change the dashboard, migration API, or chart functionality.

## Constraints

- Work is performed in an isolated branch based on `main` commit
  `8e13c3261fa0725d0829b03789e26ae9f5ed3b51`.
- Existing source files in the dashboard working branch are not modified.
- Every upgrade receives fresh PR Checks before it is merged.
- PRs are squash-merged. Rollback before publication is `git revert` of the
  recorded squash-merge commit, followed by fresh PR Checks.
- Release tags are never deleted or reused.
- A v0.3.0 tag is only created after the rollout checklist is complete and a
  human explicitly authorizes publication.

## Approaches considered

1. Merge the existing Dependabot PRs. Rejected because the branches are stale,
   several conflict, and some container targets are already unsupported.
2. Combine all Dependabot upgrades into one release. Rejected because a failed
   DMTCP, Go, or Kubernetes upgrade would make diagnosis and rollback broad.
3. Recreate only compatible GitHub Actions upgrades as separate PRs, document
   the release guardrails, and stabilize platform upgrades in later work.
   Selected because it gives the smallest rollback units and clear ownership
   of any release problem.

## Design

### Upgrade pull requests

Create three PRs from current `main`, each containing one logical rollback
unit and one squash merge commit:

1. **Go setup action**
   - Update `actions/setup-go` from `v5` to `v6` in
     `.github/workflows/pr-checks.yaml` and
     `.github/workflows/dockerbuild-operator.yaml`.
   - Fresh PR Checks prove the Go test workflow still runs. The post-merge
     `dockerbuild-operator` workflow is monitored before proceeding to the
     v0.3.0 tag.

2. **Docker workflow actions**
   - Update `docker/setup-buildx-action` from `v3` to `v4`,
     `docker/login-action` from `v3` to `v4`, and
     `docker/build-push-action` from `v5` to `v7` in the agent, DMTCP,
     and operator image workflows.
   - Preserve all existing inputs, tag formats, job dependencies, and the
     DMTCP `AGENT_IMAGE` handoff.
   - Monitor each post-merge main-branch image workflow before moving on.

3. **GitHub Release action**
   - Update Buildx, Docker login, Build & Push, and
     `softprops/action-gh-release` in `.github/workflows/release.yaml` to
     their refreshed major versions.
   - Preserve the chart attachment and generated release notes settings.
   - Add a manually triggered preflight workflow that builds all release
     images locally from the selected commit, gives them the traceable
     `preflight-<commit-sha>` tag, builds DMTCP from that exact agent image,
     packages the chart as a pre-release, and runs the kind operator smoke
     test from the same source tree. No preflight artifact is pushed.
   - Split release publication into ordered stages: publish immutable versioned
     images; package the chart, update the chart repository, and attach it to
     the GitHub Release; then promote mutable `latest` image tags. A failure
     leaves `latest` pointing at the known-good release.
   - Add `docs/releases/v0.3.0.md`, the release checklist and rollout record.
     The first production execution of the release action has an explicit
     pause and authorization point.

Each PR gets a single commit and is merged only after its own checks and
post-merge workflow observation. That makes `git revert <squash-commit>` the
normal code rollback path.

### Release record and problem tracking

Before release, open one GitHub issue titled `Release v0.3.0 rollout` and
link it from the PRs. Record every validation run and problem there using:

- affected PR/commit and workflow run URL;
- environment and image/chart version;
- observed failure and impact;
- mitigation or rollback commit;
- verification of the fix and the approver who closed the item.

The checklist requires the following gates:

1. All three upgrade PRs are merged and their PR Checks are green.
2. The post-merge agent, DMTCP, and operator image workflows succeed.
3. The manual preflight workflow succeeds on the exact release commit. Its
   run URL, commit SHA, preflight image tags, and chart archive checksum are
   recorded in the rollout issue.
4. A disposable two-node cluster installs the candidate chart and exact
   preflight image tags; `/healthz` and `/readyz` return HTTP 200, both
   `migratableworkloads.mycedrive.io` and `migrations.mycedrive.io` CRDs are
   Established, and a `MigratableWorkload` is accepted.
5. One Mosquitto migration scenario reaches `Completed` and retains service
   connectivity after restore. Its image tags and timeout are recorded.
6. The release owner records the deployed Helm release name, namespace,
   revision, chart version, and image digests, then explicitly approves
   pushing `v0.3.0`.

### Rollback policy

- **Before tagging:** revert only the failed upgrade PR, run PR Checks, and
  pause the release issue until the replacement passes.
- **During release automation:** do not reuse or delete the version tag.
  Record the failed job and every published artifact in the rollout issue.
  A partial version is quarantined: it is not deployed and `latest` remains
  unchanged. Repair the workflow in a new PR and release the fix under a new
  version after approval. If the GitHub Release exists but chart-repository
  publication fails, rerun or repair that publication before any latest-tag
  promotion.
- **After deployment:** use the release name, namespace, and prior revision
  recorded in the rollout issue with `helm rollback`; if the prior revision is
  unavailable, use an explicitly recorded known-good chart and immutable image
  tag. Do not assume `0.2.1` is the deployed target.

## Deferred platform upgrades

The Go/Kubernetes, controller-runtime, Ubuntu, Alpine, and Go image updates
remain separate follow-up work. They require a disposable-cluster migration
test (checkpoint, transfer, restore, and service connectivity) and must not
be bundled with v0.3.0's release-automation maintenance.
