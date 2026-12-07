# ADR 0005: Configuration that every real project rewrites is a starter

| | |
|---|---|
| **Status** | Accepted; amends decisions 2 and 3 of [ADR 0004](0004-starter-files-are-written-once.md); decision 3 amended by [ADR 0012](0012-the-justfile-is-a-starter.md) |
| **Date** | 2026-12-04 |

## Context

ADR 0004 kept `zensical.toml` and `CONTRIBUTING.md` tracked, on the grounds that the template maintains the theme and extensions, and that projects append to CONTRIBUTING.md rather than rewrite it.
`.gitignore` was tracked by default.

Adopting the template in an existing project, catena ([#16](https://github.com/jmarshrossney/python-package-template/issues/16)), showed all three are rewritten, not appended to:

- **`zensical.toml`**: a real docs site replaces most of it.
  catena's has a nav of around sixty entries, a `custom_dir`, extra CSS and JavaScript, `pymdownx.snippets`, `markdown_exec` fences, the mkdocs-typer2 extension, more `exclude_docs` entries and other theme features.
  TOML has no include, so there is nowhere to put the project's part apart from the template's.
- **`CONTRIBUTING.md`**: its release section describes the template's single `just release`.
  A project with another release flow (catena tags with `just tag` behind a `stable-deps` gate) rewrites that section.
- **`.gitignore`**: every project adds its own entries (data files, generated outputs, `.envrc`), and git has no include for it either.

Each would then conflict on nearly every `copier update`, and the template's side of the conflict is rarely the one kept, which is the situation ADR 0004 made starters for.

## Decision

1. **`zensical.toml`, `CONTRIBUTING.md` and `.gitignore` are starters**: written by `copy`, excluded on `update`, by the same `_exclude` mechanism as ADR 0004.
2. **The starters are now** `README.md`, `AGENTS.md`, `CONTRIBUTING.md`, `.gitignore`, `zensical.toml`, `docs/index.md`, `docs/api.md`, `src/<package>/__init__.py`, `tests/test_init.py` and the example notebook.
   `cli.py` and `test_cli.py` left the list when the `with_cli` question was dropped.
3. **Still tracked**: the build, lint and test configuration in `pyproject.toml`, `.pre-commit-config.yaml`, the justfile, and the workflows.
   Projects extend those through the places the template leaves for them (`<repo_name>.just`, `.github/actions/setup`, their own workflow files) rather than by rewriting them.

## Consequences

- Improvements to the theme, the markdown extensions, the ignore list or the contributor guide reach new projects only.
  An existing project that wants one copies it from a fresh render by hand, as for the other starters.
- The generated CONTRIBUTING.md and AGENTS.md describe the recipes as they were at `copy`; a recipe added later is announced in the template's release notes, not in the project's files.
- `pyproject.toml` still merges noisily, since every project replaces its dependencies.
  It stays tracked because the parts the template maintains there (the `uv_build` range, ruff rules, `exclude-newer`) are the ones most worth delivering.

## Rejected

- **Splitting `zensical.toml`** into a tracked theme file and a starter nav: Zensical 0.0.52 reads `zensical.toml` as a single file.
  Only its `mkdocs.yml` loader follows `INHERIT`, which its source calls a stopgap until composable configuration arrives.
  Revisit when it does.
- **Moving CONTRIBUTING.md's release section into its own starter file**: a contributor guide split across files for the template's convenience is worse for the readers it is written for.
- **A marked project section at the end of `.gitignore`**: a three-way merge still conflicts when the template changes lines next to it, and nothing enforces the marker.
