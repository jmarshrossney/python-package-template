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
# anything runs git in it: otherwise `lint-notebooks` and `dev/notebooks.py`
# would see this repository instead.
dst="$root/rendered/$variant"
# Packages the notebook-sources check depends on, beside the render rather than
# in it, so its own repository sees none of them. Kept if that check fails.
src="$dst.sources"
mkdir -p "$root/rendered"
rm -rf "$dst" "$src"

# Named profiles, not the full product of the questions.
all_on=(--data with_license=true --data with_docs=true
    --data with_maths=true --data with_marimo=true)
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
        flags+=(--data project_description="Does a thing")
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
    --data-file scripts/demo-answers.yml "${flags[@]}" . "$dst"

cd "$dst"

# The same three assertions CI makes. See the workflow for why each exclusion
# is there; the marimo-md-export and desphinx URLs, repository and docs site,
# are real third-party links, and the banner atop each template-maintained file
# names the template on purpose.
banner='Maintained by jmarshrossney/python-package-template'
fail=0
if grep -rnP '(?<!\$)\{\{|\{%' . --exclude-dir=.git --exclude=uv.lock; then
    echo "error: unrendered Jinja delimiters in generated project" >&2
    fail=1
fi
if grep -rn 'python_package_template\|python-package-template' . \
    --exclude-dir=.git --exclude=uv.lock --exclude=.copier-answers.yml \
    | grep -Fv "$banner"; then
    echo "error: template name leaked into generated project" >&2
    fail=1
fi
if grep -rn 'jmarshrossney' . --exclude-dir=.git --exclude=uv.lock \
    | grep -Ev 'jmarshrossney(/|\.github\.io/)(marimo-md-export|desphinx)' \
    | grep -Fv "$banner"; then
    echo "error: template owner leaked into generated project" >&2
    fail=1
fi

"$root/scripts/assert-profile.sh" "$variant"

[ "$fail" -eq 0 ] || exit 1

# Before `git init`, the notebook recipes say to run it. The ceiling stops git
# finding this repository above the render.
if [ -d notebooks ]; then
    if out=$(GIT_CEILING_DIRECTORIES="$root/rendered" uv run --quiet --script dev/notebooks.py paths 2>&1); then
        echo "error: notebooks.py found notebooks outside a git repository" >&2
        exit 1
    fi
    grep -q 'run `git init` first' <<< "$out" \
        || { echo "error: notebooks.py did not say to run git init: $out" >&2; exit 1; }
fi

# lint-notebooks diffs the working tree, so it needs to be a repo. Not
# `uv sync --locked`: a fresh render has no uv.lock, this call writes it.
git init -q .
uv sync --group dev

# A notebook outside notebooks/, made by `new-notebook`, and a helper module
# beside it, which marimo would reject as a notebook: the recipes must find
# notebooks by content, anywhere, and leave the helper to ruff alone. Added to
# the index before lint-notebooks, whose `git diff` ignores untracked files.
if [ -d notebooks ]; then
    uv run just new-notebook analysis/demo.py
    # One moved to another docs page, which must survive `lint-notebooks`.
    uv run just new-notebook analysis/other.py
    if grep -q '^docs-notebooks' template.just; then
        sed -i.bak 's|^# output = "docs/analysis/other.md"$|# output = "docs/guides/other.md"|' analysis/other.py
        rm analysis/other.py.bak
        grep -q '^# output = "docs/guides/other.md"$' analysis/other.py \
            || { echo "error: new-notebook did not declare its page" >&2; exit 1; }
    elif grep -q 'marimo-md-export' analysis/other.py; then
        echo "error: new-notebook declared a page without docs" >&2
        exit 1
    fi
    printf '"""Shared by the notebooks."""\n\nANSWER = 42\n' > analysis/helper.py
fi
git add -A
# Every notebook recipe takes its list from here, and an empty list passes
# lint vacuously.
if [ -d notebooks ]; then
    found=$(uv run --quiet --script dev/notebooks.py paths)
    [ "$found" = "$(printf 'analysis/demo.py\nanalysis/other.py\nnotebooks/example.py')" ] \
        || { echo "error: notebooks.py paths found: $found" >&2; exit 1; }
