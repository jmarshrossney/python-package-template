#!/usr/bin/env bash
# Render the template and run the generated project's suite.
#
# The render is kept in rendered/<variant>/ at the repository root, which is
# gitignored, replacing the last one, so the result can be browsed afterwards.
#
# Usage: scripts/template-check.sh [full|github|minimal|research]
#
# The `render` job in .github/workflows/test-template.yml runs this script, so
# the local check and CI cannot drift apart.
set -euo pipefail

variant="${1:-full}"
case "$variant" in
    full | github | minimal | research) ;;
    *)
        echo "variant must be 'full', 'github', 'minimal' or 'research', got '$variant'" >&2
        exit 2
        ;;
esac

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Nested in this repository, so the render gets its own `git init` below before
# anything runs git in it: otherwise `check-canonical` and `_notebook-paths`
# would see this repository instead.
dst="$root/rendered/$variant"
mkdir -p "$root/rendered"
rm -rf "$dst"

# Named profiles, not the full product of the questions.
all_on=(--data with_license=true --data with_docs=true
    --data with_maths=true --data with_marimo=true)
description="Does a thing."
# Import name, as the generated smoke check imports it.
pkg=demo_pkg
case "$variant" in
    full) flags=(--data kind=software --data release=pypi "${all_on[@]}") ;;
    # Differs from full in `release`, and in an import name and repository
    # name that both differ from the distribution name, as in catena: the build
    # needs `module-name`, and the notebook pins must name the repository.
    github)
        pkg=demo_mod
        flags=(--data kind=software --data release=github "${all_on[@]}"
            --data package_name="$pkg" --data repo_name=demo-repo)
        ;;
    minimal)
        flags=(--data kind=software --data release=none
            --data with_license=false --data with_docs=false --data with_marimo=false)
        # No full stop: the module docstring must add one, or ruff's D415 fails.
        description="Does a thing"
        ;;
    # Everything else from the `kind` defaults: no release, no licence.
    # And numpy docstrings, which no other profile uses.
    research) flags=(--data kind=research --data docstring_style=numpy) ;;
esac

# Rendered from `.` inside the repository, exactly as CI does, not from an
# absolute path: Copier records the source in .copier-answers.yml, and an
# absolute path would trip the owner-leak check below on any machine whose home
# directory happens to contain the owner's name.
cd "$root"

# --vcs-ref=HEAD tests the working tree rather than the last release. The
# dirty-state warning Copier prints is expected.
uvx copier copy --defaults --vcs-ref=HEAD \
    --data project_name=demo-pkg \
    --data project_description="$description" \
    --data github_owner=someone-else \
    --data author_name="Ada Lovelace" \
    --data author_email=ada@example.com \
    "${flags[@]}" \
    . "$dst"

cd "$dst"

# The same three assertions CI makes. See the workflow for why each exclusion
# is there; the marimo-md-export and desphinx URLs, repository and docs site,
# are real third-party links.
fail=0
if grep -rnP '(?<!\$)\{\{|\{%' . --exclude-dir=.git --exclude=uv.lock; then
    echo "error: unrendered Jinja delimiters in generated project" >&2
    fail=1
fi
if grep -rn 'python_package_template\|python-package-template' . \
    --exclude-dir=.git --exclude=uv.lock --exclude=.copier-answers.yml; then
    echo "error: template name leaked into generated project" >&2
    fail=1
fi
if grep -rn 'jmarshrossney' . --exclude-dir=.git --exclude=uv.lock \
    | grep -Ev 'jmarshrossney(/|\.github\.io/)(marimo-md-export|desphinx)'; then
    echo "error: template owner leaked into generated project" >&2
    fail=1
fi

"$root/scripts/assert-profile.sh" "$variant"

[ "$fail" -eq 0 ] || exit 1

# check-canonical diffs the working tree, so it needs to be a repo. Not
# `uv sync --locked`: a fresh render has no uv.lock, this call writes it.
git init -q .
uv sync --group dev

# A notebook outside notebooks/, made by `new-notebook`, and a helper module
# beside it, which marimo would reject as a notebook: the recipes must find
# notebooks by content, anywhere, and leave the helper to ruff alone. Added to
# the index before check-canonical, whose `git diff` ignores untracked files.
if [ -d notebooks ]; then
    uv run just new-notebook analysis/demo.py
    printf '"""Shared by the notebooks."""\n\nANSWER = 42\n' > analysis/helper.py
fi
git add -A
uv run just lint-check
# Only notebooks are exempt from ruff rules, by their own `# ruff: noqa`: a
# helper beside one must still fail on a bare expression.
if [ -d analysis ]; then
    printf 'x = 1\nx\n' > analysis/bad.py
    if uv run ruff check --quiet analysis/bad.py >/dev/null; then
        echo "error: ruff exempted a helper module beside a notebook" >&2
        exit 1
    fi
    rm analysis/bad.py
fi
uv run just typecheck
uv run just test-cov
if [ "$variant" != "minimal" ]; then
    uv run just check-canonical
    uv run just check-notebooks
    # The docs workflow's two steps: export through the overlay, then build.
    uv run just docs-notebooks
    test -f docs/notebooks/example.md
    test -f docs/notebooks/analysis/demo.md
    uv run just docs
fi
uv build
# The generated CI's `smoke` job: the built wheel installs and runs on its own.
uv run --isolated --no-project --with dist/*.whl python -c "import $pkg"
# Last, because it rewrites pins and relocks. Cutoff lifted as in CI.
if [ "$variant" = "full" ]; then
    UV_EXCLUDE_NEWER="$(date -u +%F)" uv run just bump
    v=$(uv self version --short)
    grep -q "rev: $v$" .pre-commit-config.yaml
    grep -q "uv_build>=${v%.*}.0,<" pyproject.toml
fi

echo
echo "render kept at rendered/$variant/"
if [ -d site ]; then
    echo "  docs: open rendered/$variant/site/index.html, or"
    echo "        cd rendered/$variant && uv run just docs-serve"
fi
