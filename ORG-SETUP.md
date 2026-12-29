# Org-level skill publishing (skills-hub.ai + clawhub.ai)

Two automated paths publish skills from this org to both registries.
Both are **tag-driven**: nothing publishes until a maintainer creates a
`skill/vX.Y.Z` tag on the repo holding the `SKILL.md`.

## One-time setup (owner)

1. **Tokens**
   - skills-hub.ai: Settings → API keys → create key → value becomes `SKILLS_HUB_TOKEN`
   - clawhub.ai: create token → value becomes `CLAWHUB_TOKEN`
2. **Org secrets** — Org Settings → Secrets and variables → Actions → New organization secret, for each of the two names above. Visible to all repos, which is what both workflows need.
3. **Tag protection (recommended)** — restrict who can create `skill/*` tags org-wide:

   ```sh
   gh api orgs/Pelado-Nerdworks/rulesets -f name='protect-skill-tags' \
     -f target='tag' -f enforcement='active' \
     -F conditions='{"ref_name":{"include":["refs/tags/skill/*"],"exclude":[]}}' \
     -f rules='[{"type":"creation"}]' \
     -F bypass_actors='[{"actor_id":5,"actor_type":"OrganizationRole","bypass_mode":"always"}]'
   ```

   Adjust `bypass_actors` to the role allowed to publish (5 = repo admin by default).

## Path A — per-repo wrapper (immediate publish on tag push)

Any repo with a skill adds `.github/workflows/publish.yml`:

```yaml
name: Publish skill
on:
  push:
    tags: ["skill/v*"]
jobs:
  publish:
    uses: Pelado-Nerdworks/.github/.github/workflows/publish-agent-skill.yml@main
    with:
      slug: <skill-slug>            # defaults to repo name
      display_name: <Display Name>  # defaults to slug
      categories: security          # clawhub category
      topics: agent-skills,security
    secrets: inherit
```

Version comes from the `version:` field in `SKILL.md` frontmatter (fallback 1.0.0).
Add the tag: `git tag skill/v1.0.0 && git push origin skill/v1.0.0`.

## Path B — org-wide catalog scan (no per-repo file needed)

`skill-catalog-scan.yml` in this repo:

- Runs weekly (Mondays 13:00 UTC) and on `workflow_dispatch` (with `dry_run`).
- Lists every public, non-archived, non-fork org repo, finds those with a
  `SKILL.md` **and** a `skill/*` tag, and publishes each one.
- Repos without the wrapper workflow are still covered — this is the
  "don't have to remember every repo" path.
- Manual run: Actions → Skill catalog scan → Run workflow (check
  `dry_run` first to see the plan).

> GitHub Team/Enterprise plan: this can be replaced by **Required
> workflows** (Org Settings → Actions → Required workflows) forcing the
> publish workflow onto every repo by name pattern. Not available on Free.

## Releasing a skill (both paths)

```sh
git tag skill/v1.0.0
git push origin skill/v1.0.0
```

Path A publishes that repo immediately; Path B picks it up within a week
(or run the scan manually with `dry_run` unchecked).

## Integrity notes

- The reusable workflow and the scan job check out `Pelado-Nerdworks/.github`
  at the commit SHA recorded in `ORG_CI_TOOLS_SHA` (sed-replaced at push
  time) — publish logic can't be changed silently on `main`.
- `permissions: contents: read` everywhere; the publish script only talks
  to the two registries with their own tokens.
- Missing secrets skip a platform with a warning; they never fail the run
  silently for the other platform. Failures are reported per platform in
  the job summary.
