# Vendor notes: security-review

- Source: https://github.com/getsentry/skills/tree/a582c51ee29d0f35e6ac321340796f77d43da733/skills/security-review
- Commit: `a582c51ee29d0f35e6ac321340796f77d43da733`
- Licence: Apache-2.0 (repo `LICENSE`, copied)
- Vetted: 2026-12-08

Common to every skill: skill-scanner run first (local Node port, see `skill-scanner/VENDOR-NOTES.md`); every kept file read in full before copying; no upstream script or installer run.

## Files removed

- `SPEC.md`
- `infrastructure/docker.md`
- `languages/python.md`
- `references/api-security.md`
- `references/authentication.md`
- `references/authorization.md`
- `references/csrf.md`
- `references/data-protection.md`
- `references/deserialization.md`
- `references/file-security.md`
- `references/logging.md`
- `references/misconfiguration.md`
- `references/ssrf.md`
- `references/xss.md`

## Edits

- `allowed-tools`: removed `Task`.
- Removed (not used here: web-only, Python, Docker): `SPEC.md`, references `authorization`, `authentication`, `xss`, `csrf`, `ssrf`, `deserialization`, `file-security`, `data-protection`, `api-security`, `misconfiguration`, `logging`, `languages/python.md`, `infrastructure/docker.md`. A note at the top says rows naming them point at absent files.
- Kept the skill's own `LICENSE` (OWASP Cheat Sheet Series, CC BY-SA 4.0) and added the repo Apache-2.0 licence as `LICENSE-repo-apache-2.0`.
- Added the vendored-copy note.

## Scan result

No malicious findings. Remaining scanner hits are documentation or examples (injection patterns described as things to detect, sample vulnerable code, example secrets like AKIAIOSFODNN7EXAMPLE, tool commands shown as illustration).
