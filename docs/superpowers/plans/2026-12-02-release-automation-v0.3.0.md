# Release Automation v0.3.0 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Recreate compatible Dependabot workflow upgrades as independently reversible PRs and prepare a traceable, safer v0.3.0 release path.

**Architecture:** Keep routine workflow dependency upgrades in two narrowly scoped PRs. Put release-specific action upgrades, a no-push preflight, delayed `latest` promotion, and the rollout record in a third PR. Each PR starts from current `main`, is squash-merged, and has a dedicated rollback commit.

**Tech Stack:** GitHub Actions, Docker Buildx, Helm, kind, shell validation, GitHub pull requests and issues.

**Spec:** `docs/superpowers/specs/2026-12-02-release-automation-v0.3.0-design.md`

## Global Constraints

- Start every PR branch from current `origin/main`; do not adopt stale Dependabot branches.
- Preserve existing image names, release version tags, DMTCP `AGENT_IMAGE` handoff, chart attachment, and generated release notes.
- Use squash merges and record the resulting SHA for a one-commit pre-release rollback.
- Do not create or push the `v0.3.0` tag without explicit publication authorization.
- Do not update Go/Kubernetes/controller-runtime/DMTCP/Ubuntu/Alpine runtime dependencies in this release.
- Verify workflow syntax with `actionlint` and rely on GitHub PR Checks for hosted-runner behavior.

## Review Focus

- A Docker action reference remains at its old major version in a workflow not changed by the expected PR.
- DMTCP ceases to build from the exact versioned execution-agent image in the release workflow.
- A failed chart or GitHub Release publication still advances a mutable `latest` image tag.
- The preflight workflow pulls or publishes a registry artifact instead of testing only local candidate images.
- The rollout checklist omits the deployed Helm revision or immutable image digests needed for recovery.

### Task 1: Recreate the Go setup action upgrade

**Files:**
- Modify: `.github/workflows/pr-checks.yaml:21`
- Modify: `.github/workflows/dockerbuild-operator.yaml:24`

**Interfaces:**
- Consumes: `operator/go.mod` as the existing `go-version-file` input.
- Produces: GitHub-hosted Go setup using `actions/setup-go@v6` in the PR and
  operator image workflows.

- [ ] **Step 1: Create `codex/dependabot-setup-go-v6` from `origin/main` in an isolated worktree**

Run: `git worktree add -b codex/dependabot-setup-go-v6 /tmp/mycedrive-k8s-setup-go-v6 origin/main`

Expected: the new worktree is clean and its HEAD matches `origin/main`.

- [ ] **Step 2: Change the two `actions/setup-go@v5` references to `actions/setup-go@v6`**

Keep `go-version-file` and cache inputs byte-for-byte unchanged.

- [ ] **Step 3: Validate the workflow update locally**

Run: `git diff --check && docker run --rm -v "$PWD:/repo" -w /repo rhysd/actionlint:latest`

Expected: no whitespace errors and no actionlint findings. If the container
cannot run locally, record the exact limitation; GitHub PR Checks remain the
required hosted validation.

- [ ] **Step 4: Commit, push, and open the Go setup PR**

Commit message: `ci: upgrade setup-go action to v6`

Expected: PR targets `main`, describes the rollback as reverting its squash
commit, and waits for fresh PR Checks before merge.

### Task 2: Recreate Docker build workflow action upgrades

**Files:**
- Modify: `.github/workflows/dockerbuild-agent.yaml:25-34`
- Modify: `.github/workflows/dockerbuild-dmtcp.yaml:25-34`
- Modify: `.github/workflows/dockerbuild-operator.yaml:47-56`

**Interfaces:**
- Consumes: Docker Hub credentials, existing build contexts, and current tag
  expressions.
- Produces: the three main-branch image workflows using Buildx v4, Docker
  login v4, and Build & Push v7 without changing image publication semantics.

- [ ] **Step 1: Create `codex/dependabot-docker-actions-v4-v7` from `origin/main` in an isolated worktree**

Run: `git worktree add -b codex/dependabot-docker-actions-v4-v7 /tmp/mycedrive-k8s-docker-actions origin/main`

Expected: the worktree is clean and no release workflow file is modified in
this PR.

- [ ] **Step 2: Update Buildx, login, and build-push actions in the three image workflows**

Set `docker/setup-buildx-action@v4`, `docker/login-action@v4`, and
`docker/build-push-action@v7`. Preserve each context, `push: true`, and tag
expression exactly.

- [ ] **Step 3: Validate every changed workflow locally**

Run: `git diff --check && docker run --rm -v "$PWD:/repo" -w /repo rhysd/actionlint:latest`

Expected: no whitespace errors and no actionlint findings.

- [ ] **Step 4: Commit, push, and open the Docker action PR**

Commit message: `ci: upgrade Docker build actions`

