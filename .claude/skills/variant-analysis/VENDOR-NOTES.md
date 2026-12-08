# Vendor notes: variant-analysis

- Source: https://github.com/trailofbits/skills/tree/149d7b21f4067765b82e67029730b42d228ef4b4/plugins/variant-analysis/skills/variant-analysis
- Commit: `149d7b21f4067765b82e67029730b42d228ef4b4`
- Licence: CC-BY-SA-4.0 (repo `LICENSE`, copied)
- Vetted: 2026-12-08

Common to every skill: skill-scanner run first (local Node port, see `skill-scanner/VENDOR-NOTES.md`); every kept file read in full before copying; no upstream script or installer run.

## Files removed

- `agents/openai.yaml` (Codex UI metadata / logo; not used by Claude Code)
- `assets/trail-of-bits-mark.svg` (Codex UI metadata / logo; not used by Claude Code)
- `resources/codeql/cpp.ql`
- `resources/codeql/go.ql`
- `resources/codeql/java.ql`
- `resources/codeql/javascript.ql`
- `resources/codeql/python.ql`
- `resources/semgrep/cpp.yaml`
- `resources/semgrep/go.yaml`
- `resources/semgrep/java.yaml`
- `resources/semgrep/javascript.yaml`
- `resources/semgrep/python.yaml`

## Edits

- Removed the "Running it as a Workflow" section (`/variant-analysis:variants`, parallel subagents; workflow not vendored).
- Removed `resources/codeql/*.ql` and `resources/semgrep/*.yaml` (Python, JS, Java, Go, C++ templates; not Lua) and replaced their listing with a note.
- Removed the plugin `workflows`, `tests` (Python scripts) and evals.
- Added the vendored-copy note.

## Scan result

No malicious findings. Remaining scanner hits are documentation or examples (injection patterns described as things to detect, sample vulnerable code, example secrets like AKIAIOSFODNN7EXAMPLE, tool commands shown as illustration).
