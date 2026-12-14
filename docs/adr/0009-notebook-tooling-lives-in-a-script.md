# ADR 0009: Notebook tooling lives in a script, not the justfile

| | |
|---|---|
| **Status** | Accepted; renames the private recipes named in [ADR 0003](0003-notebooks-declare-their-own-environment.md) and [ADR 0006](0006-notebooks-are-found-by-content.md); since [ADR 0014](0014-changelog-lines-come-from-pull-request-descriptions.md) `dev/` exists in every project, holding `changelog.py`, and `notebooks.py` only with `with_marimo` |
| **Date** | 2026-12-05 |

## Context

By v0.5 the generated justfile was 463 lines with every feature on, and about 220 of them found, created, ran, exported and pinned notebooks.
Two of those recipes, `_notebook-env` and `_notebook-pins`, were Python in a bash heredoc in a just recipe in a Jinja template, and the rest was bash that a Python reader had to parse as bash.
None of that code was linted or type-checked, in the template or in a generated project.

Plain just syntax could not absorb it.
Any just interpolation (`{{ path }}`, `if … =~ …`, `error()`) collides with Jinja in `justfile.jinja` and needs `{% raw %}`, which is why the recipes used `$1` throughout; and just has no arithmetic, loops or file reading.

## Decision

1. **The notebook logic is one Python script, `dev/notebooks.py`**, rendered only with `with_marimo`.
   Its subcommands are `paths`, `check`, `edit`, `run`, `new`, `export` and `pins`; `paths` replaces `_notebook-paths` and `run` replaces `_notebook-env`.
2. **Recipes call it as `uv run --quiet --script dev/notebooks.py`**, so `packaging` comes from its inline metadata rather than from the project environment, which the docs workflow does not fully sync.
3. **The script reads what it can from `pyproject.toml`** (name, version, `requires-python`), and the justfile passes it the rest as plain arguments (`--release`, `--repo`), so the script is not a Jinja template.
4. **It is template-owned, not a starter.**
   Like the justfile, `copier update` keeps it current, so a local edit conflicts.
5. **It is linted by ruff and type-checked by pyright** in every generated project: `pyproject.toml` adds `dev/` to pyright's `include`.
   Its `packaging` import resolves from `.venv` through marimo and pytest, both of which depend on it.
6. **The justfile keeps the rest in bash**, now as `[script]` recipes under `set script-interpreter := ["bash", "-euo", "pipefail"]` rather than shebangs.
   `bump`, `release`, `_on-pushed-main` and `release-test` drive CLIs, which is what bash is for.

## Reasons

- `dev/`, not `scripts/`: a research project's `scripts/` holds its own uv scripts, and the template's file would sit among them.
  `dev/` also matches the `dev` dependency group, the environment these recipes run in.
- One script, not one per recipe: the subcommands share notebook discovery, metadata parsing and the `pyproject.toml` reads.
- The file defines its new-notebook template indented and dedents it, so it has no line starting `app = marimo.App(` and is never taken for a notebook (ADR 0006).
- `[arg(…, pattern='\S+\.py')]` on the recipes that take notebook paths refuses whitespace and non-`.py` paths before any work, which the word-split lists in `lint` and `check-canonical` rely on.

## Consequences

- Every generated project with notebooks gains a `dev/` directory.
- The first notebook recipe on a machine resolves the script's environment, which needs network access once.
- `scripts/template-check.sh` calls the script directly to test the environment swap and the pins, and asserts that `paths` finds the expected notebooks, since an empty list makes `lint` and `check-notebooks` pass vacuously.

## Rejected

- **Plain just syntax**: needs `{% raw %}` at every interpolation, and still cannot express the logic.
- **Python embedded via `[script('python')]`**: removes the bash layer but stays unlinted and untyped.
- **An executable with a `uv run --script` shebang**, called as `dev/notebooks.py`: depends on Copier and git preserving the executable bit, and on a shebang `-S`, which not every `env` supports.
