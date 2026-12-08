# Agent rules for Gallywix's Emporium

Rules for AI agents (Claude Code and others) working in this repository.
The repository owner is called "the owner" here.

## GitHub tracking

- The Issues on `sk00ks/GallywixEmporium` are the single source of truth for live task status.
  The pinned **Roadmap** issue is the roadmap. Markdown status checklists (ROADMAP.md, plan files,
  notes) are history and design notes, not authoritative status.
- Before you implement anything, read the matching issue, or create one if none exists. Update it
  with real verification evidence (commands run, their PASSED/FAILED output, what was seen in game
  or why it could not be), and close it only when its acceptance criteria are verified.
- Creating and maintaining issues during active work is pre-authorized. Search open and closed
  issues for duplicates first; don't ask before each update.
- Label issues with the triage labels: one `status:*`, one `priority:*`, `task`/`bug`/`enhancement`
  for the kind, `area:*` where it fits. Use `needs:human` when the owner must decide, authorize or
  supply something; `verification` when current facts must be established first.
- Workflow step by step: [.claude/skills/github-tracking/SKILL.md](.claude/skills/github-tracking/SKILL.md).

## Git authorization (this repo ONLY)

- Pre-approved, but only after the [delivery preflight](docs/preflight.md) passes: scoped commits,
  pushes to `agent/*` branches, and preparing pull requests against `main`.
- Everything else needs explicit approval from the owner: merging to `main` (including pushing to
  it directly), force pushes, tags and releases, uploads to CurseForge, Wago or GitHub Releases,
  any other repository, spending, and anything public.
- This replaces the earlier habit of committing straight to `main`. Agents now push an `agent/*`
  branch, open a PR, and wait for the owner to merge.
- Never put personal data, secrets, API tokens or private correspondence in issues, commits or
  PRs. That includes real names (the owner's or anyone else's), in-game character names of real
  players, e-mail addresses and local file paths with user names. Commits use the GitHub noreply
  address, never a personal e-mail.

## Delivery preflight

Run [docs/preflight.md](docs/preflight.md) before every push and record each check's result in the
PR description.

## Working in this repo

- No Python. Use node. Lua runs through a Fengari harness: from `tools/`, `node run.js <script.lua>`
  (`npm install` in `tools/` first; ask before downloading). `run.js` exits 0 even on a Lua error,
  so grep the output for `LUA ERROR` and the suite's `PASSED` line.
- Fengari integers are 32-bit (big products wrap; WoW's Lua uses doubles) and `GetPoint` is a stub.
  New engine math must stay below 2^31 or wrap explicitly.
- Be explicit about what is only harness-tested versus seen in game.
- `ROADMAP.md`'s dated sections are the change history: add one for every user-facing change.
