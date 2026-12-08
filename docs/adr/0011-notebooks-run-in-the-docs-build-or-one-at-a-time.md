# ADR 0011: Notebooks run in the docs build, or one at a time

| | |
|---|---|
| **Status** | Accepted; supersedes `check-notebooks` in [ADR 0003](0003-notebooks-declare-their-own-environment.md) decision 3 |
| **Date** | 2026-12-06 |
| **Discussion** | [#27](https://github.com/jmarshrossney/python-package-template/issues/27), [#28](https://github.com/jmarshrossney/python-package-template/pull/28) |

## Context

`check-notebooks` ran every notebook as a script, in `just` and across CI's Python matrix, and was the only execution gate: marimo-md-export printed an error but exited 0 when a cell raised.
A notebook that raises on purpose, to show what error output looks like on its docs page, could therefore never pass it.
marimo-md-export's own example is such a notebook, which blocked adopting the template there.

marimo-md-export 0.11.0rc2 ([marimo-md-export#53](https://github.com/jmarshrossney/marimo-md-export/pull/53)) fails the export when a cell raises, unless the cell is marked `# @raises`, or `# @raises ExceptionType`; a marked cell that does not raise fails it too.
`python notebook.py` knows nothing of the marker.

Notebooks are not all alike.
In a software project they are mostly docs pages, and cheap.
In a research project they are often analyses without a page, expensive to run, and run when their author chooses, not on every push.

## Decision

1. **A notebook with a page is run by `docs-notebooks`**, which the docs workflow runs on every pull request and release.
   That export is the execution gate, and the only one, for those notebooks.
2. **There is no recipe that runs every notebook.**
   `check-notebooks` is removed, from `just` and from CI's `test` job.
3. **`run-notebook <path>` runs one notebook as a script**, in the environment its metadata declares, against the working tree, as `check-notebooks <path>` did.
4. **`dev/notebooks.py` requires `marimo-md-export>=0.11.0rc2`** when exporting, and exempts it from the `exclude-newer` cutoff of [ADR 0001](0001-dependency-floors-cutoff-and-canary.md).
   The floor names the pre-release so that uv may pick it.
   Since 0.11.0 the floor is `>=0.11.0`: a floor naming a pre-release lets uv pick any later pre-release too.
5. **A project's own package is dropped from the extra packages a notebook's environment is given**, as it already is from the notebook's metadata, since the working tree provides it.
   This matters only to marimo-md-export, whose working tree would otherwise compete with the floor.

## Reasons

- A notebook with a page is checked by building its page, which is how a reader meets it, and the marker that says which errors are expected sits on the cell that raises.
- A notebook without a page has no reader but its author, who knows when it is worth the time to run.
  Running every one on every push would make CI as slow as the slowest analysis.
- marimo-md-export is maintained alongside the template, so a broken release is fixed at its source.
  The cutoff exists to protect projects from strangers' same-day releases; for this package it would only delay a release the template depends on by a week.

## Alternatives

| Alternative | Why not |
|---|---|
| `check-notebooks` skips notebooks with a page, and runs the rest as scripts | Keeps running expensive notebooks on every push; and in a project where every notebook has a page, `check-notebooks` runs nothing anyway |
| Run every notebook through marimo-md-export, writing pages for those with one | Makes marimo-md-export the runner for notebooks that are never exported, never exercises script mode, and loses the error for an exported notebook that forgot its page |
| Notebook-wide `allow-errors`, as in marimo-md-export 0.11.0rc1 | An accidental failure in a notebook that set it still published its traceback |

## Consequences

- Notebooks with a page run on one Python, in the docs job, not across the test matrix; `just` runs none, so run `just docs-notebooks` before `just docs` to check them locally.
- A notebook without a page is never run automatically, in a project with docs or without; nothing catches it breaking until someone runs it.
  `docs-notebooks` with no paths exports only the notebooks with a page and names the rest; given a notebook without one, it fails ([#35](https://github.com/jmarshrossney/python-package-template/issues/35)).
- After `copier update`, `just check-notebooks` no longer exists: a project's own AGENTS.md and CONTRIBUTING.md, which the update does not touch, may still name it.
  A notebook with a page that raises fails `docs-notebooks` where it passed before, until its cell is fixed or marked.
- A same-day marimo-md-export release reaches every project's docs build without the week's delay, including a broken one.
