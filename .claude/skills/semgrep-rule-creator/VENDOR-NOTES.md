# Vendor notes: semgrep-rule-creator

- Source: https://github.com/trailofbits/skills/tree/149d7b21f4067765b82e67029730b42d228ef4b4/plugins/semgrep-rule-creator/skills/semgrep-rule-creator
- Commit: `149d7b21f4067765b82e67029730b42d228ef4b4`
- Licence: CC-BY-SA-4.0 (repo `LICENSE`, copied)
- Vetted: 2026-12-08

Common to every skill: skill-scanner run first (local Node port, see `skill-scanner/VENDOR-NOTES.md`); every kept file read in full before copying; no upstream script or installer run.

## Files removed

- `agents/openai.yaml` (Codex UI metadata / logo; not used by Claude Code)
- `assets/trail-of-bits-mark.svg` (Codex UI metadata / logo; not used by Claude Code)

## Edits

- `allowed-tools`: removed `WebFetch`, `Write`, `Edit`.
- Replaced the "REQUIRED: use WebFetch to read all 7 links" Documentation section with: work from the bundled references; Semgrep needs the owner's OK to install; run only with local rules and `--metrics=off`; propose rules, don't write them without asking.
- workflow.md Step 1.1: "Fetch external documentation" became "Read the bundled references".
- Added the vendored-copy note.

## Scan result

No malicious findings. Remaining scanner hits are documentation or examples (injection patterns described as things to detect, sample vulnerable code, example secrets like AKIAIOSFODNN7EXAMPLE, tool commands shown as illustration).
