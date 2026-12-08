# Vendor notes: constraint-driven-development

- Source: https://github.com/addyosmani/agent-skills/tree/57d90c8b288b6d87787e6451f24af6e095ef4488/skills/constraint-driven-development
- Commit: `57d90c8b288b6d87787e6451f24af6e095ef4488`
- Licence: MIT (repo `LICENSE`, copied)
- Vetted: 2026-12-08

Common to every skill: skill-scanner run first (local Node port, see `skill-scanner/VENDOR-NOTES.md`); every kept file read in full before copying; no upstream script or installer run.

## Files removed

- `scripts/quality-gate.mjs`

## Edits

- Step 3: "add one line to AGENTS.md and CLAUDE.md" became "propose a pointer in the nearest AGENTS.md; never create CLAUDE.md".
- Replaced Step 4 (install table: pip, pipx, npm i, brew; `semgrep scan --config p/default` registry fetch; Lighthouse/axe against URLs; package.json scripts) with: map each dimension to an existing repo check, propose missing tools to the owner, never install.
- Verification checklist: two items reworded to match.
- Removed `scripts/quality-gate.mjs` (read; benign local JSON reader, but only served the removed Semgrep/axe steps).
- Kept `references/floor-guard.md` (a reference Node script, git-only, never auto-run). The example CONSTRAINTS.md still names `npm run check:*` as illustration.
- Added the vendored-copy note.

## Scan result

No malicious findings. Remaining scanner hits are documentation or examples (injection patterns described as things to detect, sample vulnerable code, example secrets like AKIAIOSFODNN7EXAMPLE, tool commands shown as illustration).
