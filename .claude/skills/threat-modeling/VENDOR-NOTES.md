# Vendor notes: threat-modeling

- Source: https://github.com/UnitOneAI/SecuritySkills/tree/70bc259bb01abb3015ad2ad859ad5253cbf0bcab/skills/appsec/threat-modeling
- Commit: `70bc259bb01abb3015ad2ad859ad5253cbf0bcab`
- Licence: MIT (repo `LICENSE`, copied)
- Vetted: 2026-12-08

Common to every skill: skill-scanner run first (local Node port, see `skill-scanner/VENDOR-NOTES.md`); every kept file read in full before copying; no upstream script or installer run.

## Files removed

- `csharp-dotnet.md`

## Edits

- Removed `csharp-dotnet.md` (not used here).
- Links to upstream `schemas/` and docs are dangling (not vendored).
- Added the vendored-copy note.

## Scan result

No malicious findings. Remaining scanner hits are documentation or examples (injection patterns described as things to detect, sample vulnerable code, example secrets like AKIAIOSFODNN7EXAMPLE, tool commands shown as illustration).
