# Vendor notes: fp-check

- Source: https://github.com/trailofbits/skills/tree/149d7b21f4067765b82e67029730b42d228ef4b4/plugins/fp-check/skills/fp-check
- Commit: `149d7b21f4067765b82e67029730b42d228ef4b4`
- Licence: CC-BY-SA-4.0 (repo `LICENSE`, copied)
- Vetted: 2026-12-08

Common to every skill: skill-scanner run first (local Node port, see `skill-scanner/VENDOR-NOTES.md`); every kept file read in full before copying; no upstream script or installer run.

## Files removed

- `agents/openai.yaml` (Codex UI metadata / logo; not used by Claude Code)
- `assets/trail-of-bits-mark.svg` (Codex UI metadata / logo; not used by Claude Code)

## Edits

- `allowed-tools`: removed `Task`, `Write`, `Edit`.
- Deep verification: phases are worked in-session; the plugin agents `data-flow-analyzer`, `exploitability-verifier`, `poc-builder` were not vendored (deep-verification.md still names them: treat those as phase names). PoC code is proposed to the user, never written without asking.
- Not vendored: the plugin `hooks/hooks.json` (a Stop-event prompt hook).
- Added the vendored-copy note.

## Scan result

No malicious findings. Remaining scanner hits are documentation or examples (injection patterns described as things to detect, sample vulnerable code, example secrets like AKIAIOSFODNN7EXAMPLE, tool commands shown as illustration).
