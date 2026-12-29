# foulsystem/.github

[![CI](https://github.com/foulsystem/.github/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/foulsystem/.github/actions/workflows/ci.yml?query=branch%3Amain)
[![Scheduled](https://github.com/foulsystem/.github/actions/workflows/scheduled.yml/badge.svg)](https://github.com/foulsystem/.github/actions/workflows/scheduled.yml)
[![License](https://img.shields.io/github/license/foulsystem/.github)](LICENSE)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/foulsystem/.github/badge)](https://scorecard.dev/viewer/?uri=github.com/foulsystem/.github)
[![OpenSSF Best Practices](https://www.bestpractices.dev/projects/18381/badge)](https://www.bestpractices.dev/projects/18381)

The organization's special `.github` repository:

- `profile/README.md`: the [organization profile](https://github.com/foulsystem).
- `SECURITY.md`: the security policy of every repository without its own.
- `security-insights.yml`: this repository's
  [OpenSSF Security Insights](https://github.com/ossf/security-insights).
- Reusable workflows, composite actions and a Renovate preset, shared by the
  `foulsystem` repositories.
- `allstar/` and `.github/workflows/allstar.yml`: the organization's
  [Allstar](https://github.com/ossf/allstar) policies, in issue-only mode.

Callers use `@main` on purpose: a change here applies everywhere at once, so
every change to `main` goes through a pull request whose `Required` check
(`ci.yml`) passes. No approval is required: the organization has a single
member, who can't approve their own pull requests.
The shared Renovate preset keeps Renovate from pinning these references.

## Reusable workflows

| Workflow | Trigger it from | Job permissions | Inputs |
|----------|-----------------|-----------------|--------|
| [`commit-check.yml`](.github/workflows/commit-check.yml): Conventional Commits for every commit, branch name and pull request title | `pull_request` (types `opened`, `synchronize`, `reopened`, `edited`) | `contents: read`, `pull-requests: read` | `message`, `branch`, `pr-title` (booleans, default `true`) |
| [`lint-workflows.yml`](.github/workflows/lint-workflows.yml): actionlint, zizmor and poutine, configured by the caller's `.github/actionlint.yaml`, `.github/zizmor.yml` and `.poutine.yml`; poutine's findings also go to code scanning | `pull_request`, `push` to the default branch, weekly `schedule` | `contents: read`, `security-events: write` | none |
| [`betterleaks.yml`](.github/workflows/betterleaks.yml): secrets in the git history | `pull_request`, `push` to the default branch | `contents: read`, `security-events: write` | `confidence` |
| [`betterleaks-github.yml`](.github/workflows/betterleaks-github.yml): secrets in PRs, issues, comments | `schedule` | `contents: read`, `issues: read`, `pull-requests: read`, `security-events: write` | `confidence` |
| [`trivy-fs.yml`](.github/workflows/trivy-fs.yml): vulnerable dependencies and misconfigurations in the checkout | `pull_request`, `push` to the default branch | `contents: read`, `security-events: write` | `fail` (default `true`) |
| [`trivy-image-scan.yml`](.github/workflows/trivy-image-scan.yml): vulnerabilities in the repository's ghcr.io images | `schedule` | `contents: read`, `packages: read`, `security-events: write` | `packages`, `max-age-days` |
| [`dependency-review.yml`](.github/workflows/dependency-review.yml): vulnerable dependencies a pull request introduces | `pull_request` | `contents: read` | none |
| [`scorecard.yml`](.github/workflows/scorecard.yml): OpenSSF Scorecard, skipped off the default branch | `schedule`, `push` to the default branch | `contents: read`, `security-events: write`, `id-token: write` | `publish-results` (default `true`) |
| [`build-image.yml`](.github/workflows/build-image.yml): builds and pushes a ghcr.io image with SLSA provenance, Syft SBOMs and a cosign signature, tagged once scan-image passes | `push` of a tag or to the default branch; `pull_request` with `push: false` | `contents: read`, `packages: write`, `attestations: write`, `id-token: write` | `image`, `tags`, `context`, `file`, `artifacts`, `platforms`, `push`, `baseline`, `allowed-endpoints` |
| [`release-rust.yml`](.github/workflows/release-rust.yml): releases Rust binaries the caller's `just` recipe builds: archives, SBOMs, cosign signatures, SLSA provenance, optionally their debug info, files the build makes and files of the repository | `push` of a `v*` tag; `pull_request` with `publish: false` | `contents: write`, `attestations: write`, `id-token: write` | `binaries`, `targets`, `recipe`, `out-dir`, `working-directory`, `submodules`, `publish`, `debug-info`, `extra-files`, `repository-files`, `allowed-endpoints` |
| [`rust-ci.yml`](.github/workflows/rust-ci.yml): the caller's `just` recipes: check, line coverage (uploaded to code coverage), MSRV, musl builds; one `Required` status | `pull_request`, `push` to the default branch | `contents: read`, `code-quality: write` | `check-recipe`, `tools`, `check-artifact-path`, `check-artifact-name`, `cache-workspaces`, `coverage-recipe`, `coverage-tools`, `upload-coverage`, `msrv-recipe`, `musl-recipe`, `musl-targets`, `musl-tools`, `musl-requirements`, `musl-sccache`, `working-directory`, `submodules`, `toolchain-recipe`, `go-version-file`, `allowed-endpoints` |
| [`renovate-config.yml`](.github/workflows/renovate-config.yml): `renovate-config-validator --strict` | `pull_request` | `contents: read` | `config-files` |
| [`security-insights.yml`](.github/workflows/security-insights.yml): the Security Insights file against the v2.2.0 schema (`cue vet`) | `pull_request` | `contents: read` | `file` (default `security-insights.yml`) |
| [`alert.yml`](.github/workflows/alert.yml): one issue per workflow that fails on its schedule or on a push to the default branch, closed when it passes again | `workflow_run` (type `completed`) of the workflows to watch | `issues: write` | `push` (JSON list of workflow names, default `[]`) |

A called workflow gets at most the permissions of the calling job, so grant
them there. Every job hardens its runner with `step-security/harden-runner`,
except `renovate-config.yml`'s, which runs in a `container:` where the agent
can't instrument steps, and `release-rust.yml`'s macOS builds, where it
doesn't run. Each hardened job blocks egress to all but the endpoints it
lists, except those running the caller's code (`build-image.yml`'s build,
`release-rust.yml`'s Linux builds, `rust-ci.yml`'s check, coverage, MSRV and
musl jobs): they audit it, unless the caller lists that code's endpoints in
`allowed-endpoints`, which blocks it to them. Trivy's version check and
telemetry are off (setup-trivy), so its list holds the registries only.

Docker Hub's pull limits: the jobs that run Docker (`build-image.yml`'s build,
`release-rust.yml`'s Linux builds, `rust-ci.yml`'s musl builds) pull docker.io
images from `mirror.gcr.io`, then `public.ecr.aws/docker` (official images
only), then Docker Hub, and allow the mirrors' endpoints. `build-image.yml`
allows Docker Hub's too; for the others, list them (`auth.docker.io:443
production.cloudfront.docker.com:443 registry-1.docker.io:443`) in
`allowed-endpoints` to keep its fallback. `lint-workflows.yml` pulls actionlint
from `mirror.gcr.io`, poutine from `ghcr.io`.

Repository-specific settings stay in the calling repository: `cchk.toml`,
`.betterleaks.toml`, `.betterleaksignore`, `.trivyignore.yaml`, `.poutine.yml`,
triggers and `paths` filters. On a pull request, the scans read
`.betterleaks.toml`, `.poutine.yml` and the ignore files from the base branch:
a pull request can't silence its own findings.

Pull requests from forks get a read-only token: `betterleaks.yml`,
`trivy-fs.yml` and `lint-workflows.yml` scan them without uploading the
findings to code scanning, and still fail on a finding.

### Caller snippets

Complete caller, the one the snippets below extend:

```yaml
name: Secret Scanning

# `push` to `main`: code scanning diffs a pull request's alerts against the
# default branch's analysis, which only these runs upload.
on:
  push:
    branches:
      - main
  pull_request:
    branches:
      - main

permissions: {}

# Cancels the run of an outdated pull request commit, never a `main` one.
concurrency:
  group: ${{ github.workflow }}-${{ github.event.pull_request.number || github.sha }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}

jobs:
  betterleaks:
    permissions:
      contents: read
      security-events: write
    uses: foulsystem/.github/.github/workflows/betterleaks.yml@main
```

Each snippet below is the trigger and jobs of one workflow; keep
`permissions: {}` and `concurrency` as above.

`commit-check.yml`:

```yaml
on:
  pull_request:
    branches:
      - main
    types: [opened, synchronize, reopened, edited]

jobs:
  commit-check:
    permissions:
      contents: read
      pull-requests: read
    uses: foulsystem/.github/.github/workflows/commit-check.yml@main
    # with:
    #   message: true
    #   branch: true
    #   pr-title: true
```

`lint-workflows.yml` (`push`: poutine's code scanning baseline; `schedule`:
an advisory published for an Action already in use fails a run without a
workflow edit; zizmor looks the Actions up in GitHub's advisories, poutine in
the data of its pinned release):

```yaml
on:
  push:
    branches:
      - main
  pull_request:
    branches:
      - main
  schedule:
    - cron: "47 6 * * 1"

jobs:
  lint:
    permissions:
      contents: read
      security-events: write
    uses: foulsystem/.github/.github/workflows/lint-workflows.yml@main
```

`betterleaks.yml`: see the complete caller above. Optional
`with: { confidence: high }`.

`betterleaks-github.yml`:

```yaml
on:
  schedule:
    - cron: "17 3 * * *"
  workflow_dispatch:

jobs:
  betterleaks-github:
    permissions:
      contents: read
      issues: read
      pull-requests: read
      security-events: write
    uses: foulsystem/.github/.github/workflows/betterleaks-github.yml@main
```

`trivy-fs.yml` (`push` to `main` for the same reason as `betterleaks.yml`):

```yaml
on:
  push:
    branches:
      - main
  pull_request:
    branches:
      - main

jobs:
  trivy-fs:
    permissions:
      contents: read
      security-events: write
    uses: foulsystem/.github/.github/workflows/trivy-fs.yml@main
    # with:
    #   fail: false
```

It fails on a High or Critical finding with a fix available, on purpose: the
fix exists, so the pull request that brings the finding, or the Renovate
update that follows, takes it. `fail: false` only reports.

`trivy-image-scan.yml`:

```yaml
on:
  schedule:
    - cron: "42 5 * * *"
  workflow_dispatch:

jobs:
  trivy-image-scan:
    permissions:
      contents: read
      packages: read
      security-events: write
    uses: foulsystem/.github/.github/workflows/trivy-image-scan.yml@main
    with:
      packages: images/fedora images/ubuntu
```

`dependency-review.yml`:

```yaml
on:
  pull_request:
    branches:
      - main

jobs:
  dependency-review:
    permissions:
      contents: read
    uses: foulsystem/.github/.github/workflows/dependency-review.yml@main
```

`scorecard.yml`:

```yaml
on:
  schedule:
    - cron: "29 6 * * 1"
  push:
    branches:
      - main

jobs:
  scorecard:
    permissions:
      contents: read
      security-events: write
      id-token: write
    uses: foulsystem/.github/.github/workflows/scorecard.yml@main
```

`build-image.yml` (verification commands in the workflow's header), with its
own `concurrency`:

```yaml
on:
  push:
    branches:
      - main
    tags:
      - "v*"
  pull_request:
    branches:
      - main

# `main` pushes, which tag `latest`, run one at a time: a newer one cancels a
# waiting one, never a running one, so `latest` can't move back. Each version
# tag runs on its own, never cancelled.
concurrency:
  group: ${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}

jobs:
  build-image:
    permissions:
      attestations: write
      contents: read
      id-token: write
      packages: write
    uses: foulsystem/.github/.github/workflows/build-image.yml@main
    with:
      image: foulwaf
      tags: ${{ github.ref_type == 'tag' && github.ref_name || 'latest' }}
      baseline: latest
      push: ${{ github.event_name == 'push' }}
      # platforms: linux/amd64,linux/arm64
```

`release-rust.yml` (the recipe contract and verification commands in the
workflow's header):

```yaml
on:
  push:
    tags:
      - "v*"

jobs:
  release:
    permissions:
      attestations: write
      contents: write
      id-token: write
    uses: foulsystem/.github/.github/workflows/release-rust.yml@main
    with:
      binaries: foulwaf-spoa
      submodules: true
      # targets: x86_64-unknown-linux-musl aarch64-unknown-linux-musl aarch64-apple-darwin
```

An image of the released binaries, in the same run: `build-image.yml` gets
`release-rust.yml`'s `bin-TARGET` artifacts into its context (see
`.github/testdata/build-image-artifacts/Dockerfile`):

```yaml
  image:
    needs: release
    permissions:
      attestations: write
      contents: read
      id-token: write
      packages: write
    uses: foulsystem/.github/.github/workflows/build-image.yml@main
    with:
      image: foulwaf
      tags: ${{ github.ref_name }}
      artifacts: bin-*
      platforms: linux/amd64,linux/arm64
```

`rust-ci.yml` (the recipe contract in the workflow's header; `push` to `main`
uploads the coverage pull requests are compared with). The ruleset requires
`rust-ci / Required`:

```yaml
on:
  push:
    branches:
      - main
  pull_request:
    branches:
      - main

jobs:
  rust-ci:
    permissions:
      code-quality: write
      contents: read
    uses: foulsystem/.github/.github/workflows/rust-ci.yml@main
    with:
      # One line, `tool@version`: the shared Renovate preset updates the
      # `cargo-*` ones, `just` and `wasm-pack`.
      tools: cargo-nextest@0.9.154,cargo-deny@0.22.3
      coverage-tools: cargo-llvm-cov@0.9.4,cargo-nextest@0.9.154
      submodules: true
      # msrv-recipe: ""
      # musl-targets: x86_64-unknown-linux-musl
      # musl-tools: cargo-zigbuild@0.25.1,sccache@0.23.0
      # musl-requirements: .github/requirements.txt
      # musl-sccache: true
      # toolchain-recipe: toolchain
      # cache-workspaces: fuzz
      # check-artifact-path: target/conformance-report.json
      # Go for the recipes; allows Go's endpoints.
      # go-version-file: oracle/go.mod
```

`renovate-config.yml`:

```yaml
on:
  pull_request:
    paths:
      - renovate.json5

jobs:
  renovate-config:
    permissions:
      contents: read
    uses: foulsystem/.github/.github/workflows/renovate-config.yml@main
    # with:
    #   config-files: renovate.json5
```

`security-insights.yml`:

```yaml
on:
  pull_request:
    branches:
      - main

jobs:
  security-insights:
    permissions:
      contents: read
    uses: foulsystem/.github/.github/workflows/security-insights.yml@main
    # with:
    #   file: .github/security-insights.yml
```

`alert.yml` (no `concurrency` in the caller: the called job has its own; the
`zizmor` comment accepts the trigger, which runs no code of the run it
follows; `branches` spares a skipped run per pull request):

```yaml
on:
  workflow_run: # zizmor: ignore[dangerous-triggers] runs no code and reads no artifact of the run it follows
    # Workflow names. Every scheduled workflow, and those of `push` below.
    workflows: [ci, lint-workflows, scorecard]
    types: [completed]
    branches: [main]

jobs:
  alert:
    permissions:
      issues: write
    uses: foulsystem/.github/.github/workflows/alert.yml@main
    with:
      # Also watched on their pushes to the default branch: what no pull
      # request runs.
      push: '["ci"]'
```

### Security Insights

The spec looks for `security-insights.yml` at the repository root or in
`.github/`. A minimal file, placeholders in `<>`; every field is in the
[schema](https://github.com/ossf/security-insights/blob/v2.2.0/spec/schema.cue),
and [this repository's](security-insights.yml) also lists its tools:

```yaml
header:
  schema-version: 2.2.0
  last-updated: "<YYYY-MM-DD>"
  last-reviewed: "<YYYY-MM-DD>"
  url: https://raw.githubusercontent.com/foulsystem/<repo>/main/security-insights.yml

project:
  name: <project>
  administrators:
    - name: <name>
      social: https://github.com/<login>
      primary: true
  repositories:
    - name: <repo>
      url: https://github.com/foulsystem/<repo>
      comment: <what the repository holds>
  vulnerability-reporting:
    reports-accepted: true
    bug-bounty-available: false
    policy: https://github.com/foulsystem/.github/blob/main/SECURITY.md

repository:
  status: active
  url: https://github.com/foulsystem/<repo>
  accepts-change-request: true
  accepts-automated-change-request: true
  core-team:
    - name: <name>
      social: https://github.com/<login>
      primary: true
  license:
    url: https://github.com/foulsystem/<repo>/blob/main/LICENSE
    expression: <SPDX expression>
  security:
    assessments:
      self:
        comment: No self-assessment yet.
```

### Linting callers

The callers' references to this repository are unpinned on purpose, and
zizmor's `unpinned-uses` flags them: without an exception, every adopting
repository fails its own `lint-workflows` run. Add to the caller's
`.github/zizmor.yml`:

```yaml
rules:
  unpinned-uses:
    config:
      policies:
        "foulsystem/*": ref-pin
```

`ref-pin` accepts any ref, including `@main`, for `foulsystem/*` only.

actionlint doesn't know the `code-quality` permission yet. A `rust-ci.yml`
caller adds to its `.github/actionlint.yaml`:

```yaml
paths:
  .github/workflows/ci.yml:
    ignore:
      - 'unknown permission scope "code-quality"'
```

poutine fails the job on any finding, notes included. A finding accepted, with
why, goes in the caller's `.poutine.yml`, by rule and `path`, `job`, `purl` or
`osv_id` ([poutine's documentation](https://github.com/boostsecurityio/poutine#acknowledging-findings));
this repository's own is an example. On a pull request, the base branch's
`.poutine.yml` applies: an entry takes effect once merged. The workflow skips
`github_action_from_unverified_creator_used`: every Action is pinned by full
commit SHA, which makes it immutable, whoever its creator.

## Actions

The workflows call the actions at `@main`, so a pull request changing an
action only takes effect once merged: the workflows CI runs here use the
actions of `main`, while its `actions` job runs the pull request's version of
each action. Merge a new action in its own pull request before the workflow
that uses it.

The setup actions check each download against the SHA-256 digest GitHub
computed for its asset, read from the API, and require an immutable release.
Except setup-trivy, which pins the hashes (aquasecurity's IP allow list
rejects the job token): a Trivy update fails CI until they're updated by hand,
see the action. A job using them with blocked egress allows `api.github.com`,
`github.com` and `release-assets.githubusercontent.com`.

[`setup-betterleaks`](.github/actions/setup-betterleaks/action.yml): installs
the pinned betterleaks release, digest-verified. Both betterleaks workflows
use it.

```yaml
- uses: foulsystem/.github/.github/actions/setup-betterleaks@main
```

[`betterleaks-sarif`](.github/actions/betterleaks-sarif/action.yml): converts
a betterleaks JSON report (`--output`) to SARIF for code scanning, which
betterleaks 2 no longer writes. Each alert gives the line to add to
`.betterleaksignore`. `testdata/` holds a report and the SARIF expected from it.
Optional `tool`, the SARIF tool name (default `betterleaks`): `betterleaks-github.yml`
uses `betterleaks-github`, so the pull request check of `betterleaks.yml` has the
same configurations as the default branch and a ruleset can require it.

```yaml
- uses: foulsystem/.github/.github/actions/betterleaks-sarif@main
  with:
    report: betterleaks.json
    sarif: betterleaks.sarif
```

[`setup-trivy`](.github/actions/setup-trivy/action.yml): installs the pinned
Trivy release, hash-verified. `trivy-fs.yml` and `scan-image` use it.

```yaml
- uses: foulsystem/.github/.github/actions/setup-trivy@main
```

[`setup-syft`](.github/actions/setup-syft/action.yml) and
[`setup-cosign`](.github/actions/setup-cosign/action.yml): install the pinned
Syft (SBOMs, update check off) and cosign (signatures) releases,
digest-verified.

```yaml
- uses: foulsystem/.github/.github/actions/setup-syft@main
- uses: foulsystem/.github/.github/actions/setup-cosign@main
```

[`scan-image`](.github/actions/scan-image/action.yml): scans one image with
Trivy. Logs every finding, sums them up in the job summary, and with
`fail: true` fails on a Critical vulnerability with a fix. Its `sarif` output
keeps the High and Critical findings. The ignore file is `.trivyignore.yaml`
at the repository root; in a pull request, check out the base branch's.
`trivy-image-scan.yml` uses it on the pushed images; to
scan an image that is built but not pushed, in the build job, give its OCI
layout. In a pull request, give the pushed image it replaces as `baseline`:
only the findings it doesn't have fail (not those of upstream's binaries, nor
a vulnerability published since), and nothing fails when it can't be scanned
(not pushed yet):

```yaml
- run: podman save --format oci-dir -o "$RUNNER_TEMP/oci" "$TAG"
- uses: foulsystem/.github/.github/actions/scan-image@main
  with:
    oci-layout: ${{ runner.temp }}/oci
    baseline: ${{ env.TAG }}
    platform: linux/${{ env.ARCH }}
    fail: true
```

A registry image instead: `image: ghcr.io/<owner>/<name>:<tag>` and
`platform: linux/<arch>`.

## Renovate preset

[`renovate.default.json5`](renovate.default.json5): `config:best-practices`,
semantic commits, `dependencies` label, automerge of non-major updates under
`.github/` and of patch, digest and pin updates from 1.0.0 on, once CI passes,
Actions, tools, crates and Docker Hub images proposed once 3 days old, no
pinning of the `foulsystem/.github` references, and versions
annotated with a `# renovate:` comment in workflows and actions:

```yaml
env:
  # renovate: datasource=github-releases depName=aquasecurity/trivy
  TRIVY_VERSION: "0.77.0"
  # renovate: datasource=docker depName=ghcr.io/spnngl/images/valgrind
  VALGRIND_VERSION: "3.28.1@sha256:d358fd2d6871f9f22966e5bece1fc55bcc775dd94b971cb276c1481bd5146a45"
```

A digest after the version is updated with it.

Not named `default.json`, so callers give the file name (Renovate only
looks up `default.json` for a bare `github>foulsystem/.github`):

```json5
{
  $schema: "https://docs.renovatebot.com/renovate-schema.json",
  extends: ["github>foulsystem/.github:renovate.default.json5"],
}
```

## Allstar

[`.github/workflows/allstar.yml`](.github/workflows/allstar.yml) runs Allstar
daily against every repository of the organization. With no `.allstar`
repository, Allstar reads its configuration from [`allstar/`](allstar) here.
Every policy runs in issue mode. The workflow needs the `prod` environment of
this repository, with the `APP_ID` variable and `PRIVATE_KEY` secret of the
organization's Allstar GitHub App.

## Verifying a change

```sh
actionlint
zizmor .
poutine analyze_local --scm github .
renovate-config-validator --strict --no-global renovate.json5 renovate.default.json5
```
