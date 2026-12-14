# ADR 0014: Changelog lines come from pull request descriptions

| | |
|---|---|
| **Status** | Accepted |
| **Date** | 2026-12-14 |

## Context

No generated project had a changelog, and nor did the template.
Releases used `gh release create --generate-notes`, which lists PR titles: a title says what the PR did to the code, not what changed for a user, and says nothing of upgrade steps.
Downstream projects, and the agents updating them, then had to read each PR to find out whether a release needed action.

Much of the work in these repositories is done by agents.
An agent asked to "update the changelog" writes a paragraph per change, edits earlier entries, and conflicts with every other open PR doing the same.

## Decision

1. **Each PR description has a `## Changelog` section** holding one line, of one or at most two sentences and about 300 characters, with no link, heading or second bullet, or `none`.
   A line may start `Breaking: `, which means the PR needs action from users; the steps go in the PR description.
   `.github/pull_request_template.md` provides the section, with the rule in a comment, followed by an `## AI use` section saying which parts AI wrote or reviewed; the check requires that section but not its wording.
2. **A `changelog` workflow checks the section on every PR** (opened, edited, reopened, synchronize), reading the body from the event payload through an environment variable, never interpolated into the script.
   It also fails a PR that changes `CHANGELOG.md`.
3. **`just changelog` writes `CHANGELOG.md` on `main`**, appending `- <line> ([#N](<url>))` for every merged PR into `main` whose number the file does not yet link, and skipping `none`.
   The heading is the version for software projects (`just changelog [version]`, defaulting to the project's) and today's date for research projects.
   A new section goes above the others; lines for an existing section are appended to it.
   A PR without a section is skipped: named if it is newer than the oldest PR with one, since the check should have stopped it, and only counted if older, from before the project took up the scheme.
4. **`release` refuses a version without its section** in a committed `CHANGELOG.md`, and the GitHub release notes are that section, in place of `--generate-notes`.
5. **A pre-release shares the section of the version it leads to.**
   `0.2.0rc1`, `0.2.0rc2` and `0.2.0` all use `## 0.2.0`: `just changelog` run for an rc adds to it, and each release's notes are the section as it then stands.
6. **`CHANGELOG.md` is a starter**, written by `copy` only, as in [ADR 0004](0004-starter-files-are-written-once.md); `just changelog` creates the same file in a project without one.
7. **The logic is `dev/changelog.py`**, standard library only, which CI and the recipes run with `uv run --script`, so its `requires-python` holds rather than the runner's `python3`.
   `dev/` is now rendered for every project, not only with marimo ([ADR 0009](0009-notebook-tooling-lives-in-a-script.md)).
   The template repository runs its own copy, `template/dev/changelog.py`, and keeps its own `CHANGELOG.md` from v0.8.0.

## Reasons

### The line lives in the PR description, not in a fragment file

Fragment files, one per change in a directory such as `changes/` (towncrier, scriv), are the usual way to keep parallel PRs from conflicting in `CHANGELOG.md`.
The description does that too, and better here:

- **It has the PR's number.** The bullet links to the PR, where the detail and the upgrade steps are; a fragment is written before the PR exists, so it must be named after an issue or renamed after opening, and a branch without an issue has nothing to name it after.
- **Nothing in the tree changes**, so two PRs can never conflict over their lines, and no fragment survives a squash or rebase misnamed.
- **It is where the reviewer already reads**, next to the steps a `Breaking:` line refers to, and it can be fixed after the code is approved without a new commit.
- **The file is then never written in a PR**, which is a rule CI can check in one line and an agent cannot misread.

### One short line, checked

A length, sentence and link limit is what stops a line becoming a paragraph.
Links are refused because the bullet already links the PR, which links everything else, and a link in a one-line summary is usually a sign that it is trying to carry the detail.
Issue references (`#45`) count as links: they become links in release notes.
The sentence count is a heuristic (a full stop at the end, or before a capital), which is enough for "about two".

### Keyed on PR numbers

The file itself records what has been collected, so `just changelog` can be rerun at any time, by anyone, with no state elsewhere, and a section can be topped up after another merge.

### A pre-release shares its version's section

Giving each rc its own section would leave `## 0.2.0` holding only what merged after the last rc, so a reader of the stable release's notes would miss most of what changed.
Sharing one section makes the stable notes complete and each rc's notes everything so far in that cycle.

### The body travels through the environment

`${{ github.event.pull_request.body }}` written into a `run:` script is substituted before the shell parses it, so a description containing `"; curl … | sh; "` runs.
As an environment variable it is only ever data.

## Alternatives

| Alternative | Why not |
|---|---|
| `--generate-notes` with nothing else | PR titles, no upgrade steps, nothing to hold a downstream agent to |
| Fragment files | As above: no PR number to link, and files in the tree for a one-line summary |
| Conventional commit messages | A commit says what changed in the code, and squash merges lose all but one |
| Writing `CHANGELOG.md` in each PR | Conflicts between every pair of open PRs, and agents rewrite what they were not asked to |
| A section per pre-release | The stable release's section misses everything in its rcs |

## Consequences

- **A PR description edited after merge changes its line**, if `just changelog` has not yet collected it; after that, the file is what counts.
- **The check runs the PR's own workflow and script.** A PR can weaken either, as it could any CI; review the diff of `.github/workflows/changelog.yml` and `dev/changelog.py` like code.
  Making the check required needs branch protection or a ruleset, which GitHub offers for private repositories on paid plans only.
- **Projects made before v0.8.0** receive the template, the workflow and the script on `copier update`, but not `CHANGELOG.md` or the guidance in `AGENTS.md` and `CONTRIBUTING.md`, which are starters.
  Their first `just changelog` creates the file; `release` says so when it is missing.
  Their copier-update PR is the first to need a `## Changelog` section, since it brings the workflow.
- **The section runs to the next heading.** An `## AI use` section follows it, which the check requires but does not read, so a footer such as an attribution line falls there rather than into the changelog line.
- **PRs merged before a project took up the scheme are never listed**, as they have no section; `just changelog` counts them once per run.
- **`dev/` exists in every project**, holding `changelog.py`, and pyright checks it in every project.

## When to revisit

If PRs routinely need more than one line, because they bundle unrelated changes, split the PRs rather than lengthening the line.
