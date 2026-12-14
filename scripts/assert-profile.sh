#!/usr/bin/env bash
# Assert that a rendered project contains what its profile's answers ask for.
#
# Usage: assert-profile.sh full|github|minimal|research
#   Run from inside the rendered project (project_name demo-pkg; for github,
#   package_name demo_mod and repo_name demo-repo).
#
# Shared by scripts/template-check.sh and .github/workflows/test-template.yml,
# so the local check and CI cannot drift apart.
set -euo pipefail

profile="$1"

# `has` and `lacks` rather than `test`/`! grep`: a negated command never trips
# `set -e`, and a failure should say which assertion it was.
has() { test -e "$1" || { echo "error: $profile: expected $1" >&2; exit 1; }; }
lacks() { test ! -e "$1" || { echo "error: $profile: unexpected $1" >&2; exit 1; }; }
contains() { grep -qE -- "$2" "$1" || { echo "error: $profile: $1 lacks /$2/" >&2; exit 1; }; }
omits() {
    if grep -nE -- "$2" "$1"; then
        echo "error: $profile: $1 has /$2/" >&2
        exit 1
    fi
}

nb=notebooks/example.py

# Every kind keeps a changelog, written from the pull requests' descriptions.
has CHANGELOG.md
has .github/pull_request_template.md
contains .github/pull_request_template.md '^## Changelog$'
contains .github/pull_request_template.md '^## AI use$'
contains .github/workflows/changelog.yml 'uv run --quiet --script dev/changelog.py check'
contains .github/workflows/changelog.yml 'PR_BODY: \$\{\{ github\.event\.pull_request\.body \}\}'
has dev/changelog.py
contains pyproject.toml '"dev/"\]$'
contains template.just '^changelog( |:)'

# The justfile is a starter that imports the recipes the template maintains,
# which keep the default.
contains justfile "^import 'template\\.just'$"
contains template.just '^set allow-duplicate-recipes$'
contains template.just '^\[default\]$'

case "$profile" in
    full | github)
        has LICENSE
        contains pyproject.toml '^license = "MIT"$'
        has CONTRIBUTING.md
        contains template.just '^release:'
        contains template.just '^check-release-deps:'
        contains template.just '--cov-fail-under=90'
        contains pyproject.toml 'Python :: 3\.14",$'
        omits pyproject.toml 'Python :: 3\.15'
        contains .github/workflows/ci.yml 'fromJSON\(needs\.pythons'
        contains .github/workflows/docs.yml '^  release:'
        has docs/_static/js/katex.js
        contains zensical.toml 'arithmatex'
        has "$nb"
        has dev/notebooks.py
        contains .gitignore '^notes/$'
        ;;
    minimal)
        lacks LICENSE
        # Never absent: a missing license field is easy to miss, a loud
        # placeholder is not. It must also stay valid SPDX — see AGENTS.md.
        contains pyproject.toml '^license = "LicenseRef-TODO-CHOOSE-A-LICENSE"$'
        has CONTRIBUTING.md
        omits template.just '^release:'
        omits template.just 'check-release-deps'
        lacks docs
        lacks zensical.toml
        lacks .github/workflows/docs.yml
        omits pyproject.toml 'zensical|mkdocstrings|marimo'
        lacks notebooks
        lacks dev/notebooks.py
        omits template.just 'marimo|notebook'
        omits .github/workflows/ci.yml 'canonical|notebooks'
        omits AGENTS.md 'marimo|zensical|docs/'
        ;;
    research)
        lacks LICENSE
        contains pyproject.toml '^license = "LicenseRef-TODO-CHOOSE-A-LICENSE"$'
        lacks CONTRIBUTING.md
        omits README.md 'CONTRIBUTING'
        omits template.just '^release:'
        omits template.just 'cov-fail-under'
        # Research code runs on one interpreter, so CI tests that one.
        contains pyproject.toml 'Python :: 3\.12",$'
        omits pyproject.toml 'Python :: 3\.1[3-9]'
        contains .github/workflows/ci.yml 'fromJSON\(needs\.pythons'
        contains .github/workflows/docs.yml '^  push:'
        has docs/_static/js/katex.js
        has "$nb"
        has dev/notebooks.py
        # Research notes/ hold the committed log and report.
        omits .gitignore '^notes/$'
        ;;
    *)
        echo "unknown profile '$profile'" >&2
        exit 2
        ;;
esac

case "$profile" in
    full) has .github/workflows/publish.yml ; contains CONTRIBUTING.md 'TestPyPI' ;;
    *) lacks .github/workflows/publish.yml ; [ ! -e CONTRIBUTING.md ] || omits CONTRIBUTING.md 'TestPyPI' ;;
esac

# How a notebook's metadata names the package follows `release`.
case "$profile" in
    full) contains "$nb" '^#     "demo-pkg>=0\.1",$' ;;
    github)
        contains "$nb" '^#     "demo-pkg @ git\+https://github\.com/someone-else/demo-repo@v0\.1\.0",$'
        contains template.just '^pin-notebooks:'
        contains template.just '--repo someone-else/demo-repo\)?$'
        contains template.just 'new .*--release github --repo someone-else/demo-repo --docs$'
        ;;
    research) contains "$nb" '^#     "demo-pkg @ git\+https://github\.com/someone-else/demo-pkg",$' ;;
esac
case "$profile" in
    full | github) contains template.just '^pin-notebooks:' ;;
    *) omits template.just 'pin-notebooks' ;;
esac
# Every profile with notebooks has docs, so the example declares its page.
[ ! -e "$nb" ] || contains "$nb" '^# output = "docs/notebooks/example\.md"$'

case "$profile" in
    github)
        contains pyproject.toml '^module-name = "demo_mod"$'
        contains pyproject.toml '^Repository = "https://github\.com/someone-else/demo-repo"$'
        contains zensical.toml '^repo_url = "https://github\.com/someone-else/demo-repo"$'
        ;;
    *)
        contains pyproject.toml '^module-name = "demo_pkg"$'
        ;;
esac

# The three places the docstring style is set agree.
case "$profile" in
    research) style=numpy ;;
    *) style=google ;;
esac
contains pyproject.toml "^convention = \"$style\"$"
contains .pre-commit-config.yaml "--docstring-style, \"$style\" \]$"
[ ! -e zensical.toml ] || contains zensical.toml "^docstring_style = \"$style\"$"

# Every recipe the prose mentions exists, so the generated guidance cannot
# describe a recipe that this combination of answers left out.
for doc in AGENTS.md README.md CONTRIBUTING.md; do
    [ -e "$doc" ] || continue
    for recipe in $(grep -oE 'just [a-z][a-z-]*' "$doc" | awk '{print $2}' | sort -u); do
        grep -qE "^$recipe( |:)" justfile template.just \
            || { echo "error: $profile: $doc mentions \`just $recipe\`, not in the justfiles" >&2; exit 1; }
    done
done
