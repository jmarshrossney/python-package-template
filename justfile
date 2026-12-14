# This is the *template repository's* justfile, for maintaining the template.

_default:
    @just --list

# Render the template and run the generated project's suite. variant: full|github|minimal|research
[group('check')]
template-check variant="full":
    @scripts/template-check.sh {{ variant }}

# Run template-check for every variant.
[group('check')]
template-check-all: (template-check "full") (template-check "github") (template-check "minimal") (template-check "research")

# Render the latest tag and `copier update` it to the working tree. args: extra copier args for the old render
[group('check')]
[positional-arguments]
template-update-check *args:
    @scripts/template-update-check.sh "$@"

# Assert the uv_build range is the whole minor of the uv-pre-commit rev.
[group('check')]
check-uv-pins:
    @uv run --quiet scripts/uv_pins.py check

# Bump dependency versions.
[group('release')]
bump:
    @scripts/bump.sh

# Print the latest release tag, which Copier serves, and how far HEAD is past it.
[group('release')]
version:
    #!/usr/bin/env bash
    set -euo pipefail
    tag=$(git tag --list 'v*' --sort=-v:refname | head -n1)
    n=$(git rev-list --count "$tag"..HEAD)
    echo "$tag"
    [ "$n" -eq 0 ] || echo "HEAD is $n commit(s) past $tag, unreleased"

# Add merged PRs' changelog lines to CHANGELOG.md, under the version. Run on main, then commit.
[group('release')]
changelog version:
    @uv run --quiet --script template/dev/changelog.py add --version {{ version }}

# Tag a release, push it, and create its GitHub release from its CHANGELOG.md section.
[group('release')]
release version:
    @scripts/release.sh {{ version }}
