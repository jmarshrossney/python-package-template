# ADR 0013: What a release may depend on follows its target

| | |
|---|---|
| **Status** | Accepted |
| **Date** | 2026-12-08 |
| **Discussion** | [#41](https://github.com/jmarshrossney/python-package-template/issues/41) |

## Context

`check-release-deps` read only the version specifiers in `[project]` dependencies and extras, and `release` ran it only for a stable version, refusing a specifier that allows a pre-release.
It never read `[tool.uv.sources]`.

A git source is not resolved against its specifier: a tag, a commit or a branch tip all satisfy it with whatever version the package declares.
So for a project whose runtime dependencies come from git, the check almost never applied.
viresco prepared 0.9.0 with two dependencies as `{ git = "…" }` and no ref, following each repository's default branch, and the check passed.
The lockfile recorded a commit, but the tag did not: anything resolving from the tag's `pyproject.toml`, including the notebook headers `pins` writes from these sources, got whatever the branch held at install time.

## Decision

`release` runs `check-release-deps` for every release, and the check reads the version from `pyproject.toml`.
For each `[tool.uv.sources]` entry of a runtime dependency or extra:

| Release | Allowed |
|---|---|
| PyPI, any | no git, url or path source |
| GitHub, pre-release | a git source pinned to a tag or a commit; a url source |
| GitHub, stable | a git source pinned to a tag that is not a pre-release; a url source |

Index and workspace sources, and dependency groups, are not checked.
A stable version also refuses a specifier that allows a pre-release, as before.

A git source is written `rev = "<ref>"`.
The check finds what a `rev` names with `git ls-remote`: a tag, a branch (refused), a hex string taken as a commit, or nothing (refused).
An unreachable remote fails the check.
In a project with marimo, `tag =` is refused in favour of `rev =`.

## Reasons

- **PyPI.** `[tool.uv.sources]` is not in the built metadata, so the wheel names a bare dependency, which pip looks for on PyPI and either fails to find or finds as an unrelated package.
- **Branches, at any release.** A branch moves, so two installs of one tag can run different dependency code, and neither need be the code the release was tested with.
- **Commits, for a GitHub pre-release.** An early project often needs an upstream fix that is not released yet; making upstream tag it just to cut an rc is friction for nothing, and a commit is reproducible.
- **Tags only, for a GitHub stable release.** A commit is reproducible too; its costs are elsewhere:
  - composition: uv does not unify two git refs of one package, so a project depending on this release and on the same upstream must pin exactly the commit named here, where two tags at least mean something to agree on;
  - durability: a tag keeps its commit reachable, where a bare commit can be garbage-collected after a force-push upstream;
  - meaning: a tag says the upstream maintainer stands behind that state, a commit only that this project was tested against it.

  A stable release claims its dependencies are in a supported state, and tagging is cheap.
- **No pre-release tags in a stable release**, for the reason the specifier check already gave.
- **Path sources at a GitHub release.** Users install the tag, and a path names something on the maintainer's machine.
- **Url sources at a GitHub release.** An archive URL names fixed content, as a tag does.
- **`rev =`, not `tag =`.** `dev/notebooks.py` carries a notebook's source over as `git+<url>@<ref>`, while the project's own `[tool.uv.sources]` also applies to the working tree.
  uv lowers `rev = X` to that same URL but `tag = X` to a different one, and then reports conflicting URLs for the package.
  So the key cannot say which kind of ref it is, and the check asks the remote.
  The refusal is marked `NOTE` in the recipe, to be dropped if uv comes to treat the two alike.

## Consequences

- `release` needs to reach every git source's remote, with the credentials `uv sync` uses.
- A tag that does not parse as a version, such as `release-2024`, counts as a stable tag.
- A PEP 508 direct reference in `[project]` (`pkg @ git+…@ref`) is still not checked.
- Projects made before this decision get the check on `copier update`, but not the guidance in `AGENTS.md` or `CONTRIBUTING.md`, which are starters.

## Rejected

- **Commits for a stable release**, for the reasons above.
- **Telling tags from commits by key**, `tag =` against `rev =`: the notebook pins rule out `tag =`.
- **Checking only stable releases**: a pre-release with a branch source has the same reproducibility problem, and a PyPI pre-release the same missing dependency.
