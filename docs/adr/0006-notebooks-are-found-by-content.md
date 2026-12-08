# ADR 0006: Notebooks are found by content, anywhere, and exempt themselves from ruff

| | |
|---|---|
| **Status** | Accepted; amends decision 1 of [ADR 0003](0003-notebooks-declare-their-own-environment.md); decision 4 superseded by [ADR 0007](0007-notebook-exports-mirror-their-path-under-docs.md), in turn by [ADR 0010](0010-notebooks-declare-their-docs-page-in-their-script-metadata.md); `_notebook-paths` is now `dev/notebooks.py paths` ([ADR 0009](0009-notebook-tooling-lives-in-a-script.md)) |
| **Date** | 2026-12-05 |

## Context

The recipes found notebooks by the glob `notebooks/*/notebook.py`, named them by directory (`just edit example`), and ran `marimo check` over the whole of `notebooks/`.
Ruff's exemptions for notebooks were a `notebooks/**` per-file-ignore in `pyproject.toml`.

catena ([#16](https://github.com/jmarshrossney/python-package-template/issues/16)) keeps each worked example as a directory under `recipes/`, holding the notebook, `demo.py`, beside the modules it imports.
`marimo check --strict` fails on every `.py` file in its arguments that is not a notebook, so those helpers failed lint, the notebook's name did not match the glob, and the directory was not `notebooks/`.
No one directory name suits every project: `analysis/` for research, `examples/` for software, `recipes/` for catena.
`scripts/` is the wrong home, since it conventionally holds repository tooling, often shell scripts.

## Decision

1. **A notebook is any `.py` file outside `src/`, `tests/` and `docs/` with a line starting `app = marimo.App(`.**
   The private recipe `_notebook-paths` takes its candidates from `git ls-files` (tracked and untracked, less ignored files), or from `find` before `git init`, and keeps those with that line.
   Every recipe that lints, runs, exports or pins notebooks takes its list from there, so `marimo check` is given notebooks only.
   `notebooks/` is the default home and where the example lives, not a requirement.
2. **Each notebook exempts itself from ruff** with a file-level comment below its script metadata:
   `# ruff: noqa: B018, E501, F841, RUF001, RUF003, RUF100`.
   `pyproject.toml` has no notebook per-file-ignores; its comment explains each code.
3. **Recipes take notebook paths** (`just edit notebooks/example.py`), which the shell completes, and refuse a path that is not a notebook.
4. **Exports mirror the path**: `<path>.py` is written to `docs/notebooks/<path>.md`, less any leading `notebooks/`, so `notebooks/example.py` becomes `docs/notebooks/example.md` and `recipes/a/demo.py` becomes `docs/notebooks/recipes/a/demo.md`.

## Reasons

- marimo writes `app = marimo.App(...)` at the start of a line in every notebook it saves, and a helper module has no reason to.
- Ruff selects rules by path, never by content, so any path pattern broad enough to cover notebooks in any directory would also exempt the helper modules beside them, which are ordinary imported code.
  A file-level comment exempts exactly the file it is in.
  It names `RUF100` too, or ruff would report the codes a notebook does not trigger yet as unused, and `ruff check --fix` would strip them.
- The comment survives marimo rewriting the file: tested with marimo 0.26.0 through `marimo check --fix` and through a parse-and-regenerate with marimo's converter.
  It is not the line-level `# noqa` that flip-flops between marimo and `ruff format`.
- Git supplies the candidates so that `.venv`, which holds marimo's own tutorial notebooks, and anything ignored are never searched.
- A path is unambiguous for any layout, and a mirrored export cannot collide.

## Consequences

- A notebook made outside the template lacks the comment, and fails ruff, loudly, usually on its first long `mo.md()` line, until it is added.
- Changing the set of exempt codes means editing every notebook; adding `PL` to ruff's `select` means adding `PLC0415` to each.
  `PLR1711` needed adding too until the marimo floor reached 0.26.0, whose `marimo check --fix` deletes the bare `return` ending a cell, as ruff does, instead of re-adding it.
- Exports always land under `docs/notebooks/`, so the generated Markdown stays in one ignored directory; a project wanting `docs/recipes/` changes the recipe in its own copy or the nav.
- Existing projects keep `notebooks/example/notebook.py`, which the recipes find by content like any other, but it lacks the comment and loses the old per-file-ignores on update, so it needs the comment added by hand.

## Rejected

- **A fixed directory** (`notebooks/`), or one shared with scripts: no name suits every project, and `scripts/` holds tooling.
- **Per-file-ignores on everything outside `src/`, `tests/` and `scripts/`** (`"!{src,tests,scripts}/**"`): works for any layout, but exempts helper modules too.
- **A hand-maintained list of notebook paths in `pyproject.toml`**: those lines would sit in a tracked file beside the template's own, where `copier update` conflicts, and each new notebook would need an entry.
