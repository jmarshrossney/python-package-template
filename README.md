# python-package-template

A [Copier](https://copier.readthedocs.io/) template for Python packages.

Its CI generates a project from this template and runs that project's full suite.

> [!NOTE]
> This template is primarily for my own personal use.
> I've made it public so feel free to use it, fork it, adapt it etc, but I'm not really interested in taking contributions.

## Usage

Clone the template with

```sh
uvx copier copy gh:jmarshrossney/python-package-template my-project
```

Then `cd` into `my-project` and run

```sh
git init
uv sync
uv run just
```

Finally, unless you answered no to `with_docs`, enable Pages under **Settings → Pages → Source: GitHub Actions**.
With `release` set to `pypi` or `github`, docs deploy when a release is published, from the release's tag, which the `github-pages` environment rejects by default.
Allow tags too:

```sh
gh api -X POST repos/<owner>/<repo>/environments/github-pages/deployment-branch-policies \
  -f name='v*' -f type=tag
```

### Licensing

The template generates an MIT by default.
If this isn't what you want, pass `--data with_license=false` and add your own; [choosealicense.com](https://choosealicense.com/) is a reasonable starting point.

With `with_license=false` no `LICENSE` is written and the `license` field is set to `LicenseRef-TODO-CHOOSE-A-LICENSE`. 

### Questions

| Question | Default | Notes |
|---|---|---|
| `project_name` | — | Distribution name, e.g. `my-package` |
| `package_name` | derived from `project_name` | Import name; must be a valid identifier |
| `repo_name` | `project_name` | GitHub repository name, for the repository and Pages URLs |
| `project_description` | — | One line |
| `github_owner` | — | User or organisation |
| `author_name` | — | |
| `author_email` | — | |
| `copyright_holder` | `author_name` | LICENSE and docs footer |
| `docstring_style` | `google` | `google` or `numpy`, for ruff's pydocstyle convention, mkdocstrings and the desphinx hook |
| `kind` | `software` | `research`: shared code for notebooks and scripts, never released. Sets the defaults below, drops CONTRIBUTING.md and the 90% coverage gate, and tests one Python in CI |
| `with_license` | `true` for software | An MIT LICENSE. False leaves a loud placeholder instead |
| `release` | `pypi` | Software only. `pypi`: `just release` and a PyPI publishing workflow. `github`: `just release` only; users install a tag. `none`: no release process; docs deploy from `main` |
| `with_docs` | `true` | A Zensical site with an API reference, deployed to GitHub Pages. Answer no when another tool, such as a Quarto site, owns Pages |
| `with_maths` | `true` for research | KaTeX in the docs |
| `with_marimo` | `true` for research | marimo notebooks anywhere outside `src/`, `tests/` and `docs/` (`notebooks/` by default), found by their `app = marimo.App(`, linted, and, with docs, run and exported into them by the docs build. Non-marimo notebooks are out of scope: answer no and set them up by hand |

Answer non-interactively by passing any of them with `--data`:

```sh
uvx copier copy \
  --data project_name=my-package \
  --data author_name="Your Name" \
  --data author_email=you@example.com \
  gh:jmarshrossney/python-package-template my-project
```

If you use copier templates often you can store these in `~/.config/copier/settings.yml`, which prefills questions of the same name for every template you use:

```yaml
defaults:
  author_name: Your Name
  author_email: you@example.com
  github_owner: your-github-username
```

### Updating an existing project

Generated projects keep a `.copier-answers.yml`, which records the answers and the template version.
To pull in later template changes:

```sh
copier update
```

Run it interactively when the template has added questions, so you are asked them.
Copier gives a default no way to tell an update from a fresh copy, so `--defaults` answers a new question as for a new project.
For a project made before `with_docs`, `with_maths` and `with_marimo` existed, that means a software project loses its notebook recipes, notebook CI and KaTeX unless you pass `--data with_marimo=true --data with_maths=true`.

Starter files are written by `copier copy` and never touched by `copier update`, so each project can rewrite or delete them: `README.md`, `AGENTS.md`, `CONTRIBUTING.md`, `CHANGELOG.md`, `.gitignore`, `zensical.toml`, `justfile`, `docs/index.md`, `docs/api.md`, the package's `__init__.py` and its test, and the example notebook.
Changes to a starter reach new projects only; see [ADR 0004](docs/adr/0004-starter-files-are-written-once.md), [ADR 0005](docs/adr/0005-config-that-projects-rewrite-is-a-starter.md) and [ADR 0012](docs/adr/0012-the-justfile-is-a-starter.md).
A project made before v0.8.0 has no `CHANGELOG.md`; `just changelog` creates one.

The generated `justfile` is a starter that imports `template.just`, where the recipes the template maintains live.
A project adds its recipes to `justfile`, replaces a template recipe by defining one of the same name there, and adds a step before `docs` or `release` by redefining the `pre-docs` or `pre-release` hook.

## What's in the generated project

| Tool | Role | Config |
|---|---|---|
| [uv](https://docs.astral.sh/uv/) | Packaging, environments, locking, publishing | `pyproject.toml`, `uv.lock` |
| [just](https://just.systems/) | Task runner | `justfile`, `template.just` |
| [ruff](https://docs.astral.sh/ruff/) | Format + lint | `[tool.ruff]` |
| [pyright](https://github.com/microsoft/pyright) | Static type checking | `[tool.pyright]` |
| [pytest](https://pytest.org/) | Tests, coverage | `[tool.pytest]` |
| [zensical](https://zensical.org/) | Documentation site (`with_docs`) | `zensical.toml` |
| [mkdocstrings](https://mkdocstrings.github.io/) | API reference from docstrings (`with_docs`) | `zensical.toml` |
| [marimo](https://marimo.io/) + [marimo-md-export](https://github.com/jmarshrossney/marimo-md-export) | Notebooks with inline script metadata, run against the working tree and exported into the docs | `notebooks/`, by default |
| [pre-commit](https://pre-commit.com/) | uv-lock, ruff, pyright, [desphinx](https://github.com/jmarshrossney/desphinx) on commit | `.pre-commit-config.yaml` |
| GitHub Actions | CI, Pages deploy, PyPI publish, the changelog check | `.github/workflows/` |


