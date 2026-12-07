# ADR 0012: The justfile is a starter that imports the template's recipes

| | |
|---|---|
| **Status** | Accepted; amends decision 3 of [ADR 0005](0005-config-that-projects-rewrite-is-a-starter.md) |
| **Date** | 2026-12-07 |
| **Discussion** | [#30](https://github.com/jmarshrossney/python-package-template/issues/30) |

Results below were measured with just 1.59.0.

## Context

The generated justfile was tracked, and imported an optional `<repo_name>.just` for the project's own recipes.
A project could add recipes there but could not change the template's.
just refuses a second recipe of the same name, and with `set allow-duplicate-recipes` the recipe in the importing file wins, which was the template's.

Adopting the template in viresco showed that projects need to:

- run a step before `docs`, to generate the graphs and snippets the docs include;
- run a check before `release` tags, that the quickstart's download URL names the tag;
- occasionally change a recipe outright, such as a step half-way through it.

Editing the tracked justfile does all three, but every project then carries a permanent local edit that conflicts whenever the template changes the lines next to it.

## Decision

1. **The recipes the template maintains move to `template.just`**, which stays tracked and opens with the maintained-file banner.
2. **`justfile` is a starter**: written by `copy`, excluded on `update`, as in [ADR 0004](0004-starter-files-are-written-once.md).
   It holds the project's recipes and `import 'template.just'`.
   `<repo_name>.just` is dropped.
3. **`template.just` sets `allow-duplicate-recipes`**, so a recipe in `justfile` with the name of one in `template.just` replaces it, as the importing file wins.
   A replaced recipe no longer receives template changes; that is now a visible choice in the project's own file rather than a merge conflict.
4. **Hooks for the common case**: `docs` depends on `pre-docs` and `release` on `pre-release`, empty private recipes in `template.just`.
   A project redefines one to add a step without replacing the recipe.
5. **The default recipe is marked `[default]`**, since otherwise the first recipe in `justfile` would become the default.
6. **The generated CI fails if `justfile` does not import `template.just`**, so a project that updates without migrating finds out at once.

## Consequences

- Existing projects receive `template.just` on `copier update` but keep their old justfile, which does not import it.
  They must replace the justfile with a fresh render's, and move the contents of `<repo_name>.just` into it; until then CI fails.
  The release notes say so.
- A new template recipe reaches a project through `template.just` with no change to its justfile.
  A new hook does too, but projects learn of it only from the release notes, as for other changes to starters (ADR 0005).
- Settings in `template.just` (`positional-arguments`, the script interpreter) apply to the project's recipes as well, as they did before.

## Rejected

- **Hooks without the inversion**: a template recipe cannot depend on a recipe the project may not define, as just rejects an unknown dependency, and the template's empty definition would win over the project's.
- **Telling projects to edit the tracked justfile**: the permanent local edit described above.
- **Passing through `just`'s own recipe lookup at run time** (`just --summary | grep -q pre-docs && just pre-docs`): it works without the inversion, but hides the hook in bash and does not allow replacing a recipe.
