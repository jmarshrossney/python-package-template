# ADR 0015: Dependency floors only where a maintained file needs a feature

| | |
|---|---|
| **Status** | Accepted; amends decision 1 of [ADR 0001](0001-dependency-floors-cutoff-and-canary.md) |
| **Date** | 2026-12-14 |
| **Discussion** | [#47](https://github.com/jmarshrossney/python-package-template/issues/47), which stays open |

## Context

ADR 0001 kept a floor on every package in the generated `[dependency-groups]`, raised only for a feature the template needed.
Most of those floors were simply the version current when the template was written: `ruff>=0.16.1`, `pre-commit>=4.6.1`, `zensical>=0.0.52`.
They protected nothing, since `uv sync` resolves past them and `uv.lock` holds the versions, but they sat in a tracked file, so each one was a line the template might change and a project might also have changed.
[#47](https://github.com/jmarshrossney/python-package-template/issues/47) asks that choosing versions be the project's job, not the template's, and proposes a copy-time `uv add`.

## Decision

1. **`[dependency-groups]` names packages bare**, except where a file the template maintains needs a feature of the package, in which case the floor is the oldest version with that feature and a comment says what it is.
2. **The floors kept** are measured, not guessed:

   | Floor | Needed by |
   |---|---|
   | `marimo>=0.26.0` | `marimo check --fix` deleting the bare `return` that ends a cell, as ruff does (ADR 0006) |
   | `rust-just>=1.45.0` | `[default]` and `[arg(pattern=...)]` in `template.just`; 1.44.0 fails to parse it |
   | `pytest>=9.0.0` | `testpaths` in `[tool.pytest]`; 8.4.2 ignores the table |

3. **There are still no `_tasks`.**
4. ADR 0001's cutoff, canary and `just bump` are unchanged, as is the `uv_build` range of [ADR 0002](0002-uv-build-range-follows-installed-uv.md), which is a build requirement, not a dependency.

## Reasons

- A floor the template keeps is one a maintained file depends on, so a project whose lockfile predates it fails with a resolution error that names the package rather than with an obscure error from the tool.
  Any other floor guards nothing the template cares about.
- With no versions to move, the template stops changing these lines, and `copier update` stops conflicting on them.
- `uv lock --upgrade` already moves every version a project uses; the template need not.

## Alternatives

| Alternative | Why not |
|---|---|
| Keep every floor (ADR 0001 as it was) | Lines that change for no reason a project needs, and conflict when they do |
| A copy-time `_tasks` entry running `uv add` (#47's proposal) | `--trust` for every `copy` and `update` (ADR 0004); uv and the network at copy time; and with the groups gone from the template, `copier update` deletes them from every existing project that had not edited them |
| No floors at all | An old lockfile meets a new `template.just` or notebook recipe with an old tool, and fails obscurely |

## Consequences

- On `copier update` to v0.8.0, the removed floors merge cleanly where a project kept the template's lines, and conflict once where it raised one: keep the project's side.
- A new template feature that needs a newer tool must add or raise that tool's floor, with its comment, in the same change.
- The floors were checked by parsing and collecting with older versions (`uvx --from rust-just==1.44.0 just --list`, `uvx --from pytest==8.4.2 pytest --co`), not by a test; re-measure when a maintained file starts using something new.
