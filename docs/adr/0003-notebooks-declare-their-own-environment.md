# ADR 0003: Notebooks declare their own environment, and recipes swap in the working tree

| | |
|---|---|
| **Status** | Accepted; decision 1 amended by [ADR 0006](0006-notebooks-are-found-by-content.md); decision 3 amended in v0.5.1; `_notebook-env` is now `dev/notebooks.py run` ([ADR 0009](0009-notebook-tooling-lives-in-a-script.md)) |
| **Date** | 2026-12-03 |

Results below were measured with uv 0.13.7, marimo 0.26.0 and marimo-md-export 0.10.1.

## Context

Generated notebooks used to run in the project environment, with their extra dependencies in an `examples` dependency group.
A notebook downloaded from the repository then could not run on its own: it needed a checkout, a `uv sync`, and the group.

Two readers want different things from a notebook's dependencies:

- someone who downloads it, or opens it in molab, wants the package as published;
- the developer, CI and the docs build want the package as it is in the working tree.

## Decision

1. **Each notebook lives at `notebooks/<name>/notebook.py` and starts with PEP 723 inline script metadata.**
   It is the notebook's only dependency list; there is no dependency group for notebooks.
2. **The metadata names the package as a reader can install it, never by path:**

   | `release` | Metadata names the package as |
   |---|---|
   | pypi | `<name>>=X.Y` |
   | github | `<name> @ git+https://github.com/<owner>/<name>@vX.Y.Z`; `just pin-notebooks` moves the tag each release, and `just release` refuses until it has |
   | none | `<name> @ git+https://github.com/<owner>/<name>`, tracking `main` as the docs do |

3. **Every recipe that runs a notebook (`check-notebooks`, `edit`, `docs-notebooks`) uses the private `_notebook-env`.**
   It reads the metadata, drops the package itself, and runs `uv run --isolated --no-project --with-requirements <rest> --with-editable ".[<extras>]"`, so the notebook gets everything it declares, plus the working tree with whatever extras the metadata asked of the package, and nothing else.
   Until v0.5.1 it lacked `--isolated`, and inside the repository `uv run --no-project` builds on the project's `.venv`, so a notebook could import every dev dependency and the metadata was not in fact tested; nor were extras carried over ([#20](https://github.com/jmarshrossney/python-package-template/issues/20)).

## Reasons

### The metadata is tested, because CI builds the environment from it

Running a notebook in the project environment ignores its metadata entirely.
A dependency missing from the metadata then passes every check and fails only for a reader.
Built from the metadata, the notebook fails in CI instead.

### The package is dropped from the requirements, not overridden

`uv run --with-editable . notebook.py` in script mode does layer the working tree over the metadata's environment, even over an older exact pin.
But it still resolves the package as the metadata names it first, and that fails whenever the published copy is not reachable:

- before the first release, when the name is not on PyPI or the tag does not exist;
- in CI for a private repository, where a git URL needs credentials;
- for `release: github`, between `just pin-notebooks` and the tag being pushed.

Resolving the metadata together with the working tree (`--with-requirements notebook.py --with-editable .`) fails differently: an exact pin conflicts with a newer local version, and a git URL conflicts with the local path (`Requirements contain conflicting URLs for package`).
Dropping the package from the requirements avoids all of these, and leaves the metadata free to use a floor, a pin or a URL.
`uv export --script <path> --no-emit-package <name>` would also drop it, but it resolves the package first, so it fails in the same cases.

### marimo-md-export needs no change

It calls whichever `marimo` is on `PATH`, with `--no-sandbox` by default, so launched inside `_notebook-env` it renders the working tree.
Its `--sandbox` flag renders the metadata's copy instead, which is the reader's view.

## Consequences

- A published `release: pypi` floor can go stale unnoticed: the working tree always satisfies the notebook, so only a reader running a downloaded copy after a release finds out.
  Since v0.8.0 ([#12](https://github.com/jmarshrossney/python-package-template/issues/12)) `just pin-notebooks` raises the floor to each release's major.minor, as it moves the tag for `release: github`, and `just release` refuses a notebook whose floor is lower.
- `[tool.uv.sources]` inside a notebook's metadata is carried over as direct-URL requirements, except the package's own; index and workspace sources, and lists of sources, are refused ([#30](https://github.com/jmarshrossney/python-package-template/issues/30)).
  Until then sources were dropped, so a dependency not on PyPI could not resolve.
- molab cannot install from git, so only `release: pypi` notebooks open there.

## Rejected

- **A path source in the metadata** (`<name> = { path = "../..", editable = true }`): correct locally, but a downloaded copy points nowhere, so every export would need the metadata rewritten.
- **The project environment plus a dependency group**: the metadata is never exercised, and the two lists drift.
