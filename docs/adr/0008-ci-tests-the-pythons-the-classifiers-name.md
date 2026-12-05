# ADR 0008: CI tests the Pythons the classifiers name

| | |
|---|---|
| **Status** | Accepted |
| **Date** | 2026-12-05 |

## Context

The generated `ci.yml` listed the Pythons to test, and `pyproject.toml` listed them again as classifiers.
v0.5.0 added 3.15 to both on its release date.
catena ([#20](https://github.com/jmarshrossney/python-package-template/issues/20)) cannot install on 3.15: zarr needs numcodecs, which had no 3.15 wheel and does not build from source.
Dropping 3.15 meant editing the tracked `ci.yml`, a local change that conflicts whenever the template touches that line.

## Decision

1. **A `pythons` job reads the `Programming Language :: Python :: 3.x` classifiers from `pyproject.toml`** and passes them as JSON to the `test` matrix via `fromJSON`.
   It fails if there are none, rather than running an empty matrix.
2. **The same job serves both kinds.**
   A research project's `pyproject.toml` lists only the 3.12 classifier, since research code runs on one interpreter, so it still tests one Python.
3. **The template adds a Python once numpy and the netCDF/zarr stack ship wheels for it**, not on its release date.
   It currently lists 3.12 to 3.14.

## Reasons

- A project changes the Pythons it supports in the file it owns and already edits, and the claim on PyPI and what CI tests cannot disagree.
- The job runs the system `python3` on a sparse checkout of `pyproject.toml`, so it needs no uv setup and takes seconds.
- `template-check` extracts the job's script from the rendered `ci.yml` and runs it, so the job is tested locally as written.

## Consequences

- A project that edited its matrix by hand gets one conflict in `ci.yml` on updating to v0.5.1, after which the matrix line no longer changes.
- Adding a classifier adds a CI job; that is the point.

## Rejected

- **A non-blocking job for the next Python** (`continue-on-error: true`): it shows red on every push, and nothing reads it.
- **Deriving the versions from `requires-python`**: it has no upper bound, so it cannot say which Pythons exist yet.
