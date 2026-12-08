# AGENTS.md: .claude/

## Purpose

Claude Code configuration for this repo. Its main job is `.claude/skills/`, which holds two kinds
of skill:

- **Linked skills** (Matt Pocock's): Windows junctions to the owner's single shared copy, so they
  can't drift. Never committed.
- **Vendored security skills**: vetted copies of third-party skills, committed, listed with source
  and pinned commit in [skills/VENDORED.md](skills/VENDORED.md).

## Ownership

Linked skills belong to the shared copy on the owner's PC (`D:\Web Design\.agents\skills`), not to
this repo; the repo owns only the list in `tools/link-skills.cmd`. Vendored skills are owned here,
under their upstream licences (kept in each folder).

## Local Contracts

- A junction points at an absolute path on one PC, so it **breaks when the repo is cloned anywhere
  else**. `.gitignore` therefore ignores `.claude/skills/*` and un-ignores only `VENDORED.md` and
  each vendored skill folder by name.
- Linked skills: don't copy them into the repo and don't edit them here; edit the shared copy. A
  vendored folder must never use a linked skill's name (`git pull` would write through the junction
  into the shared copy). That's why `tdd`, `diagnosing-bugs`, `grilling` and `code-review` were vetted
  but not committed.
- To set up or refresh the links on the owner's PC, run `tools\link-skills.cmd` from the repo root
  in a normal Command Prompt. It skips skills that are missing from the shared folder and says so.
- Cloud sessions and other clones have only the vendored skills. They follow AGENTS.md and
  `docs/agents/*` directly, which hold the same workflow.
- Vendored skills: don't pull upstream changes straight in, and don't edit a vendored file without
  recording it in that skill's `VENDOR-NOTES.md`.
- `settings.local.json` is personal and git-ignored.

## Work Guidance

Adding or removing a linked skill: edit the list in `tools/link-skills.cmd` and the table in
[docs/agents/skill-routing.md](../docs/agents/skill-routing.md) together.

Adding or updating a vendored skill (downloads need the owner's yes):

1. Fetch the source shallow, at a pinned commit, with git hooks off, into a quarantine folder
   outside the repo. Run no upstream script or installer.
2. Scan it with `node .claude/skills/skill-scanner/scripts/scan_skill.mjs <quarantined-skill-dir>`
   and read every file you'll keep.
3. Strip anything that fetches URLs, calls external services, installs tools or auto-edits code;
   take `Write`, `Edit`, `Task`, `Workflow` and `WebFetch` out of `allowed-tools`.
4. Copy it in with its `LICENSE`/`NOTICE`, write its `VENDOR-NOTES.md` (every removal and edit),
   add its row to `skills/VENDORED.md`, add its `!` line to `.gitignore`, and route it in
   `docs/agents/skill-routing.md`.

## Verification

- Owner's PC, after running the script: `dir .claude\skills` lists each linked skill as
  `<JUNCTION>` and each vendored skill as a normal folder.
- Any clone: `git ls-files .claude/skills` lists only `VENDORED.md` and the vendored folders, and
  every vendored folder has `SKILL.md`, `LICENSE` and `VENDOR-NOTES.md`.

## Child DOX Index

None. Vendored skills keep their upstream layout; `skills/VENDORED.md` is their index.
