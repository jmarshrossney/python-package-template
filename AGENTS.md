# AGENTS.md

`python-package-template` is a [Copier](https://copier.readthedocs.io/) template.
The generated project lives under `template/`; there is no package to lint or test at the repository root.

## Templating Rules

- Only add `.jinja` to files that contain Jinja substitutions.
- Files containing GitHub Actions `${{ }}` must remain unsuffixed so Copier does not parse them.
  If such a file needs substitution, wrap every Actions expression in `{% raw %}…{% endraw %}`.
- Watch for accidental `{{` in suffixed files, especially LaTeX in Markdown.
- For feature-dependent files, put the condition in the filename so an empty rendered name omits the file.
  Prefer this to `_exclude`.
- Starter files, which each project rewrites or deletes (README, AGENTS.md, CONTRIBUTING.md, CHANGELOG.md, `.gitignore`, `zensical.toml`, the justfile, the docs landing page, the placeholders), are written by `copy` and never by `update`: they are the operation-conditioned entries in `_exclude` in `copier.yml`.
  Changes to them reach new projects only. See [ADR 0004](docs/adr/0004-starter-files-are-written-once.md), [ADR 0005](docs/adr/0005-config-that-projects-rewrite-is-a-starter.md), [ADR 0012](docs/adr/0012-the-justfile-is-a-starter.md) and [ADR 0014](docs/adr/0014-changelog-lines-come-from-pull-request-descriptions.md) before adding or removing one.

## Verification

```sh
just template-check           # full: kind=software, release=pypi, every feature on
just template-check github    # as full, release=github
just template-check minimal   # kind=software, release=none, every feature off
just template-check research  # kind=research, everything else from its defaults
just template-check-all       # all four
```

The `render` job in `.github/workflows/test-template.yml` runs the same script, `scripts/template-check.sh`, so the local check and CI cannot drift apart.
It renders to `rendered/<variant>/` at the repository root, gitignored and replaced on each run so the result can be browsed, including the built docs in `site/`, and asserts the profile's files with `scripts/assert-profile.sh`, which also fails if the generated `AGENTS.md`, `README.md` or `CONTRIBUTING.md` mentions a `just` recipe the rendered justfile lacks.
The profiles are named combinations, not the full product of the questions; add one when a combination changes which files exist.

By hand, if you need to poke at the result:

```sh
uvx copier copy --defaults --vcs-ref=HEAD \
  --data project_name=demo-pkg \
  --data project_description="Does a thing." \
  --data github_owner=someone-else \
  --data author_name="Ada Lovelace" \
  --data author_email=ada@example.com \
  . rendered/manual
cd rendered/manual && uv sync --group dev && uv run just
```

`--vcs-ref=HEAD` is essential: without it Copier renders the latest tag, so you silently test the last release instead of your work.
It is also what makes Copier pick up uncommitted changes, hence the dirty-state warning, which is expected.
Everything under `rendered/` is gitignored.
Render from `.` rather than an absolute path: Copier records the source in `.copier-answers.yml`, and an absolute path containing the owner's name trips CI's leak check.
Test all three `release` values; `just template-check-all` pairs them with the feature flags as CI does.
Every conditional feature must be conditional in `AGENTS.md.jinja`, `README.md.jinja`, `CONTRIBUTING.md` and `_message_after_copy` too, or generated guidance goes stale silently.
CI also checks that rendered output contains no Jinja delimiters or `python_package_template`.

### Testing `copier update`

Needed when a change touches questions, answers or `_exclude`, since `copier update` is how existing projects receive it.
CI's `update` job runs it from the latest tag and from v0.3.1, with every flag on.

```sh
just template-update-check                        # latest tag, default answers
just template-update-check --data release=github  # old answers whose handling changed
OLD_TAG=v0.3.1 just template-update-check         # from an older tag
```

It renders the latest tag, edits every starter file and deletes one, and updates it to the working tree.
It fails if the update touched a starter, or left any other file different from a fresh render, then prints the diff, including `.copier-answers.yml`.
The second check only sees files the template added or changed since the old tag, so after changing `_exclude`, run it from an older tag too.
The scratch project is kept for inspection; `scripts/template-update-check.sh` explains each step.

## Dependency Maintenance

There is no dependency bot, deliberately; see [ADR 0001](docs/adr/0001-dependency-floors-cutoff-and-canary.md).
`[dependency-groups]` names packages bare, with a floor only where a file the template maintains needs a feature, and a comment saying which; see [ADR 0015](docs/adr/0015-floors-only-where-a-maintained-file-needs-a-feature.md).
Never raise a floor above the version that existed a week ago.

What does go stale is short, and none of it is weekly:

| Thing | Where | Cadence |
|---|---|---|
| `uv_build` range | `template/pyproject.toml.jinja` `[build-system]` | per uv minor |
| `rev:` pins | `template/.pre-commit-config.yaml.jinja` | per release of uv, ruff, pyright, desphinx |
| Action versions | root and `template/.github/workflows/` | per major |
| `requires-python`, classifiers, `.python-version` | `template/pyproject.toml.jinja`, `template/.python-version`, the matrix in `.github/workflows/test-template.yml` (generated CI follows the classifiers) | when numpy and the netCDF/zarr stack ship wheels for a new Python, not on its release date |

### Version bump

```sh
just bump              # updates the revs, re-pins uv, verifies the full and minimal variants
git commit -am "Bump pinned tool versions"
just changelog X.Y.Z   # on main, after the last merge; then commit CHANGELOG.md
just release X.Y.Z     # tags, pushes and creates the GitHub release; nothing reaches users until this runs
```

To be done by the user only!

The `uv_build` range is always the whole minor of the uv-pre-commit rev, `>=X.Y.0,<X.(Y+1).0`; `scripts/uv_pins.py` and the generated `just bump` in `template/template.just.jinja` must agree.
See [ADR 0002](docs/adr/0002-uv-build-range-follows-installed-uv.md).

## Releasing

Copier resolves `gh:` shorthand to the latest PEP 440 git tag, not the default branch.
Template changes are invisible to users until a new tag exists.

The template version is unrelated to the generated project's starting version.
Bump the minor when questions are added, renamed, or removed because `copier update` replays those questions and a rename is breaking.

## Changelog

Never edit the root `CHANGELOG.md`: CI fails a PR that does.
Write the line in the `## Changelog` section of the PR description instead, as `.github/pull_request_template.md` says: one line of at most two sentences, no link, or `none`.
`just changelog X.Y.Z` collects those lines on `main` at release, each linked to its PR, and `just release X.Y.Z` refuses a version without its section and uses that section as the GitHub release notes.
What an existing project must do by hand after `copier update` goes in the PR description, which the line links to, and the line starts `Breaking:`.
The `## AI use` section after it says which parts AI wrote or reviewed; CI requires it but does not read it.
The same script, `template/dev/changelog.py`, does all of this here and in generated projects; see [ADR 0014](docs/adr/0014-changelog-lines-come-from-pull-request-descriptions.md).
`template/CHANGELOG.md` is the generated project's starter, a template file like any other.

## Decisions

Design decisions too large for a commit message are in `docs/adr/`.
Read the relevant one before changing what it covers, and add one rather than growing this file.

## Copier Constraints

- Aim to keep `_tasks` empty: declaring any makes `--trust` mandatory for every `copy` and `update`, and tasks re-run on update so each would have to be idempotent.
  The copyright year comes from `{{ "%Y" | strftime }}`, an Ansible filter Copier always loads; the generated project has no `uv.lock` until `uv sync` runs.
- When `with_license` is false, keep `license = "LicenseRef-TODO-CHOOSE-A-LICENSE"` valid SPDX so `uv sync` and `uv build` continue to work.
- Copier cannot access `git config`, so `author_name` and `author_email` need explicit answers or `--data` values.
- Jinja itself has no `re`, but the Ansible filters provide `regex_replace` and friends, which is what `package_name` sanitisation uses.
