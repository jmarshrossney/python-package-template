# ADR 0006: Notebooks are found by content, and named by path

| | |
|---|---|
| **Status** | Accepted; amends decision 1 of [ADR 0003](0003-notebooks-declare-their-own-environment.md) |
| **Date** | 2026-12-04 |

## Context

The recipes found notebooks by the glob `notebooks/*/notebook.py`, named them by directory (`just edit example`), and ran `marimo check` over the whole of `notebooks/`.
catena ([#16](https://github.com/jmarshrossney/python-package-template/issues/16)) keeps each worked example as a directory holding the notebook, `demo.py`, beside the modules it imports.
`marimo check --strict` fails on every `.py` file in its arguments that is not a notebook, so those helpers failed lint, and the notebook's name did not match the glob.

## Decision

1. **A notebook is any `.py` file under `notebooks/` with a line starting `app = marimo.App(`.**
   The private recipe `_notebook-paths` finds them with `grep`, and every recipe that lints, runs, exports or pins notebooks takes its list from there, so `marimo check` is given notebooks only.
2. **Recipes take notebook paths** (`just edit notebooks/example.py`), which the shell completes, and refuse a path that is not a notebook.
3. **Exports mirror the tree**: `notebooks/<path>.py` is written to `docs/notebooks/<path>.md`.
4. **The example notebook is `notebooks/example.py`**, so its export stays at `docs/notebooks/example.md`.

## Reasons

- marimo writes `app = marimo.App(...)` at the start of a line in every notebook it saves, and a helper module has no reason to.
- A path is unambiguous for any layout, where a name would need a rule for two notebooks in one directory or a notebook at the top of `notebooks/`.
- A mirrored export cannot collide, and its location follows from the source without a rule to learn.

## Consequences

- `notebooks/` is still the one directory, because the `notebooks/**` per-file-ignores in `pyproject.toml`, the exports and `.gitignore` depend on it.
  A project that wants `recipes/` renames it, or changes those itself.
- Helper modules under `notebooks/` get the notebooks' per-file-ignores, and are not type-checked, since pyright covers `src/` and `tests/`.
- A notebook exported from a subdirectory lands in a subdirectory of `docs/notebooks/`, and the project's nav names it there.
- Existing projects keep `notebooks/example/notebook.py`: it is a starter, and the recipes find it by content like any other.
