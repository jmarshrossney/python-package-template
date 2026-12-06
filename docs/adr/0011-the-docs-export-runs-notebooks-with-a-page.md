# ADR 0011: The docs export runs notebooks with a page

| | |
|---|---|
| **Status** | Accepted |
| **Date** | 2026-12-06 |
| **Discussion** | [#27](https://github.com/jmarshrossney/python-package-template/issues/27) |

## Context

`check-notebooks` runs every notebook as a script, across CI's Python matrix, and was the only execution gate: marimo-md-export printed an error but exited 0 when a cell raised.
A notebook that raises on purpose, to show what error output looks like on its docs page, could therefore never pass `check-notebooks`.
marimo-md-export's own example is such a notebook, which blocked adopting the template there.

marimo-md-export 0.11.0 ([marimo-md-export#47](https://github.com/jmarshrossney/marimo-md-export/issues/47)) exits non-zero when a cell raises, unless the notebook sets `allow-errors = true` under `[tool.marimo-md-export]` in its script metadata.
So the export can be the gate for the notebooks it exports, with the opt-out declared in the notebook itself.

## Decision

1. **In a project with docs, `check-notebooks` skips every notebook that declares `output`**, given on the command line or not, and says so on stderr.
   `docs-notebooks` runs those, and fails if a cell raises, unless the notebook sets `allow-errors`.
   Without docs, nothing exports a notebook, so `check-notebooks` runs them all, as before.
2. **`dev/notebooks.py` requires `marimo-md-export>=0.11.0rc1`**, the first release that fails on a raising cell, and exempts marimo-md-export from the `exclude-newer` cutoff of [ADR 0001](0001-dependency-floors-cutoff-and-canary.md) when exporting.
   The floor names the pre-release so that uv may pick it.
3. **A project's own package is dropped from the extra packages a notebook's environment is given**, as it already is from the notebook's metadata, since the working tree provides it.
   This matters only to marimo-md-export, whose working tree would otherwise compete with the floor.

## Reasons

- The notebook declares both its page and whether its errors are expected, in one table, read by the tool that writes the page.
  `check-notebooks` would need a second, template-only marker to express the same thing.
- Exported notebooks then run once in CI rather than twice.
- marimo-md-export is maintained alongside the template, so a broken release is fixed at its source.
  The cutoff exists to protect projects from strangers' same-day releases; for this package it would only delay a release the template depends on by a week.

## Consequences

- Notebooks with a page run only in the docs job, on one Python, not across the test matrix.
- In a project where every notebook has a page, `check-notebooks` runs nothing, and `just` executes no notebook; `just docs-notebooks` does.
- A same-day marimo-md-export release reaches every project's docs build without the week's delay, including a broken one.
- After `copier update`, a notebook with a page that raises fails `docs-notebooks` where it passed before, until its cell is fixed or it sets `allow-errors`.
