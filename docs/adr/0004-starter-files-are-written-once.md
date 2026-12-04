# ADR 0004: Starter files are written once, by `copier copy`

| | |
|---|---|
| **Status** | Accepted; decisions 2 and 3 amended by [ADR 0005](0005-config-that-projects-rewrite-is-a-starter.md) |
| **Date** | 2026-12-03 |

Results below were measured with Copier 9.19.1.

## Context

Some generated files are a starting point that each project is expected to replace: the README, AGENTS.md, the docs landing page, the placeholder package and its tests, and the example notebook.
`copier update` merges template changes into them three ways, like `git merge`.
A file the project has only appended to merges cleanly, but one it has rewritten conflicts on nearly every template change, and the template's side of the conflict is never wanted.

Updating dotdoc to v0.4.0 showed this.
Its README is written for users and its AGENTS.md had been cut to a list of gotchas, so both conflicted as whole files, as did its docs landing page; resolving them meant discarding the template's side every time.

Placeholders are also routinely deleted: the example notebook, `docs/getting-started.md` before it, and tests for a placeholder function.

## Decision

1. **Starter files are rendered on `copy` and excluded on `update`**, by templated `_exclude` entries in `copier.yml`:
   `"{% if _copier_operation == 'update' %}README.md{% endif %}"`.
2. **The starters are** `README.md`, `AGENTS.md`, `docs/index.md`, `docs/api.md`, `src/<package>/__init__.py`, `src/<package>/cli.py`, `tests/test_init.py`, `tests/test_cli.py` and `notebooks/example/notebook.py`.
3. **Everything else stays tracked**, so template changes keep reaching it: the build, lint and CI configuration, the justfile, `zensical.toml` (whose theme and extensions the template maintains), and CONTRIBUTING.md, which is kept as a standard set of instructions that projects append to.
4. **The AGENTS.md starter is short**: the project overview, where to find the commands, the conventions no file states, and an empty Gotchas section.
   What the justfile, `pyproject.toml` or a hook already says or enforces is left out, and the release procedure moves to CONTRIBUTING.md, which is tracked.

## Reasons

Tested with a throwaway template, each starter edited, untouched or deleted in the project before `copier update`:

| Mechanism | Edited | Untouched | Deleted | Needs `--trust` |
|---|---|---|---|---|
| Tracked (the default) | Three-way merge; conflicts if rewritten | Updated | Stays deleted if the template did not change it | No |
| `_skip_if_exists` | Kept | Never updated | **Recreated on every update** | No |
| `_tasks` that write the file | Kept | Never updated | Stays deleted | **Yes** |
| Copy-only `_exclude` | Kept | Never updated | Stays deleted | No |

- `_copier_operation` is defined when `_exclude` is rendered, although it renders empty in question defaults.
- Templated paths such as `src/{{ package_name }}/__init__.py` match.
- Updating from a version that tracked the files to one that excludes them on update left an edited file edited, an untouched file untouched, and a deleted file deleted: nothing in an existing project is removed.
- `scripts/template-update-check.sh` edits every starter, deletes one, updates from the latest tag, and fails if any of them changed.

## Consequences

- Improvements to a starter reach new projects only, including a better AGENTS.md starter.
  Existing projects that want one copy it from a fresh render by hand.
- An existing project never receives a newly added starter on update, such as `notebooks/example/notebook.py` for a project made before it existed.
- Setting `_exclude` replaces Copier's default list, so `copier.yml` restates the defaults; a later Copier that adds a default will not apply it here until it is copied in.
- A starter that becomes a template-maintained file, or the reverse, changes how existing projects are updated, so it is a decision for a new ADR rather than an edit to the list.

## Rejected

- **`_skip_if_exists`**: recreates a deleted placeholder on every update.
- **`_tasks`**: would make `--trust` mandatory for every `copy` and `update`, which the template avoids, and would generate files from shell commands rather than from templates.
- **Dropping the files from the template**: new projects lose a useful start, and the template's checks lose a rendered README and AGENTS.md to check recipe names against.
- **Tracking them and resolving conflicts on each update**: the template's side of those conflicts is never the one kept.
