# Vendor notes: skill-scanner

- Source: https://github.com/getsentry/skills/tree/a582c51ee29d0f35e6ac321340796f77d43da733/skills/skill-scanner
- Commit: `a582c51ee29d0f35e6ac321340796f77d43da733`
- Licence: Apache-2.0 (repo `LICENSE`, copied)
- Vetted: 2026-12-08

Common to every skill: skill-scanner run first (local Node port, see `skill-scanner/VENDOR-NOTES.md`); every kept file read in full before copying; no upstream script or installer run.

## Files removed

- `scripts/scan_skill.py`

## Edits

- Removed `scripts/scan_skill.py` (read in full: a benign static scanner, but it needs `uv` + Python, and this repo runs no upstream scripts and no Python).
- Added `scripts/scan_skill.mjs`: a LOCAL Node port of the same patterns, written for this repo (not upstream). It also scans every file and flags installs, URL fetches, auto-fix, hooks and delegation. SKILL.md now points at it.
- Rephrased the literal bang-backtick command syntax in SKILL.md and references/dangerous-code-patterns.md, so the vendored text can never be read as a load-time command.
- Added the vendored-copy note.

## Scan result

No malicious findings. Remaining scanner hits are documentation or examples (injection patterns described as things to detect, sample vulnerable code, example secrets like AKIAIOSFODNN7EXAMPLE, tool commands shown as illustration).
