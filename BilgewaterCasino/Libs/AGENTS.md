# AGENTS.md: BilgewaterCasino/Libs/

## Purpose

Pure-Lua cryptography for the ledger and signatures: `sha256.lua` and `ed25519.lua` (RFC 8032,
with SHA-512). Every signed ledger entry, commitment and Bilgewater Net record depends on them.

## Ownership

These are the project's own code, not third-party libraries (no Ace3, LibStub or other embeds).
- `ed25519.lua` is **generated**: `tools/gen_ed25519.js` builds it from
  `tools/ed25519.template.lua`. Edit the template and regenerate; never edit the output by hand.
- `sha256.lua` is hand-written and is edited in place, rarely.
- Provenance (checked 2026-12-08, issue #8): both written for this project, no upstream to
  pin. `test_ed25519.js` checks the Lua against Node's own crypto (OpenSSL) and RFC 8032 test 1;
  `test_fair.lua` checks SHA-256 against the FIPS 180 vectors.

## Local Contracts

- Treat both files as read-only unless an issue is specifically about them.
- Any change must give byte-identical hashes and signatures to the previous version: a change in
  output breaks every existing ledger and signature.
- If a third-party library is ever added here, it is vendored: never edited in place, updated
  only by replacing the whole version, with its version and license noted in this file.

## Work Guidance

Results must be the same under the client's signed LuaBitOp `bit` and the harness's 32-bit
integers. Normalise every result (`u()`), as the existing code does.

## Verification

`tools/test_ed25519.js`, `test_signatures.lua`, `test_ledger.lua` and `test_fair.lua` must pass.

## Child DOX Index

None.
