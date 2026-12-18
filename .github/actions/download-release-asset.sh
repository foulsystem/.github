#!/usr/bin/env bash
# Usage: download-release-asset.sh OWNER/REPO TAG ASSET
#
# Downloads one asset of a GitHub release to the current directory, checked
# against the SHA-256 digest GitHub computed at upload, read from the API. The
# release must be immutable: its assets can't be replaced once published, so
# the pinned version is the file upstream released. A checksums file from the
# same release only catches a corrupted download: whoever replaces the asset
# replaces the checksums too.
#
# Not upstream's cosign signatures: setup-cosign can't use cosign before
# installing it, and every caller would have to allow Sigstore's endpoints.
#
# Needs GH_TOKEN (any token: the releases are public, the token only lifts the
# API rate limit), gh, jq and sha256sum. Egress: api.github.com, github.com,
# release-assets.githubusercontent.com.

set -euo pipefail
repo="$1" tag="$2" asset="$3"
api="repos/${repo}/releases/tags/${tag}"
# Anonymously if the owner's IP allow list rejects the caller's token
# (aquasecurity's does): 60 requests an hour per IP address.
release="$(gh api "$api" 2>/dev/null)" ||
  release="$(curl -sSf --proto '=https' "https://api.github.com/${api}")"
if ! jq -e .immutable <<<"$release" >/dev/null; then
  echo "::error::${repo} ${tag}: not an immutable release"
  exit 1
fi
digest="$(jq -r --arg name "$asset" '.assets[] | select(.name == $name) | .digest' <<<"$release")"
curl -sSfL --proto '=https' --proto-redir '=https' -O "https://github.com/${repo}/releases/download/${tag}/${asset}"
echo "${digest#sha256:}  ${asset}" | sha256sum -c
