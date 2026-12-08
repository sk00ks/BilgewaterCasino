# Vendor notes: doubt-driven-development

- Source: https://github.com/addyosmani/agent-skills/tree/57d90c8b288b6d87787e6451f24af6e095ef4488/skills/doubt-driven-development
- Commit: `57d90c8b288b6d87787e6451f24af6e095ef4488`
- Licence: MIT (repo `LICENSE`, copied)
- Vetted: 2026-12-08

Common to every skill: skill-scanner run first (local Node port, see `skill-scanner/VENDOR-NOTES.md`); every kept file read in full before copying; no upstream script or installer run.

## Files removed

- `references/shared/orchestration-patterns.md`

## Edits

- Removed the whole "Cross-model escalation" subsection (sends the artifact to the Gemini or Codex CLI, external services) and the matching rationalization row, red flag and two verification items.
- Removed `references/shared/orchestration-patterns.md` (tells the agent to edit `~/.claude/settings.json` to enable experimental agent teams); its one rule ("personas do not invoke other personas") is now inline.
- Note: Step 3 still spawns one fresh-context reviewer subagent in the same session (no external service).
- Added the vendored-copy note.

## Scan result

No malicious findings. Remaining scanner hits are documentation or examples (injection patterns described as things to detect, sample vulnerable code, example secrets like AKIAIOSFODNN7EXAMPLE, tool commands shown as illustration).
