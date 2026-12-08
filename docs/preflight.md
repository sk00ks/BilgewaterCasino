# Delivery preflight

Run this before every push to an `agent/*` branch. The PR description records the result of each
check: **PASS**, **FAIL** (with output) or **N/A** (with the reason). A FAIL blocks the push unless
the owner says otherwise.

This list is built from what the repository actually has. It has **no** luacheck config,
`.pkgmeta`, CHANGELOG file or CI workflow, so none of those are checks here. If one is added later,
add it to this list. Don't install new tools without asking the owner.

## Setup

From `tools/`: `npm install` (pulls `fengari`, the only dependency in `tools/package.json`). This
is a download, so ask the owner first if `tools/node_modules` is missing.

`node run.js` exits 0 even when the Lua script fails. Always grep the output.

## Checks

### 1. Lua syntax
```
cd tools
node run.js check_syntax.lua | grep -v "^ok "      # must print nothing
```
Every line must start with `ok`; any `BAD` or `LUA ERROR` is a FAIL.
`check_syntax.lua` has its own file list. If you added a `.lua` file to the `.toc`, make sure it is
in that list too (the list currently lags the `.toc`; see #2).

### 2. Lint
No luacheck config exists, so lint is **N/A**. Say so in the PR.

### 3. Tests
Run the suites that cover what you changed, plus `test_version_quick.lua` if `Core.lua`, the `.toc`
or any engine changed (the build fingerprint):
```
node run.js test_<name>.lua > /tmp/out.txt 2>&1; grep -E "LUA ERROR|PASSED" /tmp/out.txt
```
PASS = a `PASSED` line and no `LUA ERROR`. `test_fair.lua` prints no PASSED line (it asserts), so
there PASS = no `LUA ERROR`. The full suite is slow (45+ minutes); run it only when asked or for
engine-wide changes, and record which suites you ran.

### 4. Polish audit (any change to a game, its UI, skins, voices, media or Models.lua)
```
node audit_polish.js
```
Record its summary. Otherwise N/A.

### 5. `.toc`
In `GallywixEmporium/GallywixEmporium.toc`:
- `## Version:` is bumped for a release build and matches the version named in ROADMAP.md.
  Changes that aren't a release can keep the version; say which.
- `## Interface:` is still `16001, 16000, 11508` unless the WoW: Forever client changed.
- Every new `.lua` file is listed in load order. New files need a full WoW restart, not `/reload`.
- If `ns.PROTOCOL` (Core.lua) or the build fingerprint changed, the PR says the whole table needs
  the new build. Edits to `Symbols`/`BonusSyms`/`JudgeSyms` don't change the fingerprint; other
  engine fields do.

### 6. Change history
Any user-facing change adds a dated section to `ROADMAP.md` (it is the changelog). Docs-only or
tooling-only changes: N/A.

### 7. No stray debug output
```
grep -nE "(^|[^.:A-Za-z_])print\(" GallywixEmporium/*.lua GallywixEmporium/Libs/*.lua
git diff origin/main -- GallywixEmporium | grep -nE "^\+.*(DEFAULT_CHAT_FRAME:AddMessage|--\s*DEBUG)"
```
The first must print nothing (chat output goes through `ns.Print`). Anything the second finds must
be intended player-facing output.

### 8. No personal data
```
git diff origin/main | grep -nE "@[a-z0-9.-]+\.[a-z]{2,}|[A-Z]:\\\\Users\\\\|/home/[a-z]"
```
Review the hits. Also check by eye for real names and real players' character names. No scratch
files with local paths (e.g. `load_long*.txt` style dumps) in the commit.

### 9. In-game test note
Either what was checked in game (who, which build, what was seen), or a clear reason it couldn't be
tested (for example "harness only: agents can't run the WoW client"). Agents may only use
`/gallywix` (and its aliases) and `/reload` at the practice table; anything else in game needs the
owner's OK.

## PR description template
```
## Preflight
1. Lua syntax: PASS/FAIL/N/A - ...
2. Lint: N/A - no luacheck config
3. Tests: suites run and result
4. Polish audit: ...
5. .toc: version / interface / new files / protocol
6. ROADMAP.md entry: ...
7. Debug output: ...
8. Personal data: ...
9. In game: ...
Issue: #N
```
