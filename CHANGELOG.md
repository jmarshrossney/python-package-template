# Changelog

## 0.8.3

- Bump GitHub Actions to their latest majors (checkout v7, setup-uv v10, Pages actions v5), and explain after copying how to let release tags deploy the docs. ([#52](https://github.com/jmarshrossney/python-package-template/pull/52))

## 0.8.2

- `just changelog` and the changelog check now read pull request descriptions edited on GitHub, which GitHub stores with CRLF line endings. ([#50](https://github.com/jmarshrossney/python-package-template/pull/50))

## 0.8.1

- Correct mismatch in the template `CHANGELOG.md` vs `changelog.py` script, regarding the presence of a superfluous header. ([#49](https://github.com/jmarshrossney/python-package-template/pull/49))

## 0.8.0

- Breaking: Adds a CHANGELOG.md written by `just changelog` from each PR's `## Changelog` line, requires an `## AI use` section, drops most dev dependency floors, and checks notebook sources and PyPI floors. Existing projects follow this PR's upgrade steps. ([#48](https://github.com/jmarshrossney/python-package-template/pull/48))
