# Vendor notes: sharp-edges

- Source: https://github.com/trailofbits/skills/tree/149d7b21f4067765b82e67029730b42d228ef4b4/plugins/sharp-edges/skills/sharp-edges
- Commit: `149d7b21f4067765b82e67029730b42d228ef4b4`
- Licence: CC-BY-SA-4.0 (repo `LICENSE`, copied)
- Vetted: 2026-12-08

Common to every skill: skill-scanner run first (local Node port, see `skill-scanner/VENDOR-NOTES.md`); every kept file read in full before copying; no upstream script or installer run.

## Files removed

- `agents/openai.yaml` (Codex UI metadata / logo; not used by Claude Code)
- `assets/trail-of-bits-mark.svg` (Codex UI metadata / logo; not used by Claude Code)
- `references/lang-go.md`
- `references/lang-java.md`
- `references/lang-kotlin.md`
- `references/lang-php.md`
- `references/lang-python.md`
- `references/lang-ruby.md`
- `references/lang-rust.md`
- `references/lang-swift.md`

## Edits

- Removed the "Agent" section (points to the plugin agent `sharp-edges-analyzer`, not vendored).
- Removed the Go, Rust, Swift, Java, Kotlin, PHP, Python and Ruby rows from the language table (files not vendored, not used here) and said so.
- Added the vendored-copy note.

## Scan result

No malicious findings. Remaining scanner hits are documentation or examples (injection patterns described as things to detect, sample vulnerable code, example secrets like AKIAIOSFODNN7EXAMPLE, tool commands shown as illustration).