Expected: PR targets `main`, includes an explicit rollback commit, and states
that the three main-branch image workflows must be observed after merge.

### Task 3: Harden v0.3.0 release preparation and release publication

**Files:**
- Modify: `.github/workflows/release.yaml`
- Create: `.github/workflows/release-preflight.yaml`
- Create: `docs/releases/v0.3.0.md`
- Create: `docs/superpowers/specs/2026-12-02-release-automation-v0.3.0-design.md`
- Create: `docs/superpowers/plans/2026-12-02-release-automation-v0.3.0.md`

**Interfaces:**
- Consumes: `GITHUB_REF_NAME`, Docker Hub credentials, release image names,
  Helm chart source, and the existing kind smoke-test behavior.
- Produces: a no-push commit-tied preflight, ordered immutable release
  publication, delayed `latest` promotion, and an auditable release record.

- [ ] **Step 1: Create `codex/release-v0.3.0-safety` from `origin/main` in an isolated worktree**

Run: `git worktree add -b codex/release-v0.3.0-safety /tmp/mycedrive-k8s-release-safety origin/main`

Expected: this worktree is clean; it does not depend on either prior PR.

- [ ] **Step 2: Write a failing release-workflow validation assertion**

Create a temporary shell assertion that confirms the pre-change release
workflow still tags images as `latest` in its build jobs and lacks a
`promote-latest` job. Run it before editing the workflow.

Run: `bash /tmp/assert-release-safety.sh .github/workflows/release.yaml`

Expected: FAIL because release publication is not yet ordered safely.

- [ ] **Step 3: Restructure `.github/workflows/release.yaml`**

Update its action references to Buildx v4, login v4, build-push v7, and
softprops release v3. Build jobs push only immutable versioned tags. Keep the
existing chart job's package, `gh-pages`, and GitHub Release stages, then add
a `promote-latest` job that depends on chart-job success and uses `docker
buildx imagetools create` to retag each released image as `latest`. Keep
DMTCP dependent on the agent job and preserve its versioned `AGENT_IMAGE`
build argument.

- [ ] **Step 4: Add `.github/workflows/release-preflight.yaml`**

Implement a manual-only workflow with required `release_version` input. It
checks out the selected ref, builds local images tagged
`preflight-${GITHUB_SHA}`, builds DMTCP with that exact local agent tag,
packages the chart with `${release_version#v}`, creates a kind cluster,
loads the local operator image, and verifies `/healthz`, `/readyz`, both CRDs,
and a `MigratableWorkload`. It must not log into Docker Hub, set `push: true`,
or create an external release.

- [ ] **Step 5: Add `docs/releases/v0.3.0.md`**

Document preflight evidence fields (commit, run URL, candidate tags, chart
checksum, digests), the two-node Mosquitto migration acceptance criterion,
required rollout issue format, human tag authorization, and recovery
procedures for pre-tag, partial publication, failed latest promotion, and
deployment rollback.

- [ ] **Step 6: Verify the changed workflow and documentation**

Run: `bash /tmp/assert-release-safety.sh .github/workflows/release.yaml && git diff --check && docker run --rm -v "$PWD:/repo" -w /repo rhysd/actionlint:latest && helm lint deployment/operator && helm template preflight deployment/operator >/dev/null && node --test operator/dashboard/*.test.js`

Expected: release assertion passes; actionlint, Helm checks, and dashboard
tests pass. Build the three production images locally as an additional
preflight when Docker is available.

- [ ] **Step 7: Commit, push, and open the release-safety PR**

Commit message: `ci: harden v0.3.0 release publication`

Expected: PR targets `main`, cites the release record, requires manual
preflight after merge, and declares that it does not authorize a release tag.

### Task 4: Merge gates and release handoff

**Files:**
- No source change unless a failed validation requires a separately reviewed fix.

**Interfaces:**
- Consumes: merged squash-commit SHAs, GitHub PR/CI runs, manual preflight
  output, deployment observation, and the rollout issue.
- Produces: either explicit release authorization evidence or a tracked,
  reversible release block.

- [ ] **Step 1: Merge the three PRs one at a time after their fresh checks pass**

Record each squash-merge SHA and post-merge workflow URL in the rollout
issue. Revert only that SHA if the associated workflow fails.

- [ ] **Step 2: Dispatch release preflight from current `main`**

Run it for version `0.3.0`, record its exact commit and results, and resolve
all failures before deployment validation.

- [ ] **Step 3: Validate a disposable two-node migration environment**

Use the exact preflight image tags and candidate chart, run one Mosquitto
migration to `Completed`, and record image digests, Helm release
name/namespace/revision, and recovery target.

- [ ] **Step 4: Stop for explicit tag-publication authorization**

Do not create `v0.3.0` or publish release artifacts until the rollout issue
contains all gates and a release owner explicitly authorizes publication.
