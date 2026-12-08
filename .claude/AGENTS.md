# AGENTS.md: .claude/

## Purpose

Claude Code configuration for this repo. Its main job is `.claude/skills/`: the Matt Pocock
skills, linked in from the owner's single shared copy so they can't drift.

## Ownership

The skills themselves belong to the shared copy on the owner's PC
(`D:\Web Design\.agents\skills`), not to this repo. This repo owns only the list of which ones
are linked, in `tools/link-skills.cmd`.

## Local Contracts

- `.claude/skills/` holds Windows directory junctions (`mklink /J`) to the shared copy. A
  junction points at an absolute path on one PC, so it **breaks when the repo is cloned anywhere
  else** (GitHub, a cloud agent, another computer). That's why `.claude/skills/` is in
  `.gitignore`: nothing under it is committed.
- Don't copy skill files into the repo and don't edit them here. Edit the shared copy.
- To set up or refresh the links on the owner's PC, run `tools\link-skills.cmd` from the repo
  root in a normal Command Prompt. It skips skills that are missing from the shared folder and
  says so.
- Cloud sessions and other clones have no linked skills. They follow AGENTS.md and
  `docs/agents/*` directly, which hold the same workflow.
- `settings.local.json` is personal and git-ignored.

## Work Guidance

Adding or removing a skill: edit the list in `tools/link-skills.cmd` and the table in
[docs/agents/skill-routing.md](../docs/agents/skill-routing.md) together.

## Verification

After running the script, `dir .claude\skills` lists each skill as `<JUNCTION>`.

## Child DOX Index

None.
