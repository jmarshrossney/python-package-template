# ADR 0010: Notebooks declare their docs page in their script metadata

| | |
|---|---|
| **Status** | Accepted; supersedes [ADR 0007](0007-notebook-exports-mirror-their-path-under-docs.md) |
| **Date** | 2026-12-05 |

## Context

ADR 0007 exported `<path>.py` to `docs/<path>.md`, unless a `# docs: <page>.md` comment line named another page.
It rejected a `[tool]` table in the script metadata because that block's readers were installers.

marimo-md-export now reads its own table there ([marimo-md-export#44](https://github.com/jmarshrossney/marimo-md-export/issues/44)): `output` under `[tool.marimo-md-export]` is where the page goes, resolved against the working directory, and an output path on the command line takes precedence.
So the table has a reader that is not the template, and a notebook can be exported with `marimo-md-export <notebook>` by any build, not only `just docs-notebooks`.
Keeping the comment line as well would leave two declarations of one path, in two syntaxes.

## Decision

1. **Every notebook `docs-notebooks` exports declares `output`** under `[tool.marimo-md-export]` in its script metadata.
   There is no mirrored fallback: a notebook without one fails, with an error giving the key and the path the mirror would have used.
   Only the notebooks being exported must declare one; collisions are checked among every notebook that does, so exporting one notebook never fails on another's missing page.
2. **`output` is a path from the project root, under `docs/`, ending in `.md`, without `..`**, as marimo-md-export resolves it against the working directory and the recipes run from the root.
3. **`just new-notebook <path>` writes `output = "docs/<path>.md"`** when the project has docs, and the example notebook declares `docs/notebooks/example.md`, so new notebooks still land where the mirror put them until someone moves them.
4. **`dev/notebooks.py` reads `output` itself and passes it to marimo-md-export explicitly.**
   It needs every declared target before exporting any, for the collision and tracked-file checks that ADR 0007 introduced and which are kept, and passing the path means any marimo-md-export version exports to the same place.
5. The gitignore warning of ADR 0007 is kept unchanged.

## Reasons

- One declaration, read by the tool that writes the page, rather than a template convention that only the template's recipe understands.
- Requiring the declaration removes the case where a page moves because its notebook did, which is what moved catena's published URLs ([#20](https://github.com/jmarshrossney/python-package-template/issues/20)).
- The table survives marimo rewriting the file, tested through `marimo check --fix` (`check-canonical` in `template-check`).

## Consequences

- After `copier update`, `just docs-notebooks` fails in a project until every notebook declares `output`.
  The error gives the line that keeps the page where ADR 0007 put it.
  A `# docs:` line is no longer read, so a notebook that had one gets the same error, whose suggested path is the mirrored one rather than its old page; its owner has to carry the old path over by hand.
- A page's location is visible in the notebook, next to its dependencies, and changes in the same diff as anything else about the notebook.

## Rejected

- **Falling back to the mirrored path**: with the command line taking precedence in marimo-md-export, the template would have to parse the table to decide whether to pass a path, which is what decision 4 does anyway, but it would keep a second rule for where pages go.
- **Calling `marimo-md-export <notebook>` with no path**: equivalent once a release reads `output`, but the template would then depend on that release while gaining nothing, since it has already read the path for its checks.
