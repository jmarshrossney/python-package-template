# ADR 0007: Notebook exports mirror their path under `docs/`, unless the notebook names its page

| | |
|---|---|
| **Status** | Superseded by [ADR 0010](0010-notebooks-declare-their-docs-page-in-their-script-metadata.md); it superseded decision 4 of [ADR 0006](0006-notebooks-are-found-by-content.md) |
| **Date** | 2026-12-05 |

## Context

ADR 0006 wrote `<path>.py` to `docs/notebooks/<path>.md`, less any leading `notebooks/`.
catena ([#20](https://github.com/jmarshrossney/python-package-template/issues/20)) keeps its worked examples at `recipes/<name>/demo.py` and had published them as `docs/recipes/<name>.md`, beside a hand-written `docs/recipes/index.md`.
Adopting the template moved both pages under `docs/notebooks/recipes/`, broke six links, one of them inside a notebook, and changed the published URLs.
The only way to keep them was to edit `docs-notebooks` in the generated justfile, which `copier update` then conflicts with.

Where a notebook appears in the docs is a decision about the docs, not about where its source lives, so the notebook has to be able to say so.

## Decision

1. **`<path>.py` is exported to `docs/<path>.md`.**
   Nothing is stripped or added, so `notebooks/example.py` still becomes `docs/notebooks/example.md`, and `recipes/a/demo.py` becomes `docs/recipes/a/demo.md`.
2. **A notebook can name its page** with a line in its header, conventionally below the `# ruff: noqa:` line: `# docs: recipes/pipeline-101.md`, relative to `docs/`.
   Only lines above `import marimo` are read.
3. **`docs-notebooks` refuses** a declared path that is absolute, contains `..` or does not end in `.md`; two notebooks exporting to one file; and an export onto a file git tracks, which is hand-written.
   It works out every notebook's target before exporting any, so a collision is found even when exporting one notebook.
4. **It warns, without failing, when an export is not gitignored.**
   `.gitignore` is a starter ([ADR 0004](0004-starter-files-are-written-once.md)) that ignores `docs/notebooks/` only; a project exporting elsewhere adds its own lines.

## Reasons

- Mirroring the whole path is the simplest rule that cannot collide, and keeps the default example where it was.
- A comment line, like the `# ruff: noqa:` line, is found by content and travels with the notebook.
  A `[tool]` table in the script metadata would also work, but would put a docs concern in a block whose readers are installers.
- The line survives marimo rewriting the file, tested with marimo 0.26.0 through `marimo check --fix` (`check-canonical` in `template-check`) and through a parse-and-regenerate with marimo's converter.
- A root-level notebook called `index.py` would otherwise silently replace the landing page.

## Consequences

- A notebook outside `notebooks/` now exports outside `docs/notebooks/`, and so is not ignored until the project adds a line to `.gitignore`; the warning says so.
- A project that adopted v0.5.0 with notebooks outside `notebooks/` sees their pages move from `docs/notebooks/<path>.md` to `docs/<path>.md`, or to wherever it declares.
- Links between a notebook's page and other pages are relative to where the page lands, so a notebook that links elsewhere in the docs should declare its page rather than rely on the mirror.

## Rejected

- **A mapping in `zensical.toml` or `pyproject.toml`**: a tracked file the template also writes, and one more place to keep in step with the notebooks.
- **Keeping `docs/notebooks/` as the only destination** (ADR 0006): forces the project to change its URLs or its copy of the recipe.
