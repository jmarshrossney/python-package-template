#!/usr/bin/env bash
# Render the latest tag, then `copier update` it to the working tree.
#
# Usage: [OLD_TAG=vX.Y.Z] scripts/template-update-check.sh [copier args...]
#   e.g. scripts/template-update-check.sh --data release=github
#   OLD_TAG defaults to the latest tag. The copier args (--data only) apply to
#   the old render, the update and the fresh render.
#
# Needed when a change touches questions, answers or `_exclude`, since
# `copier update` is how existing projects receive it. CI's `update` job runs
# this. Pass `--data` for the old answers whose handling changed. The scratch
# project is kept so the diff can be inspected; its path is printed at the end.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

tag="${OLD_TAG:-$(git describe --tags --abbrev=0)}"
dst="$(mktemp -d)/old"

uvx copier copy --defaults --vcs-ref="$tag" \
    --data project_name=demo-pkg \
    --data project_description="Does a thing." \
    --data github_owner=someone-else \
    --data author_name="Ada Lovelace" \
    --data author_email=ada@example.com \
    "$@" \
    . "$dst"

# Rendering from `.` (to keep absolute paths out of the leak check) records
# `_src_path: .`, which `update` resolves relative to the project and fails
# with `Unknown revision`. The absolute path stays in the scratch project.
sed -i.bak "s|^_src_path: .*|_src_path: $root|" "$dst/.copier-answers.yml"
rm "$dst/.copier-answers.yml.bak"

cd "$dst"

# Starter files belong to the project once copied (see `_exclude` in
# copier.yml). Edit every one, delete the last, and the update below must leave
# each exactly as the project has it.
starters=(README.md AGENTS.md CONTRIBUTING.md .gitignore zensical.toml
    docs/index.md docs/api.md src/demo_pkg/__init__.py tests/test_init.py
    notebooks/example.py notebooks/example/notebook.py)
present=()
for f in "${starters[@]}"; do
    if [ -e "$f" ]; then present+=("$f"); fi
done
for f in "${present[@]}"; do echo "# edited by the project" >> "$f"; done
deleted="${present[${#present[@]}-1]}"
rm "$deleted"

# `update` refuses a destination that is not a clean git repository. The
# identity and signing flags keep this independent of the user's git config.
git init -q
git add -A
git -c user.name=scratch -c user.email=scratch@example.com \
    commit -qm "render $tag" --no-gpg-sign

# --defaults answers new questions with their defaults, which is what
# exercises a default derived from an old answer. The dirty-state warning
# from --vcs-ref=HEAD is expected.
# The same args again, so a question the old tag did not have is answered as in
# the fresh render below.
uvx copier update --defaults --vcs-ref=HEAD "$@"

if ! git diff --quiet HEAD -- "${present[@]}"; then
    git --no-pager diff HEAD -- "${present[@]}"
    echo "error: the update changed a starter file" >&2
    exit 1
fi
if [ -e "$deleted" ]; then
    echo "error: the update recreated $deleted, which the project deleted" >&2
    exit 1
fi

# And it must still deliver everything else: every file other than a starter
# ends up exactly as a fresh render of the working tree has it. This catches an
# `_exclude` pattern that matches more than the starter it was written for,
# though only for a file the template added or changed since OLD_TAG.
fresh="$(dirname "$dst")/fresh"
(cd "$root" && uvx copier copy --quiet --defaults --vcs-ref=HEAD \
    --data project_name=demo-pkg \
    --data project_description="Does a thing." \
    --data github_owner=someone-else \
    --data author_name="Ada Lovelace" \
    --data author_email=ada@example.com \
    "$@" \
    . "$fresh")
missing=0
while read -r f; do
    for s in "${starters[@]}"; do [ "$f" != "$s" ] || continue 2; done
    if [ ! -e "$f" ]; then
        echo "error: the update did not deliver $f" >&2
        missing=1
    elif ! cmp -s "$f" "$fresh/$f"; then
        diff -u "$fresh/$f" "$f" >&2 || true
        echo "error: the update left $f different from a fresh render" >&2
        missing=1
    fi
done < <(cd "$fresh" && find . -type f -not -path './.git/*' \
    -not -name .copier-answers.yml | sed 's|^\./||' | sort)
[ "$missing" = 0 ] || exit 1

# Includes .copier-answers.yml, which shows how the answers were replayed.
git --no-pager diff
echo
echo "updated from $tag; scratch project kept at $dst"
