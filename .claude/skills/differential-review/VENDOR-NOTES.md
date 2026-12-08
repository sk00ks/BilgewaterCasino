# Vendor notes: differential-review

- Source: https://github.com/trailofbits/skills/tree/149d7b21f4067765b82e67029730b42d228ef4b4/plugins/differential-review/skills/differential-review
- Commit: `149d7b21f4067765b82e67029730b42d228ef4b4`
- Licence: CC-BY-SA-4.0 (repo `LICENSE`, copied)
- Vetted: 2026-12-08

Common to every skill: skill-scanner run first (local Node port, see `skill-scanner/VENDOR-NOTES.md`); every kept file read in full before copying; no upstream script or installer run.

## Files removed

- `agents/openai.yaml` (Codex UI metadata / logo; not used by Claude Code)
- `assets/trail-of-bits-mark.svg` (Codex UI metadata / logo; not used by Claude Code)

## Edits

- `allowed-tools`: removed `Write`.
- reporting.md: report goes to chat; a file only if the user asks and only inside the project. Removed writing to the Desktop or `~/.claude/skills/differential-review/output/`.
- reporting.md: removed the "Integration with issue-writer" section (an external CLI) and its next-step line.
- reporting.md: removed the Desktop/temp-dir fallback.
- SKILL.md: removed the "Agents" section and the decision-tree branch that delegate to the plugin agent `adversarial-modeler` (not vendored).
- Added the vendored-copy note.

## Scan result

No malicious findings. Remaining scanner hits are documentation or examples (injection patterns described as things to detect, sample vulnerable code, example secrets like AKIAIOSFODNN7EXAMPLE, tool commands shown as illustration).
