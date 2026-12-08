# Vendor notes: security-and-hardening

- Source: https://github.com/addyosmani/agent-skills/tree/57d90c8b288b6d87787e6451f24af6e095ef4488/skills/security-and-hardening
- Commit: `57d90c8b288b6d87787e6451f24af6e095ef4488`
- Licence: MIT (repo `LICENSE`, copied)
- Vetted: 2026-12-08

Common to every skill: skill-scanner run first (local Node port, see `skill-scanner/VENDOR-NOTES.md`); every kept file read in full before copying; no upstream script or installer run.

## Files removed

None.

## Edits

- No content changes (web-centric; install commands appear only as hardening examples, nothing tells the agent to run them). Added the vendored-copy note.

## Scan result

No malicious findings. Remaining scanner hits are documentation or examples (injection patterns described as things to detect, sample vulnerable code, example secrets like AKIAIOSFODNN7EXAMPLE, tool commands shown as illustration).