fi
uv run just lint-check
# A notebook source that drifted from the project's fails lint-check, and lint
# copies the project's in: viresco's catena at v0.5.0 against v0.5.1 (#45).
# Only sources are compared, so nothing resolves, and --no-sync keeps uv from
# relocking.
if [ -d notebooks ]; then
    cp pyproject.toml pyproject.toml.orig
    cp analysis/demo.py analysis/demo.py.orig
    printf '\n[tool.uv.sources]\nukceh-catena = { git = "https://github.com/NERC-CEH/catena", rev = "v0.5.1" }\nlocal = { path = "../local" }\n' >> pyproject.toml
    sed -i 's|^# ///$|#\n# [tool.uv.sources]\n# ukceh-catena = { git = "https://github.com/NERC-CEH/catena", rev = "v0.5.0" }\n# local = { path = "../../local" }\n# other = { git = "https://example.com/other", rev = "v1" }\n# ///|' analysis/demo.py
    nbs=(uv run --quiet --script dev/notebooks.py)
    if out=$(uv run --no-sync just lint-check 2>&1); then
        echo "error: lint-check passed a notebook source that differs from the project's" >&2
        exit 1
    fi
    grep -qx '  analysis/demo.py: ukceh-catena' <<< "$out" \
        || { echo "error: lint-check did not name the drifted source alone: $out" >&2; exit 1; }
    "${nbs[@]}" sources write
    "${nbs[@]}" sources check
    grep -qx '# ukceh-catena = { git = "https://github.com/NERC-CEH/catena", rev = "v0.5.1" }' analysis/demo.py \
        || { echo "error: sources write did not copy the project's source" >&2; exit 1; }
    grep -qx '# other = { git = "https://example.com/other", rev = "v1" }' analysis/demo.py
    grep -qx '# local = { path = "../../local" }' analysis/demo.py
    mv pyproject.toml.orig pyproject.toml
    mv analysis/demo.py.orig analysis/demo.py
fi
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

# The generated CI's `pythons` job, run as it is written there: the matrix is
# the classifiers.
want='["3.12", "3.13", "3.14"]'
[ "$variant" != research ] || want='["3.12"]'
got=$(sed -n "/<<'EOF'$/,/^ *EOF$/p" .github/workflows/ci.yml | sed '1d;$d' | sed 's/^          //' \
    | python3 -)
[ "$got" = "versions=$want" ] || { echo "error: pythons job gave '$got', not versions=$want" >&2; exit 1; }

