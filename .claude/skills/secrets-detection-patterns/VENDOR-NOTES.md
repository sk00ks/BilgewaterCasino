# Vendor notes: secrets-detection-patterns

- Source: https://github.com/RedHatProductSecurity/prodsec-skills/tree/d7014af4efaeab0710fcb201a2022104717e086b/ge-core/secrets-detection-patterns
- Commit: `d7014af4efaeab0710fcb201a2022104717e086b`
- Licence: Apache-2.0 (repo `LICENSE` and `NOTICE`, copied; Trail of Bits-adapted skills are CC BY-SA 4.0 per `NOTICE`)
- Vetted: 2026-12-08

Common to every skill: skill-scanner run first (local Node port, see `skill-scanner/VENDOR-NOTES.md`); every kept file read in full before copying; no upstream script or installer run.

## Files removed

None.

## Edits

- No content changes. It names trufflehog/gitleaks only as complementary tools; neither is installed or run.

## Scan result

No malicious findings. Remaining scanner hits are documentation or examples (injection patterns described as things to detect, sample vulnerable code, example secrets like AKIAIOSFODNN7EXAMPLE, tool commands shown as illustration).
