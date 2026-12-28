# Plan: foulsystem/.github

Special org-level `.github` repository ([docs](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/about-dot-github-directories-and-repositories#the-github-repository)) serving three purposes:

1. **Org profile** — `profile/README.md` shown on https://github.com/foulsystem.
2. **Default community health files** — fallback for every org repo that lacks its own.
3. **Shared CI** — reusable workflows, composite actions and a Renovate preset,
   consumed by other repos at `@main` (a change here applies everywhere at
   once, like [spnngl/.github](https://github.com/spnngl/.github)).

**The repo must be public** (org profile + `workflow_call` from public repos
require it) and **it is the org's CI trust root**: whoever can push to `main`
controls the CI of every consuming repo. Hardening `main` (Phase 5) is not
optional polish.

## Status

Phases 1–5 and 7 are implemented. The repository settings and the `main`
ruleset are managed in foulsystem/meta (OpenTofu, `repos.tf`, `rulesets.tf`):
rebase merge only (no squash, no merge commit; the commit check guards every
commit that lands on `main`), every change through a pull request whose
`Required` check passes, no approval. The Allstar and Renovate apps are
installed on the org, the `prod` environment holds `APP_ID` and `PRIVATE_KEY`.
Still open: the Phase 6 rollout (no other repo calls these workflows or
extends the preset yet).

Every harden-runner blocks egress, to the endpoints the first runs on `main`
reported, except in the jobs running the caller's code: they audit it unless
the caller passes `allowed-endpoints`. Not observed yet, so to check on their first run: Scorecard's
publishing endpoints (Sigstore, api.scorecard.dev; this repository doesn't
publish) and `trivy-image-scan`'s scan job (no image here).

## Decisions

| Topic | Decision | Rationale |
|---|---|---|
| Workflow linting | **actionlint + zizmor + poutine** | Complementary: actionlint = correctness (expressions, runner labels, embedded shellcheck — subsumes plain schema validation), zizmor = security (template injection, unpinned actions, excessive permissions), poutine = what zizmor doesn't check: `unverified_script_exec` (`curl \| sh`), `untrusted_checkout_exec` (a build tool run on a PR's checkout in a privileged workflow), `known_vulnerability_in_build_component` (Actions with an advisory). poutine findings fail the job, like the others'. Plain JSON-schema validation adds nothing actionlint doesn't already check. |
| Conventional commits | **commit-check-action, check-only, every commit of the PR** | Purpose-built for PR enforcement: validates commits + PR title + branch naming (`cchk.toml`), rich PR feedback, SLSA 3 provenance, matching pre-commit hook. cocogitto rejected: its edge is release tooling (`cog bump`), which we don't use. |
| Secret scanning | **betterleaks** | Full-history scan, SARIF → code scanning. |
| Image/vuln scanning | **trivy: scheduled image scan + `trivy fs`/`trivy config` on PRs** | SARIF → code scanning; scheduled image scan (new CVEs appear without a commit), fs/config scan catches lockfile CVEs and IaC misconfig at PR time. |
| Dependencies | **Renovate hosted GitHub App + shared preset + config validator** | App runs org-wide, no per-repo cron workflow; one preset for the org; validator workflow catches broken configs in PRs. |
| Runner hardening | **step-security/harden-runner as step 1 of every job** | `egress-policy: block` + `allowed-endpoints`, the endpoints observed in `audit` first. Jobs running the caller's code (image build, Rust recipes) `audit`, unless the caller lists that code's endpoints in `allowed-endpoints`: then `block`. Container jobs (renovate-config) can't be hardened. |
| Images | **`build-image.yml`: build in the reusable workflow, push to ghcr.io, `actions/attest` provenance + Syft SPDX SBOM per platform, cosign keyless signature, all pushed next to the image** | Built inside the reusable workflow, the provenance's signer is our workflow, not the caller's: SLSA Build L3. Standalone Syft rather than BuildKit's SBOM: one SBOM tool for images and binaries, attested like the provenance. cosign for admission controllers that verify signatures rather than GitHub attestations. Grype rejected: overlaps Trivy. |
| Rust releases | **`release-rust.yml`: the caller's `just RECIPE TARGET` builds on a native runner per target; the workflow packs, makes a Syft SBOM, signs (cosign keyless), attests (SLSA provenance + SBOM) and publishes the GitHub Release** | The caller's recipe is already its CI build (foulwaf's `just musl`: Alpine container, mold, static-PIE checks), so releases ship what CI tested. The build runs in the reusable workflow: SLSA Build L3. cargo-auditable is the recipe's: the SBOM lists the crates it embeds, and the workflow fails without any. `extra-files` adds what only the build can make, e.g. the licence texts of those crates, to the archives and to the artifacts images are built from. Targets: x86_64/aarch64 Linux musl (static, checked), aarch64 macOS. |
| Security Insights | **`security-insights.yml` (spec v2.2.0) + `cue vet` against the official CUE schema** | The validation the spec documents and runs in its own CI. Schema fetched at the v2.2.0 tag's commit, SHA-256-checked; CUE binary pinned (Renovate), checked against the digest of its immutable GitHub release (no checksums file). Rejected: revanite-io/security-insights-action (latest CUE via a Node 20 action, schema fetched by tag unchecked, input interpolated in scripts), ossf/si-tooling (Go library, no binary). File named as in spec v2 (`security-insights.yml`, root or `.github/`), not v1's `SECURITY-INSIGHTS.yml`. |
| Rust CI | **`rust-ci.yml`: every job runs a recipe of the caller's justfile (check, coverage, MSRV, musl per target), cargo tools from `taiki-e/install-action`, one `Required` job** | The recipes are what developers run locally (foulwaf's `just check`), so the checks and the coverage floor stay the caller's and the workflow only wires them: runners, toolchain, cache, tools, upload. install-action fetches prebuilt, checksum-verified binaries, at the versions the caller pins, instead of compiling them each run. The coverage upload runs in its own job: the caller's code never gets `code-quality: write`. The cache is saved on the default branch only, so a pull request can't poison it. Scheduled jobs (fuzz, mutants, Kani, advisories) come later, not in the required check. |
| Pinning | **All third-party actions and tool versions pinned to SHA/digest** with `# renovate:` / version comments | Supply-chain safety; Renovate preset keeps them updated but must NOT pin our own `foulsystem/.github/...@main` references. |
| Docker Hub images | **`mirror.gcr.io`, then `public.ecr.aws/docker`, then Docker Hub**: a `hosts.toml` in `/etc/docker/certs.d/docker.io/` for dockerd, `buildkitd-config-inline` mirrors for BuildKit; every job on `ubuntu-26.04` (`-arm` for aarch64) | Docker Hub's pull limits. Docker 29's containerd image store reads `hosts.toml` at each pull (no daemon restart, unlike `registry-mirrors`, which can't take a path); `ubuntu-24.04-arm`'s Docker 28 has no containerd store. The runner's own pulls (`docker://`, `container:`) take no mirror: the image ref names `mirror.gcr.io`. |

## Phase 1 — Repository skeleton

- [x] `profile/README.md` — org profile (move/adapt current root `README.md` content).
- [x] Root `README.md` — document the reusable workflows: table of workflow / trigger / required job permissions / inputs, plus caller snippets (spnngl-style).
- [x] `LICENSE`.
- [x] Community health defaults (org-wide fallback): `SECURITY.md` only, to start. Reporting via GitHub private vulnerability reporting, 90-day coordinated disclosure ([OpenSSF guide](https://github.com/ossf/oss-vulnerability-guide)). Private vulnerability reporting is a per-repo setting, enabled by the org's code security configuration (hand-managed, see foulsystem/meta `repos.tf`), attached to all repos and the default for new ones.
- [x] `.github/actionlint.yaml` and `.github/zizmor.yml` for this repo itself.
- ~~`CODEOWNERS`~~ — removed: the ruleset requires no review (single member),
  so it only requested the owner's review on every PR, Renovate's included.

## Phase 2 — Reusable workflows (`.github/workflows/`, `on: workflow_call`)

All jobs: `permissions: {}` at workflow level, explicit per-job permissions,
`timeout-minutes`, harden-runner first step, every action SHA-pinned.

- [x] `commit-check.yml`
  - [commit-check-action](https://github.com/commit-check/commit-check-action) (SHA-pinned) on every commit of the PR; caller's `cchk.toml` respected if present.
  - Inputs: pass-through toggles (message, branch, PR title — defaults on).
  - Permissions: `contents: read`, `pull-requests: read` (plus `write` only if PR-comment feedback is enabled). Harden-runner: `block` (Python action — allow PyPI endpoints if it installs at runtime).
- [x] `lint-workflows.yml`
  - actionlint (pinned docker image by digest) + zizmor (pinned), reading caller's `.github/actionlint.yaml` / `.github/zizmor.yml`.
  - poutine (image pinned by digest, run offline: `--network none`, `--disable-version-check`), own job: findings fail it and go to code scanning (category `poutine`). Accepted findings: caller's `.poutine.yml`, the base branch's on a PR. Image rather than a `setup-poutine` action: the image is ko-built, digest-pinned like actionlint's, and needs no new action merged first.
  - Permissions: `contents: read`; poutine's job `security-events: write`. Harden-runner: `block`.
  - Callers also run it weekly (`schedule`), `scheduled.yml` daily here: an advisory for an Action already in use (`known_vulnerability_in_build_component`, zizmor's `known-vulnerable-actions`) fails a run without a workflow edit.
  - No scheduled `poutine analyze_org`: every repository is public and calls `lint-workflows.yml` weekly, and analyze_org can't read each repository's `.poutine.yml`, so it would re-report the accepted findings (run once, 2026-12-22: its only two findings were this repository's `.poutine.yml` entries, `unpinnable_action` on `scan-image` and `untrusted_checkout_exec` on `trivy-fs.yml`). Instead every repository calls `lint-workflows.yml`, foulsystem/meta included.
- [x] `betterleaks.yml`
  - Full-history secret scan on PRs (`fetch-depth: 0`), JSON report → SARIF (`betterleaks-sarif`) → code scanning. betterleaks 2: config and ignore file passed explicitly (no auto-discovery), ignore entries are SHA-256 fingerprints, no scan timeout (the job's `timeout-minutes` bounds it). Scan PR head commit (not the synthetic merge commit). Caller config: `.betterleaks.toml`, `.betterleaksignore`. Fork PRs: scan still fails the job, upload skipped (read-only token).
  - Input: `confidence` (default `medium`).
  - Permissions: `contents: read`, `security-events: write`. Harden-runner: `block`.
- [x] `betterleaks-github.yml`
  - Scheduled scan of the caller's PRs, issues and their comments for secrets (`--exclude=repos`: the history is `betterleaks.yml`'s); SARIF upload.
  - Input: `confidence` (default `medium`).
  - Permissions: `contents: read`, `issues: read`, `pull-requests: read`, `security-events: write`. Harden-runner: `block`.
- [x] `trivy-image-scan.yml`
  - Scheduled scan of the caller's ghcr.io images; SARIF upload; report-only (no fail — new CVEs arrive without commits).
  - Inputs: `packages` (whitespace-separated), `max-age-days`.
  - Permissions: `contents: read`, `packages: read`, `security-events: write`. Harden-runner: `block`.
- [x] `trivy-fs.yml`
  - `trivy fs` + `trivy config` on the caller's checkout for PRs (lockfile CVEs, IaC misconfig); SARIF upload; ignore file `.trivyignore.yaml`.
  - Gate policy: fails on Critical/High with a fix available; everything else report-only via SARIF. Input `fail` (default `true`) to turn the gate off. A caller's failing `trivy-fs` is intended: the fix exists, the pull request or the Renovate update takes it (decision 2026-12-22).
  - Permissions: `contents: read`, `security-events: write`. Harden-runner: `block`.
- [x] `dependency-review.yml`
  - GitHub native [dependency-review-action](https://github.com/actions/dependency-review-action) on PRs: blocks newly introduced vulnerable dependencies. Free on public repos (private needs GHAS).
  - Permissions: `contents: read`. Harden-runner: `block`.
- [x] `scorecard.yml`
  - Scheduled [OpenSSF Scorecard](https://github.com/ossf/scorecard-action) run, SARIF upload. Pairs with Allstar (same project family: Allstar enforces, Scorecard measures).
  - Permissions: `contents: read`, `security-events: write`, `id-token: write` (publish). Harden-runner: `block`.
- [x] `build-image.yml`
  - Build (Buildx, QEMU for foreign platforms, no cache: a PR-writable cache would poison releases) and push to `ghcr.io/OWNER/IMAGE` by digest, untagged; then, in jobs that run no caller code, SLSA provenance attestation, cosign keyless signature, and per-platform Syft SPDX SBOM attestations, pushed to the registry, and a per-platform scan-image gate (Critical with a fix, not in `baseline`); tags last, once all passed, so a tag never points at an unsigned or failing image.
  - Inputs: `image`, `tags`, `context`, `file`, `platforms`, `push` (`false` on PRs: build only), `baseline`, `allowed-endpoints`.
  - Permissions: `contents: read`, `packages: write`, `attestations: write`, `id-token: write`. Harden-runner: for the build (caller's Dockerfile), `audit`, or `block` if the caller passes `allowed-endpoints`; `block` for the others.
- [x] `release-rust.yml`
  - `v*` tag → build matrix (caller's `just` recipe, runner of the target's architecture, no write access, no OIDC token) → package matrix (static check, reproducible `REPO-TAG-TARGET.tar.gz` with LICENSE/NOTICE/README, Syft SPDX SBOM, cosign bundle, `actions/attest` provenance + SBOM) → publish (`SHA256SUMS`, `gh release create --generate-notes`).
  - Inputs: `binaries`, `targets`, `recipe` (`musl`), `out-dir` (`target/musl/{target}`), `working-directory`, `submodules`, `publish` (`false` on PRs: build and pack only), `allowed-endpoints`.
  - Permissions: `contents: write`, `attestations: write`, `id-token: write`. Harden-runner: for the build (caller's recipe; not on macOS), `audit`, or `block` if the caller passes `allowed-endpoints`; `block` for the others.
- [x] `rust-ci.yml`
  - Jobs: check (`just check`), coverage (`just cov --cobertura --output-path FILE` on the PR head, separate upload job with `actions/upload-code-coverage`), msrv (`just msrv`), musl matrix (`just musl TARGET`, native runner per architecture), `required` (every job succeeded or was skipped). An empty recipe input skips its job.
  - Inputs: `check-recipe`, `tools`, `check-artifact-path`, `check-artifact-name` (`check-report`), `cache-workspaces`, `coverage-recipe`, `coverage-tools`, `upload-coverage`, `msrv-recipe`, `musl-recipe`, `musl-targets`, `working-directory`, `submodules`, `toolchain-recipe` (instead of `rustup toolchain install`), `go-version-file` (actions/setup-go in check and coverage, allows Go's endpoints), `allowed-endpoints`.
  - Permissions: `contents: read`, `code-quality: write` (the upload job only). Harden-runner: for the jobs running the caller's recipes, `audit`, or `block` if the caller passes `allowed-endpoints`; `block` for the others.
  - Later, scheduled rather than in the required check (a new finding must not fail an unrelated pull request): fuzzing, mutation testing (cargo-mutants), Kani proofs, `cargo deny check advisories`.
- [x] `renovate-config.yml`
  - `renovate-config-validator --strict` in the pinned renovate container (by digest).
  - Input: `config-files` (empty = auto-discover).
  - Permissions: `contents: read`. Harden-runner: not applicable inside container jobs — document this limitation instead.
- [x] `security-insights.yml`
  - `cue vet` of the caller's [OpenSSF Security Insights](https://github.com/ossf/security-insights) file against the v2.2.0 CUE schema (SHA-256-checked); CUE binary pinned, digest-checked. This repo's own `security-insights.yml` dogfoods it.
  - Input: `file` (default `security-insights.yml`).
  - Permissions: `contents: read`. Harden-runner: `block`.
- [x] `alert.yml`
  - Called on `workflow_run`: one issue per workflow that fails on its schedule, or on a push to the default branch for those the caller lists; a comment on the next failure, closed by the next passing run. Reads the run's metadata only. Replaces the `alert.yml` copies of foulwaf and speculaire.
  - Input: `push` (JSON list of workflow names, default `[]`).
  - Permissions: `issues: write`. Harden-runner: `block`.

## Phase 3 — Composite actions (`.github/actions/`)

Only if a step sequence is reused by several workflows; otherwise skip (less
code > more code):

- [x] `setup-betterleaks/` — install pinned, checksum-verified betterleaks binary.
- [x] `betterleaks-sarif/` — betterleaks 2 JSON report → SARIF 2.1.0 (jq): betterleaks 2 dropped its SARIF reporter. Chosen over `dortort/betterleaks-action` (SARIF converter built in): that action downloads betterleaks without checksum verification, adds a third-party Node action, and has no `github` scan mode.
- [x] `setup-syft/`, `setup-cosign/` — install pinned, checksum-verified Syft and cosign binaries (`build-image.yml`). Rather than `anchore/sbom-action` (downloads Syft unverified) and `sigstore/cosign-installer`: same pattern as the other setup actions.
- [x] `scan-image/` — trivy single-image scan with SARIF output, ignore file `.trivyignore.yaml`, optional `fail:` input and `baseline:` image for PR comparison.

Note: actions referenced by the reusable workflows at `@main` only take
effect once merged — the reusable workflows CI runs use the `main` version;
ci.yml's `actions` job runs the PR's version (local path).

## Phase 4 — Renovate preset

- [x] `renovate.default.json5` (not `default.json`, so callers must name it explicitly — avoids accidental bare `github>foulsystem/.github` pickup):
  - `config:best-practices`, semantic commits, `dependencies` label.
  - Automerge: non-major updates under `.github/` (Actions, images, tool versions); patch, digest and pin updates of any dependency from 1.0.0 on.
  - Regex managers for `# renovate: datasource=... depName=...` version comments in workflows/actions.
  - **Exclusion rule so `foulsystem/.github/...@main` refs are never pinned.**
- [x] Caller snippet in README:
  ```json5
  { extends: ["github>foulsystem/.github:renovate.default.json5"] }
  ```

## Phase 5 — Dogfooding CI for this repo

- [x] `ci.yml` (`pull_request` → main): calls the reusable workflows via **local paths** (`uses: ./.github/workflows/lint-workflows.yml`) so a PR tests its own version; `concurrency` cancel-in-progress; `permissions: {}` top-level.
- [x] `scheduled.yml`: daily cron → betterleaks-github, lint-workflows, scorecard (and image scan if this repo ever publishes images).
- [x] `alert-self.yml`: calls `alert.yml` for CI on `main` and for the scheduled workflows. A `workflow_run` workflow runs from `main` only: this is the only run of `alert.yml` before its callers'.
- [x] `scorecard-publish.yml`: this repository's Scorecard, published for the README badge. Standalone, as foulwaf's, not a caller of `scorecard.yml`: the Scorecard API verifies the calling workflow.
- [x] Ruleset on `main` (trust-root hardening, in foulsystem/meta `rulesets.tf`): PRs only (no direct pushes), required check = `Required` (not strict), ci.yml's job that needs every other one; no force-push, no bypass. Caveat: with a single org owner, ≥1 required review would block every merge (one can't approve one's own PR) — `allstar/branch_protection.yaml` sets `requireApproval: false` for the same reason; require reviews once a second member joins.

## Phase 6 — Rollout to other repos

- [x] Caller templates in README (copy-paste blocks per workflow, with the permissions each job must grant — a called workflow gets at most the caller job's permissions).
- [x] Documented caller `zizmor.yml` exception for the deliberately unpinned `foulsystem/.github/...@main` refs — without it every adopting repo fails its own `lint-workflows` run (`unpinned-uses` finding).
- [ ] Optionally `workflow-templates/` (org workflow templates with `*.properties.json`) so new repos get a pre-filled "Security"/"CI" starter from the Actions tab.
- [ ] Enable the hosted Renovate GitHub App on the org, repos extend the shared preset.

## Phase 7 — Org security posture (Allstar)

[ossf/allstar](https://github.com/ossf/allstar) as a GitHub Action (the hosted
app is retired): continuous org-wide policy checks — branch protection, binary
artifacts, dangerous workflows, outside collaborators, SECURITY.md presence.
Complements the per-PR workflows above.

No extra control repo: when no `.allstar` repo exists, Allstar falls back to
the org's `.github` repo, directory `allstar/` (verified in source:
`pkg/config/location.go:82-117`, `pkg/config/operator/operator.go:55-60`).

- [x] Create our own GitHub App for Allstar (App ID + private key).
- [x] `allstar/allstar.yaml` (org config) + per-policy configs in `allstar/` of this repo.
- [x] Scheduled workflow in this repo from [allstar.yml](https://github.com/ossf/allstar/blob/main/.github/workflows/allstar.yml), container image digest-pinned.
- [x] `prod` deployment environment on this repo: `APP_ID` variable, `PRIVATE_KEY` secret, restricted to `main`. Admin bypass kept on purpose. (Environment protection rules need a public repo or a paid plan — public, see above.)
- [x] Start in issue-only mode; enable auto-fix per policy once trusted.

## Evaluated, not adopted

- **[mindersec/minder](https://github.com/mindersec/minder)** — policy platform (self-hosted Helm deployment or Custcodian hosted instance) with auto-remediation, OSV dependency policy, sigstore attestation. Heavily overlaps Allstar (repo posture), Renovate (deps) and betterleaks (secrets). Allstar-as-action covers the need with no infrastructure; revisit only if auto-remediation at scale becomes necessary.
- **[ossf/oss-crs](https://github.com/ossf/oss-crs)** — orchestration framework for LLM-based autonomous bug-finding/fixing (Cyber Reasoning Systems) against OSS-Fuzz-format projects. Not a CI/policy tool; out of scope. If continuous fuzzing is wanted later, ClusterFuzzLite is the CI-native path.

## Settled questions

1. Commit checks: check-only, every commit of PRs. No release workflow.
2. trivy: both the scheduled image scan and `trivy fs`/`trivy config` on PRs.
3. betterleaks: both workflows — git history (PRs) and GitHub metadata (scheduled).
4. Renovate: hosted GitHub App.
5. Runners: GitHub-hosted only, `ubuntu-26.04` (`ubuntu-26.04-arm` for aarch64; macOS for Apple targets) rather than `ubuntu-latest`, which still points to 24.04 — harden-runner applies everywhere (except `container:` jobs).
6. Health files: `SECURITY.md` only, to start.
7. Conventional commits: **commit-check-action** (cocogitto dropped — release tooling unused).
8. Allstar: adopted, hosted in this repo (`allstar/` config dir + scheduled workflow), no `.allstar` repo.
9. Added after review: `dependency-review.yml` and `scorecard.yml` reusable workflows; trivy-fs gate policy (fail on fixable Critical/High, `fail` input); trust-root ruleset + CODEOWNERS (since removed, see Phase 1); caller zizmor exception for `@main` refs.
