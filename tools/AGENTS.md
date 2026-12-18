# AGENTS.md: tools/

## Purpose

Everything that isn't the addon: the Fengari test harness, quick tests and suites, RTP
simulators, media generators, the polish audit, website export and packaging.

## Ownership

- `harness.lua`: the multi-client WoW mock the suites load. Two runners:
  - `run51.lua`: real Lua 5.1 + LuaBitOp, the game's Lua (doubles, 5.1 syntax and stdlib). Default.
  - `run.js`: Fengari (Lua 5.3 in JS, 32-bit integers). Kept as a second opinion.
- `run_suites.js`: runs the suites in parallel on either runner and checks every output.
  `.github/workflows/tests.yml` (CI) runs the preflight checks, then the suites in 3 shards on Lua 5.1.
- `test_*.lua` / `test_*.js`: tests. `sim_*.lua`, `Sim.lua`-based sims: RTP tuning.
- `make_media.js`, `make_ui_media.js`, `make_table_media.js`: generate `BilgewaterCasino/Media`.
- `audit_polish.js`: the minimum-standard check for every game.
- `check_toc.js`, `check_syntax.lua`, `check_limits.js` (Lua 5.1's 60-upvalue limit, which Fengari
  doesn't enforce): preflight checks.
- `gen_ed25519.js` + `ed25519.template.lua`: build `Libs/ed25519.lua`.
- `make_zip.ps1`: builds the release zip (GitHub and CurseForge) on the owner's Windows PC: only `BilgewaterCasino/` at its root.
- `export_site.*`, `upload_site.js`: website data. `upload_site.config.json` is git-ignored and
  must stay out of the repo.

## Local Contracts

- Run from this folder. Lua 5.1: `lua5.1 run51.lua <script.lua>` (cloud: `apt-get install lua5.1
  lua-bitop`, owner's OK 2026-12-10). Fengari: `node run.js <script.lua>` after `npm install` here.
  Installing is a download, so ask the owner first on a new machine.
- Whole suite: `node run_suites.js` (Lua 5.1, all CPUs; about 5 min on 4 cores, against 45+ min
  on Fengari). `--runner fengari`, `-j N`, `--shard I/N`, or name suites: `node run_suites.js
  test_keys test_gate`. It fails on a `LUA ERROR` or a missing `PASSED` line and writes failed
  outputs to `suite-logs/` (git-ignored).
- Running one script by hand: grep the output for `LUA ERROR` and the suite's `PASSED` line.
  `test_fair.lua` prints no PASSED line (it asserts).
- Fengari integers are 32-bit and wrap; WoW's Lua (and `run51.lua`) uses doubles. `GetPoint` is
  a stub on both.
- The harness's `time()` follows its clock (`T.epoch + T.now`), not the wall clock, so results
  don't depend on how fast the runner is. `GetTime()` is `T.now`. Suites use `T.time()` (what the
  addon's `time()` returns now), never `os.time()`, for timestamps they make up.
- Suites and `harness.lua` must run on both Lua 5.1 and 5.3: use `unpack`/`table.unpack`
  through a local fallback, `loadfile(path, mode, env)` (run51.lua maps it to `setfenv`).
- `run.js` makes `string.format` as strict as Lua 5.1 for `%s`/`%q` (a nil, boolean or table is
  an error in game, #27). Fengari has no `io` library: tools read text files with
  `HARNESS_READ(path)` (run.js and run51.lua), which addon code must never use. Under Fengari
  `check_syntax.lua` parses 5.3 syntax and can't catch `goto`, `//` or bit operators; run it with
  `lua5.1 run51.lua check_syntax.lua` to use the real 5.1 parser.
- Run the full suite with `node run_suites.js` in the foreground (about 5 minutes on Lua 5.1).
  CI runs it on every pull request too.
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
- `test_ui_crawl.lua` (#68) opens every lobby page and game at the practice table and clicks,
  right-clicks and hovers every frame with a handler, answering any popup. It only proves no Lua
  error is raised. A new page or game is picked up by itself (`L.pages`, `ns.GAME_ORDER`); a new
  slash page needs adding to its list. About 70 s on Lua 5.1; very slow on Fengari.
- `test_keys.lua` simulates a /reload as `PLAYER_LOGOUT` then `ns.Fair.HideKeys()` (what the
  file round trip does to the key vault).
- `test_denials.lua` covers key revokes on the debt board (#44): old-key signatures keep
  counting, and `/bilgewater deny` turns a record into "disputed". Check "answered" on a
  newcomer client: one that already saw the paid claim ignores the replay.

## Verification

The tool you changed runs clean on the current tree, and the suites that use it still pass.

## Child DOX Index

None.