if [ -d notebooks ]; then
    # A notebook's environment holds what its metadata names, the working tree
    # with the extras asked of it, and nothing from .venv.
    cp pyproject.toml pyproject.toml.orig
    printf '\n[project.optional-dependencies]\nprobe = ["tomli-w"]\n' >> pyproject.toml
    printf '# /// script\n# dependencies = ["demo-pkg[probe]>=0.1"]\n# ///\n' > probe.py
    nbrun=(uv run --quiet --script dev/notebooks.py run probe.py --)
    "${nbrun[@]}" python -c "import tomli_w, $pkg"
    if "${nbrun[@]}" python -c "import pytest" 2>/dev/null; then
        echo "error: a notebook environment sees the project's .venv" >&2
        exit 1
    fi
    mv pyproject.toml.orig pyproject.toml

    # Sources other than this package's are carried over: a git repository at a
    # tag, a subdirectory of it, a path relative to the notebook, editable or
    # not. An index source cannot be, and must fail rather than resolve from
    # PyPI.
    build=$(sed -n '/^\[build-system\]/,/^$/p' pyproject.toml)
    for p in repo:gitpkg repo/subpkg:sub pathpkg:pathpkg editpkg:editpkg; do
        d=$src/${p%:*} n=${p#*:}
        mkdir -p "$d/src/$n"
        printf '[project]\nname = "%s"\nversion = "0.1"\n\n%s\n' "$n" "$build" > "$d/pyproject.toml"
        touch "$d/src/$n/__init__.py"
    done
    git -C "$src/repo" init -q
    git -C "$src/repo" add .
    git -C "$src/repo" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -qm init
    git -C "$src/repo" -c tag.gpgsign=false tag v0.1
    mkdir -p sourced
    cat > sourced/probe.py <<EOF
# /// script
# dependencies = ["gitpkg; python_version >= '3'", "sub", "pathpkg", "editpkg", "tomli-w"]
#
# [tool.uv.sources]
# gitpkg = { git = "file://$src/repo", tag = "v0.1" }
# sub = { git = "file://$src/repo", tag = "v0.1", subdirectory = "subpkg" }
# pathpkg = { path = "$(realpath --relative-to=sourced "$src/pathpkg")" }
# editpkg = { path = "$src/editpkg", editable = true }
# ///
EOF
    nbrun=(uv run --quiet --script dev/notebooks.py run sourced/probe.py --)
    "${nbrun[@]}" python -c "import gitpkg, sub, pathpkg, editpkg, tomli_w, $pkg"
    sed -i 's|^# pathpkg = .*|# tomli-w = { index = "pytorch" }|; s|"pathpkg", ||' sourced/probe.py
    if out=$("${nbrun[@]}" python -c "" 2>&1); then
        echo "error: an index source was dropped rather than refused" >&2
        exit 1
    fi
    grep -q 'tomli-w = .*cannot be carried over' <<< "$out" \
        || { echo "error: the refused source was not named: $out" >&2; exit 1; }
    # -f: git objects are read-only, and rm asks before removing those when
    # stdin is a terminal.
    rm -rf probe.py sourced "$src"
fi

if grep -q '^check-release-deps:' template.just; then
    cp pyproject.toml pyproject.toml.orig
    # Asserts that check-release-deps, at version $1, names exactly the rest.
    deps_check() {
        sed -i "s|^version = .*|version = \"$1\"|" pyproject.toml
        local out named want
        out=$(uv run --no-sync just check-release-deps 2>&1) || true
        named=$({ grep -o '^  [^: ]*' <<< "$out" || true; } | sed 's/^  //' | sort -u | xargs)
        want=$(printf '%s\n' "${@:2}" | sort -u | xargs)
        [ "$named" = "$want" ] || {
            echo "error: check-release-deps at $1 named '$named', not '$want':" >&2
            echo "$out" >&2
            exit 1
        }
    }
    # Pre-release-looking text outside a version specifier, or under `!=`, and
    # a pre-release specifier, which only a stable version refuses.
    sed -i "s|^dependencies = \[\]\$|dependencies = [\"h5py>=3.0\", \"py3a1b>=1.0; python_version < '3.13'\", \"legacy!=2.0b1\", \"pkg @ git+https://example.com/pkg@v1.0rc1\", \"xarray-annotated[cf]>=0.9.0rc2\"]|" pyproject.toml
    deps_check 0.1.0 'xarray-annotated[cf]>=0.9.0rc2'
    deps_check 0.1.0rc1

    # Sources, against a local repository with a stable tag, a pre-release tag
    # on the same commit, a branch, and an untagged commit after them.
    deps=$src/deps
    mkdir -p "$deps"
    g=(git -C "$deps" -c user.name=t -c user.email=t@t -c commit.gpgsign=false -c tag.gpgsign=false)
    "${g[@]}" init -q
    "${g[@]}" commit -q --allow-empty -m one
    "${g[@]}" tag v1.0
    "${g[@]}" tag -a v1.1rc1 -m rc
    "${g[@]}" branch feature
    "${g[@]}" commit -q --allow-empty -m two
    commit=$("${g[@]}" rev-parse HEAD)
    url=file://$deps
    cp pyproject.toml.orig pyproject.toml
    sed -i 's|^dependencies = \[\]$|dependencies = ["S_Tag>=1", "s-pre>=1", "s-commit>=1", "s-branch>=1", "s-norev>=1", "s-tagkey>=1", "s-unknown>=1", "s-path>=1", "s-url>=1", "s-index>=1"]|' pyproject.toml
    cat >> pyproject.toml <<TOML

[tool.uv.sources]
s-tag = { git = "$url", rev = "v1.0" }
s-pre = [{ git = "$url", rev = "v1.1rc1", marker = "sys_platform == 'linux'" }, { git = "$url", rev = "v1.0", marker = "sys_platform != 'linux'" }]
s-commit = { git = "$url", rev = "${commit:0:12}" }
s-branch = { git = "$url", rev = "feature" }
s-norev = { git = "$url" }
s-tagkey = { git = "$url", tag = "v1.0" }
s-unknown = { git = "$url", rev = "nonesuch" }
s-path = { path = "../s-path" }
s-url = { url = "https://example.com/s-url-1.0.tar.gz" }
s-index = { index = "pytorch" }
dev-only = { git = "$url" }
TOML
    if grep -qx 'release: pypi' .copier-answers.yml; then
        for v in 0.1.0 0.1.0rc1; do
            deps_check $v s-tag s-pre s-commit s-branch s-norev s-tagkey s-unknown s-path s-url
        done
    else
        rejected=(s-branch s-norev s-tagkey s-unknown s-path)
        deps_check 0.1.0rc1 "${rejected[@]}"
        deps_check 0.1.0 "${rejected[@]}" s-pre s-commit
    fi
    mv pyproject.toml.orig pyproject.toml
    rm -rf "$deps"
fi
if [ "$variant" != "minimal" ]; then
    uv run just lint-notebooks
    uv run just run-notebook analysis/demo.py
    # The docs workflow's two steps: export through the overlay, then build.
    uv run just docs-notebooks
    test -f docs/notebooks/example.md
    test -f docs/analysis/demo.md
    test -f docs/guides/other.md
    test ! -e docs/analysis/other.md
    # A notebook without a page is skipped, and named, when none is given,
    # and blocks its own export when given, not another's.
    cp analysis/demo.py analysis/demo.py.orig
    sed -i.bak '/^# \[tool\.marimo-md-export\]$/d;/^# output = /d' analysis/demo.py
    rm docs/analysis/demo.md
    out=$(uv run just docs-notebooks 2>&1) \
        || { echo "error: docs-notebooks failed on a notebook without a page: $out" >&2; exit 1; }
    test ! -e docs/analysis/demo.md
    grep -q 'no page: analysis/demo.py' <<< "$out" \
        || { echo "error: docs-notebooks did not name the skipped notebook: $out" >&2; exit 1; }
    uv run just docs-notebooks notebooks/example.py
    if out=$(uv run just docs-notebooks analysis/demo.py 2>&1); then
        echo "error: docs-notebooks exported a notebook that declares no page" >&2
        exit 1
    fi
    grep -q 'output = "docs/analysis/demo.md"' <<< "$out" \
        || { echo "error: docs-notebooks did not name the missing key: $out" >&2; exit 1; }
    mv analysis/demo.py.orig analysis/demo.py
    rm analysis/demo.py.bak

    # Export options come from the notebook's script block, which needs an
    # exporter that reads them and refuses a key it does not know.
    cp notebooks/example.py notebooks/example.py.orig
    sed -i '/^# output = /a # overlow = "scroll"' notebooks/example.py
    if out=$(uv run just docs-notebooks notebooks/example.py 2>&1); then
        echo "error: the exporter accepted an unknown script-block key" >&2
        exit 1
    fi
    grep -q 'overlow' <<< "$out" \
        || { echo "error: the export failed, but not on the unknown key: $out" >&2; exit 1; }
    sed -i 's/^# overlow = /# overflow = /' notebooks/example.py
    uv run just docs-notebooks notebooks/example.py
    mv notebooks/example.py.orig notebooks/example.py
    # A notebook that raises: with a page, the export fails on the cell unless
    # it is marked `# @raises`; without one, run-notebook fails.
    cat > analysis/boom.py <<'NB'
# /// script
# dependencies = ["marimo"]
#
# [tool.marimo-md-export]
# output = "docs/analysis/boom.md"
# ///
import marimo

app = marimo.App()


@app.cell
def _():
    raise RuntimeError("boom")


if __name__ == "__main__":
    app.run()
NB
    if out=$(uv run just docs-notebooks analysis/boom.py 2>&1); then
        echo "error: docs-notebooks exported a notebook that raises" >&2
        exit 1
    fi
    grep -q 'boom' <<< "$out" \
        || { echo "error: docs-notebooks failed, but not on the raising cell: $out" >&2; exit 1; }
    awk '/^    raise /{print "    # @raises RuntimeError"}1' analysis/boom.py > analysis/boom.py.bak
    mv analysis/boom.py.bak analysis/boom.py
    uv run just docs-notebooks analysis/boom.py
    sed -i.bak '/^# \[tool\.marimo-md-export\]$/d;/^# output = /d' analysis/boom.py
    if out=$(uv run just run-notebook analysis/boom.py 2>&1); then
        echo "error: run-notebook passed a notebook that raises" >&2
        exit 1
    fi
    grep -q 'boom' <<< "$out" \
        || { echo "error: run-notebook failed, but not on the raising cell: $out" >&2; exit 1; }
    rm -f analysis/boom.py analysis/boom.py.bak docs/analysis/boom.md
    rm -rf docs/analysis/boom_assets
    uv run just docs
fi
# The default recipe, as a user runs it: the steps above call each recipe on
# its own, so they cannot catch one recipe's arguments swallowing the next.
uv run just

# A project recipe placed before the import replaces the template's and leaves
# the default alone, and a redefined hook runs before its recipe.
cp justfile justfile.orig
{ printf 'test:\n  @echo project test\n'
  ! grep -q '^docs:' template.just || printf 'pre-docs:\n  @touch .pre-docs-ran\n'
  cat justfile.orig; } > justfile
[ "$(uv run just test)" = "project test" ] \
    || { echo "error: a justfile recipe did not replace the template's" >&2; exit 1; }
uv run just --dry-run 2>&1 | grep -q '^pyright$' \
    || { echo "error: a justfile recipe displaced the default" >&2; exit 1; }
if grep -q '^docs:' template.just; then
    uv run just docs
    test -f .pre-docs-ran || { echo "error: docs did not run pre-docs" >&2; exit 1; }
    rm .pre-docs-ran
fi
mv justfile.orig justfile

# The changelog: the PR template's section, as CI checks it; `add` keyed on PR
# numbers, under the version or the date; `notes` for a pre-release; and a PR
# that edits CHANGELOG.md. In a scratch repository, with the PRs from a file.
cl=$src/changelog
mkdir -p "$cl"
cp dev/changelog.py "$cl/"
(
    cd "$cl"
    chk() { python3 changelog.py check --body-file "$@"; }
    expect_fail() {
        local out
        if out=$(chk "$1" 2>&1); then
            echo "error: changelog check passed $1" >&2
            exit 1
        fi
        grep -q -- "$2" <<< "$out" \
            || { echo "error: changelog check failed $1, but not on '$2': $out" >&2; exit 1; }
    }
    cp "$dst/.github/pull_request_template.md" body.md
    expect_fail body.md 'is empty'
    sed 's/^## Changelog$/&\n\nAdds a thing. It is documented./' body.md > ok.md
    chk ok.md >/dev/null
    printf '## Changelog\n\nnone\n\n## AI use\n\nnone\n' > none.md
    chk none.md >/dev/null
    printf '## Changelog\n\nBreaking: replace the justfile.\n\n## AI use\n\nnone\n' > breaking.md
    chk breaking.md >/dev/null
    # The AI use section is required, whatever it says, and closes the
    # changelog section, so a footer below it is not read as a second line.
    printf '## Changelog\n\nAdds a thing.\n' > noai.md
    expect_fail noai.md "no '## AI use' section"
    printf '## Changelog\n\nAdds a thing.\n\n## AI use\n\nDrafted with an agent.\n\nGenerated with a tool.\n' > footer.md
    chk footer.md >/dev/null
    printf '## Changelog\n\n- One.\n- Two.\n' > two.md
    expect_fail two.md 'a second bullet'
    printf '## Changelog\n\nSee https://example.com for it.\n' > link.md
    expect_fail link.md 'a link'
    printf '## Changelog\n\nOne. Two. Three.\n' > three.md
    expect_fail three.md '3 sentences'
    printf '## Changelog\n\n%0301d\n' 0 > long.md
    expect_fail long.md '301 characters'
    printf '## Changelog\n\nBREAKING: replace the justfile.\n' > caps.md
    expect_fail caps.md "'Breaking: '"
    printf 'Nothing here.\n' > nosection.md
    expect_fail nosection.md "no '## Changelog' section"
    # Through the environment, as CI passes it, and with the CRLF line endings
    # GitHub stores for a body edited in its web editor.
    PR_BODY=$(cat ok.md) python3 changelog.py check >/dev/null
    PR_BODY=$(sed 's/$/\r/' ok.md) python3 changelog.py check >/dev/null

    # The starter is what `add` writes into a project without one.
    printf '[{"number": 2, "url": "u2", "body": "## Changelog\\n\\nAdds B."}]' > prs.json
    python3 changelog.py add --version 0.1.0rc1 --prs prs.json >/dev/null
    sed '/^## /,$d' CHANGELOG.md | cmp -s - "$dst/CHANGELOG.md" \
        || { echo "error: the CHANGELOG.md starter differs from what add writes" >&2; exit 1; }
    cp "$dst/CHANGELOG.md" CHANGELOG.md
    cat > prs.json <<'JSON'
[{"number": 1, "url": "u1", "body": "From before the scheme."},
 {"number": 2, "url": "u2", "body": "## Changelog\n\nAdds B."},
 {"number": 3, "url": "u3", "body": "## Changelog\n\nnone"},
 {"number": 4, "url": "u4", "body": "Bypassed the check."},
 {"number": 7, "url": "u7", "body": "Edited on GitHub.\r\n\r\n## Changelog\r\n\r\nAdds G.\r\n\r\n## AI use\r\n\r\nnone"}
]
JSON
    out=$(python3 changelog.py add --version 0.1.0rc1 --prs prs.json 2>&1)
    grep -q 'skipped: #4$' <<< "$out" \
        || { echo "error: add did not name a PR without a section: $out" >&2; exit 1; }
    [ "$(python3 changelog.py notes 0.1.0rc2)" = "$(printf -- '- Adds B. ([#2](u2))\n- Adds G. ([#7](u7))')" ] \
        || { echo "error: a pre-release did not take its version's section" >&2; exit 1; }
    sed -i 's/^]$/, {"number": 5, "url": "u5", "body": "## Changelog\\n\\nAdds E."}\n]/' prs.json
    python3 changelog.py add --version 0.1.0 --prs prs.json >/dev/null
    python3 changelog.py add --version 0.1.0 --prs prs.json >/dev/null
    [ "$(python3 changelog.py notes v0.1.0)" = "$(printf -- '- Adds B. ([#2](u2))\n- Adds G. ([#7](u7))\n- Adds E. ([#5](u5))')" ] \
        || { echo "error: add is not keyed on PR numbers:" >&2; cat CHANGELOG.md >&2; exit 1; }
    sed -i 's/^]$/, {"number": 6, "url": "u6", "body": "## Changelog\\n\\nAdds F."}]/' prs.json
    python3 changelog.py add --date --prs prs.json >/dev/null
    [ "$(grep '^## ' CHANGELOG.md | xargs)" = "## $(date -u +%F) ## 0.1.0" ] \
        || { echo "error: add did not put the new section first:" >&2; cat CHANGELOG.md >&2; exit 1; }
    if out=$(python3 changelog.py notes 0.2.0 2>&1); then
        echo "error: notes found a section for a version without one" >&2
        exit 1
    fi
    grep -q 'just changelog 0.2.0' <<< "$out"
    rm CHANGELOG.md
    out=$(python3 changelog.py notes 0.2.0 2>&1) || true
    grep -q 'no CHANGELOG.md: run `just changelog 0.2.0`' <<< "$out" \
        || { echo "error: notes did not say how to create CHANGELOG.md: $out" >&2; exit 1; }

    g=(git -c user.name=t -c user.email=t@t -c commit.gpgsign=false)
    "${g[@]}" init -q
    cp "$dst/CHANGELOG.md" .
    "${g[@]}" add -A
    "${g[@]}" commit -qm base
    echo x > other.txt
    "${g[@]}" add -A
    "${g[@]}" commit -qm 'no changelog'
    chk ok.md --base HEAD^1 >/dev/null
    echo '- sneaked in' >> CHANGELOG.md
    "${g[@]}" commit -qam changelog
    if out=$(chk ok.md --base HEAD^1 2>&1); then
        echo "error: the check passed a PR that edits CHANGELOG.md" >&2
        exit 1
    fi
    grep -q 'changes CHANGELOG.md' <<< "$out"
)
rm -rf "$cl"

uv build
# The generated CI's `smoke` job: the built wheel installs and runs on its own.
uv run --isolated --no-project --with dist/*.whl python -c "import $pkg"
# Pins find the project's dependency by name, so a URL under another owner and
# a bare name are caught as well as a stale tag; extras and a marker survive,
# and only the script metadata is touched, never a link in the notebook body.
if grep -qx 'release: github' .copier-answers.yml; then
    pins=(uv run --quiet --script dev/notebooks.py pins --release github --repo someone-else/demo-repo)
    url=git+https://github.com/someone-else/demo-repo@v9.9.9
    sed -i.bak -E 's#"demo-pkg @ [^"]*"#"demo-pkg @ git+https://github.com/Old-Owner/demo-repo.git"#' analysis/demo.py
    sed -i.bak -E "s#\"demo-pkg @ [^\"]*\"#\"demo-pkg[x] ; python_version >= '3.12'\"#" analysis/other.py
    printf '# see "https://github.com/someone-else/demo-repo"\n' >> analysis/demo.py
    rm analysis/demo.py.bak analysis/other.py.bak
    grep -q Old-Owner analysis/demo.py
    [ "$("${pins[@]}" check 9.9.9)" = "$(printf 'analysis/demo.py\nanalysis/other.py\nnotebooks/example.py')" ] \
        || { echo "error: pins check missed an unpinned notebook" >&2; exit 1; }
    "${pins[@]}" write 9.9.9
    [ -z "$("${pins[@]}" check 9.9.9)" ] \
        || { echo "error: pins write left a notebook unpinned" >&2; exit 1; }
    grep -q "\"demo-pkg @ $url\"" analysis/demo.py
    grep -q "\"demo-pkg\[x\] @ $url ; python_version >= '3.12'\"" analysis/other.py
    grep -q '^# see "https://github.com/someone-else/demo-repo"$' analysis/demo.py
    git checkout -- analysis/demo.py analysis/other.py notebooks/example.py
fi
# For PyPI the pin is a floor at the release's major.minor (#12): the notebooks
# are tested against the working tree only, so may use anything in it.
if grep -qx 'release: pypi' .copier-answers.yml; then
    pins=(uv run --quiet --script dev/notebooks.py pins --release pypi --repo someone-else/demo-pkg)
    [ -z "$("${pins[@]}" check 0.1.0)" ] \
        || { echo "error: pins check flagged a fresh render's floors" >&2; exit 1; }
    sed -i.bak -E "s#\"demo-pkg>=0\.1\"#\"demo-pkg[x]>=0.1 ; python_version >= '3.12'\"#" analysis/other.py
    rm analysis/other.py.bak
    [ "$("${pins[@]}" check 0.3.0rc1)" = "$(printf 'analysis/demo.py\nanalysis/other.py\nnotebooks/example.py')" ] \
        || { echo "error: pins check missed a stale floor" >&2; exit 1; }
    "${pins[@]}" write 0.3.0rc1
    [ -z "$("${pins[@]}" check 0.3.0)" ] \
        || { echo "error: pins write left a stale floor" >&2; exit 1; }
    grep -q '"demo-pkg>=0.3"' notebooks/example.py
    grep -q "\"demo-pkg\[x\]>=0.3 ; python_version >= '3.12'\"" analysis/other.py
    git checkout -- analysis/demo.py analysis/other.py notebooks/example.py
fi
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
