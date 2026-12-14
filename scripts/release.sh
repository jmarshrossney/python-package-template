#!/usr/bin/env bash
# Tag a release, push it, and create its GitHub release.
#
# Usage: scripts/release.sh X.Y.Z
#   Tags vX.Y.Z; a leading v is accepted. The release notes are the X.Y.Z
#   section of CHANGELOG.md, which `just changelog X.Y.Z` writes from the
#   merged PRs; each line links its PR, which holds any upgrade steps.
#
# Copier resolves `gh:` shorthand to the latest PEP 440 tag, so template
# changes reach nobody until this runs; the GitHub release is for people.
set -euo pipefail

version="${1:-}"
version="v${version#v}"
if [[ ! "$version" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "version must look like 1.2.3, got '${1:-}'" >&2
    exit 2
fi

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

if ! git diff --quiet || ! git diff --cached --quiet; then
    echo "working tree is dirty; commit first" >&2
    exit 1
fi

branch="$(git rev-parse --abbrev-ref HEAD)"
if [ "$branch" != "main" ]; then
    echo "on '$branch', not main: Copier resolves gh: shorthand to the latest" >&2
    echo "tag, so a tag off main would ship that branch to users." >&2
    exit 1
fi

# A stale local main would tag a commit without the latest merges.
git fetch --quiet origin main
if [ "$(git rev-parse HEAD)" != "$(git rev-parse origin/main)" ]; then
    echo "main differs from origin/main; pull or push first" >&2
    exit 1
fi

if git rev-parse -q --verify "refs/tags/$version" >/dev/null; then
    echo "tag $version already exists" >&2
    exit 1
fi

# Before tagging, so a pushed tag is never left without its release.
gh auth status >/dev/null || { echo "gh is not logged in" >&2; exit 1; }

uv run --quiet "$root/scripts/uv_pins.py" check

# Before tagging, so a version without its section is never tagged.
git ls-files --error-unmatch CHANGELOG.md >/dev/null 2>&1 \
    || { echo "CHANGELOG.md is not committed: run \`just changelog ${version#v}\` and commit it" >&2; exit 1; }
notes="$(mktemp)"
trap 'rm -f "$notes"' EXIT
uv run --quiet --script "$root/template/dev/changelog.py" notes "$version" > "$notes"

git tag -a "$version" -m "$version"
git push origin "$version"
echo "pushed $version"

gh release create "$version" --verify-tag --title "$version" --notes-file "$notes"
