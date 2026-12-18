# Quality gates: the addon delivery preflight

Run before every push to an `agent/*` branch. CI (`.github/workflows/tests.yml`) repeats checks 1, 2, 2b, 2c, 3 (every suite, on Lua 5.1), 4 and 5 on each pull request and push to `main`; a red CI run counts as a FAIL. Checks 6-11 stay with the agent. The PR description records each check as **PASS**,
**FAIL** (with output) or **N/A** (with the reason). A FAIL blocks the push unless the owner says
otherwise.

What this repo has: a test harness with two runners (`tools/run51.lua` on real Lua 5.1, the
default; `tools/run.js` on Fengari), `tools/run_suites.js`, `tools/check_syntax.lua`, the
`tools/test_*.lua` suites, `tools/audit_polish.js` and `tools/check_toc.js`. What it does
**not** have: `.pkgmeta`, a CHANGELOG file. luacheck (`.luacheckrc` at the root) is installed
in cloud sessions with `apt-get install lua-check` (owner's OK, 2026-12-09, #6); on the owner's
PC it needs installing once (LuaRocks `luarocks install luacheck`, or the Windows binary). Don't install anything new without
asking the owner (proposals are tracked as issues).

## Automatic checks (agents run these)

Setup, once per machine: Lua 5.1 + LuaBitOp (cloud: `apt-get install lua5.1 lua-bitop`, owner's OK
2026-12-10), and for Fengari `cd tools && npm install` (downloads; ask the owner first).
When running a script by hand, always grep the output for `LUA ERROR`; `run_suites.js` does it for you. It holds `string.format`'s
`%s`/`%q` to Lua 5.1's rule (string or number only, #27), so a nil there fails in the harness too.

| # | Check | Command (from `tools/`) | PASS means |
|---|---|---|---|
| 1 | .toc valid | `node check_toc.js` | `TOC PASSED`: every listed file exists, every `.lua` is listed, Interface/Version/SavedVariables lines well formed, every file takes the addon namespace |
| 2 | Lua syntax | `lua5.1 run51.lua check_syntax.lua \| grep -v "^ok "` | prints nothing. It reads its file list from the `.toc` (#2), so every listed file is checked, with the real Lua 5.1 parser (Fengari's `node run.js check_syntax.lua` misses 5.3-only syntax) |
| 2b | Lua 5.1 limits | `node check_limits.js` | `LIMITS PASSED`: no function over Lua 5.1's 60 upvalues (Fengari allows 255, so the harness can't see it; the game refuses to load the file) |
| 2c | No leaked globals | `cd .. && luacheck BilgewaterCasino` | `0 warnings / 0 errors`. `.luacheckrc` allows only the globals in BilgewaterCasino/AGENTS.md; reads of the WoW API and unused-variable style warnings are ignored (baseline) |
| 3 | Tests | `node run_suites.js test_<name> ...` (Lua 5.1) | `ALL SUITES PASSED` (each suite: a `PASSED` line, no `LUA ERROR`) |
| 4 | Polish audit | `node audit_polish.js` | no failures for touched games (any game, UI, skin, voice, media or Models change) |
| 5 | No stray debug output | `grep -nE "(^\|[^.:A-Za-z_])print\(" ../BilgewaterCasino/*.lua ../BilgewaterCasino/Libs/*.lua` | prints nothing; chat goes through `ns.Print` |
| 6 | No personal data | `git diff origin/main \| grep -nE "@[a-z0-9.-]+\.[a-z]{2,}\|[A-Z]:\\\\Users\\\\\|/home/[a-z]"` + read the diff for real names | nothing personal |

Which tests for check 3: the quick test of each touched game (`test_<game>_quick.lua`); for
money files (Session, House, Board, Mail, Dispute, TradeWatch, Pit, Net, Community, Verify, Leaderboard)
also `test_moneyflow`, `test_cashout`, `test_cashreceipt`, `test_session`, `test_ledger`, `test_dispute`,
`test_wire` (addon-message input checks); for Fair, Keys, Board or Net also `test_keys`; for Core,
Session, Dispute, Pit, TradeWatch or Net also `test_gate` (the message gate under heavy traffic);
`test_version_quick.lua` when Core.lua, the .toc or any engine changed. The full suite
is `node run_suites.js` (about 5 minutes on Lua 5.1), in the foreground; CI also runs it on every pull request.

## Review checks (agents check by reading the diff)

| # | Check | PASS means |
|---|---|---|
| 7 | No new leaked globals | check 2c passes (or N/A with the reason if luacheck isn't installed here); new named frames start with `Bilgewater` (luacheck can't see frame names); a new allowed global goes in `.luacheckrc` and BilgewaterCasino/AGENTS.md together |
| 8 | SavedVariables migration | any new or changed field in `BilgewaterCasinoDB` is defaulted in `ns.InitDB`/`charRec`, old shapes are converted, no money record can be dropped. N/A if untouched |
| 9 | .toc version / protocol | `## Version` bumped for a release build; `## Interface` still `16001, 16000` (Forever only, #80); if `ns.PROTOCOL` or the fingerprint changed, the PR says the whole table needs the new build |
| 10 | Change history | user-facing change has a dated `ROADMAP.md` section (the changelog) |
| 11 | Packaging | N/A: no `.pkgmeta`. Release zips are built by the owner with `tools/make_zip.ps1`: only the `BilgewaterCasino/` folder at the zip root (READ ME FIRST and the guide PDF go inside it), so the CurseForge app can unpack it straight into AddOns (#80) |

## Manual in-game checklist (the owner runs this)

Agents can't run the WoW client, so this part is always manual. The PR says "harness only" until
the owner has done it.

1. Copy the addon folder into `Interface\AddOns\BilgewaterCasino`. If the PR added a file or
   media, **fully restart WoW**; otherwise `/reload`.
2. Have **BugSack + BugGrabber** enabled. After login and after `/reload`: no Lua errors.
3. `/bilgewater version`: shows the new version/fingerprint.
4. `/bilgewater practice`, then use each feature the PR touched (the PR lists them). Check it
   looks and works as described.
5. For money changes: a real two-account test, as the PR describes (deposit, spin, cash-out,
   `/reload` mid-session, balances match on both screens).
6. Note what you saw on the issue, or reply in the thread and an agent will.

Agents may type only `/bilgewater` (and `/casino`) and `/reload`, at the practice
table; anything else in game needs the owner's OK.

## PR description template

```
Closes #N

## Preflight
1. .toc: ...           2. Lua syntax: ...      2b. Lua 5.1 limits: ...      3. Tests: <suites> ...
4. Polish audit: ...    5. Debug output: ...    6. Personal data: ...
7. Globals: ...         8. SavedVariables: ...  9. Version/protocol: ...
10. ROADMAP.md: ...     11. Packaging: N/A (no .pkgmeta)
In game: harness only / seen in game (what)
```
