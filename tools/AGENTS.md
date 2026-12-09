# AGENTS.md: tools/

## Purpose

Everything that isn't the addon: the Fengari test harness, quick tests and suites, RTP
simulators, media generators, the polish audit, website export and packaging.

## Ownership

- `run.js` + `harness.lua`: run addon Lua under Fengari (Lua 5.3 in JS) with a WoW-style `bit`
  and stubbed client API.
- `test_*.lua` / `test_*.js`: tests. `sim_*.lua`, `Sim.lua`-based sims: RTP tuning.
- `make_media.js`, `make_ui_media.js`, `make_table_media.js`: generate `BilgewaterCasino/Media`.
- `audit_polish.js`: the minimum-standard check for every game.
- `check_toc.js`, `check_syntax.lua`, `check_limits.js` (Lua 5.1's 60-upvalue limit, which Fengari
  doesn't enforce): preflight checks.
- `gen_ed25519.js` + `ed25519.template.lua`: build `Libs/ed25519.lua`.
- `make_zip.ps1`: builds the friends' release zip on the owner's Windows PC.
- `export_site.*`, `upload_site.js`: website data. `upload_site.config.json` is git-ignored and
  must stay out of the repo.

## Local Contracts

- Run from this folder: `node run.js <script.lua>`. Needs `npm install` here first (fengari is
  the only dependency); installing is a download, so ask the owner first.
- `run.js` exits 0 even on a Lua error. Always grep the output for `LUA ERROR` and the suite's
  `PASSED` line. `test_fair.lua` prints no PASSED line (it asserts).
- Fengari integers are 32-bit and wrap; WoW's Lua uses doubles. `GetPoint` is a stub.
- `run.js` makes `string.format` as strict as Lua 5.1 for `%s`/`%q` (a nil, boolean or table is
  an error in game, #27). Fengari has no `io` library: tools read text files with
  `HARNESS_READ(path)` (run.js), which addon code must never use. Fengari still parses 5.3
  syntax, so `check_syntax.lua` can't catch `goto`, `//` or bit operators.
- The full suite takes 45+ minutes in the cloud. Run it in the foreground with a long timeout,
  only when asked or for engine-wide changes; otherwise run the suites for what changed.
- `*.txt` files here are old simulator outputs. Don't add new scratch output to the repo, and
  never one with a local path in it.

## Work Guidance

- A new game gets `test_<game>_quick.lua` and `sim_<game>.lua`, and an entry in
  `audit_polish.js`'s game list.
- Tests that send many refused spins with the clock stopped must raise `HN.REJ_MAX`.
- Quick tests wait for the trade fill delay after the house accepts a deposit.
- The harness gives table partners an unlimited message-gate allowance (most suites play
  hundreds of spins inside one `T.pump` with the clock stopped). `test_gate.lua` sets
  `T.realGateLimits = true` before making clients and checks the real allowances with the
  clock running; a suite that tests the gate itself must do the same.
- `test_keys.lua` simulates a /reload as `PLAYER_LOGOUT` then `ns.Fair.HideKeys()` (what the
  file round trip does to the key vault).
- `test_denials.lua` covers key revokes on the debt board (#44): old-key signatures keep
  counting, and `/bilgewater deny` turns a record into "disputed". Check "answered" on a
  newcomer client: one that already saw the paid claim ignores the replay.

## Verification

The tool you changed runs clean on the current tree, and the suites that use it still pass.

## Child DOX Index

None.
