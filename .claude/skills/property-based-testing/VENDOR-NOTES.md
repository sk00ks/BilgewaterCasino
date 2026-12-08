# Vendor notes: property-based-testing

- Source: https://github.com/trailofbits/skills/tree/149d7b21f4067765b82e67029730b42d228ef4b4/plugins/property-based-testing/skills/property-based-testing
- Commit: `149d7b21f4067765b82e67029730b42d228ef4b4`
- Licence: CC-BY-SA-4.0 (repo `LICENSE`, copied)
- Vetted: 2026-12-08

Common to every skill: skill-scanner run first (local Node port, see `skill-scanner/VENDOR-NOTES.md`); every kept file read in full before copying; no upstream script or installer run.

## Files removed

- `README.md`
- `agents/openai.yaml` (Codex UI metadata / logo; not used by Claude Code)
- `assets/trail-of-bits-mark.svg` (Codex UI metadata / logo; not used by Claude Code)

## Edits

- Removed `README.md` (describes the eval harness) and the plugin `evals`/`evals-extra` folders (scripts that start paid Claude sessions).
- Added the vendored-copy note.

## Scan result

No malicious findings. Remaining scanner hits are documentation or examples (injection patterns described as things to detect, sample vulnerable code, example secrets like AKIAIOSFODNN7EXAMPLE, tool commands shown as illustration).
