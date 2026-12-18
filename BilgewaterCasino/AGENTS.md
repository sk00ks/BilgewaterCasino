# AGENTS.md: BilgewaterCasino/ (the addon)

## Purpose

The folder that ships: it is copied into `Interface\AddOns\BilgewaterCasino` as is.
`BilgewaterCasino.toc` lists every file in load order.

## Ownership

Engines (`*Engine.lua`, `Engine.lua`, `PitEngine.lua`) own game math and are part of the build
fingerprint. `*UI.lua`, `UI.lua`, `Lobby.lua`, `FX.lua`, `Voices.lua`, `Models.lua` own
presentation. `Core.lua`, `Fair.lua`, `Session.lua`, `House.lua`, `Verify.lua`, `Net.lua`,
`Board.lua`, `Community.lua`, `Keys.lua`, `Leaderboard.lua`, `Dispute.lua`, `TradeWatch.lua`, `Mail.lua`, `Pit.lua` own
money, fairness and networking. `Media/` holds art and sound made by `tools/make_*.js`. `LICENSE.txt` is a copy of the
root `LICENSE` so the licence ships in the friends' zip; the two must stay identical.

## Local Contracts

- **Lua 5.1** with the client's `bit` library. No 5.2+ syntax (`goto`, `//`, `&`, `|`, `~`, `<<`).
- **No leaked globals.** Every file starts `local ADDON, ns = ...` (or `local _, ns = ...`) and
  shares state through `ns`. The intended globals are the SavedVariables table
  `BilgewaterCasinoDB`, `SLASH_BILGEWATERCASINO1..2`, entries in Blizzard tables (`SlashCmdList`,
  `StaticPopupDialogs`), and named frames, which must start with `Bilgewater` (for example
  `BilgewaterCasinoFrame`). Anything else at global scope is a bug. `luacheck BilgewaterCasino` (repo
  root, `.luacheckrc`) catches any other global write; add a new allowed global to both.
- **.toc:** keep `## Interface: 16001, 16000` current with the Forever client (Forever only until Era is tested, #80). Add every
  new `.lua` file in load order. New files and new media need a full WoW restart, not `/reload`.
- **SavedVariables (`BilgewaterCasinoDB`) need a migration path.** Existing players keep their
  data: add new fields with `x = x or default` in `ns.InitDB` / `charRec` (Core.lua), never
  assume a field exists, and convert or clear old shapes explicitly (as `db.sessions = nil` and
  the per-character move into `db.chars` do). Money records (ledger, balances, debts, claims)
  are never dropped by a migration.
- **Protocol and fingerprint.** `ns.PROTOCOL` (Core.lua) changes when the wire format changes.
  The build fingerprint covers engine tables except `Symbols`/`BonusSyms`/`JudgeSyms`
  (`COSMETIC` in Core.lua). Changing either means everyone at a table needs the same build: say
  so in the PR and in ROADMAP.md.
- **Combat lockdown and taint.** Don't call protected functions or create/move secure frames in
  combat; guard with `InCombatLockdown()` (as Community.lua does) and defer until
  `PLAYER_REGEN_ENABLED`. Never touch Blizzard frames' secure attributes. Community invite links
  can be read, not created (`C_Club.CreateTicket` is protected).
- **Forever names.** The client gives no realm: names are "First Surname" and whispers must not
  get a trailing "-". Use `ns.WhisperTarget` / `ns.ShortName`.
- **Chat output** goes through `ns.Print`, never bare `print()`.
- **Signing key secrets never sit in the saved table while the game runs.** `Fair.lua` moves
  `db.keys[name].seed` / `.nextSeed` into a file-local vault at load (`F.HideKeys`, from
  `ns.InitDB`) and writes them back on `PLAYER_LOGOUT` (`F.RestoreKeys`, its own frame). Read a
  seed only through `F.SeedFor` / `F.MyKey` / `F.NextKey`; never copy one into `ns`, a log, a
  message or any other saved field. New keys come from `F.NewKeySeed` (the stirred pool), not
  `F.NewSecret`. The vault hides seeds from casual reads only, not from a malicious addon (#46):
  docs and in-game text must never promise more. The recovery is rotate-key revoke, then deny.
- **Key changes never erase money records, and never change what an old signature proves**
  (owner, 2026-12-09, #44). A rotation (`Keys.lua`) only moves the pin: the old key goes into
  `pins[name].changes` (never trimmed) so `F.WasKey` keeps every signature it made valid,
  revoke included. There is no "revoked at" time. Someone whose old key was stolen denies the
  specific records they didn't sign (`/bilgewater deny`, `B.Deny` in Board.lua, kind
  `deny:<other>`): a denial counts only under their own first-hand key and only for a record
  signed by an older key of theirs, and it shows the record as disputed, never unpaid.
  Don't add a path where a key change clears a debt, a dispute or a cash-out.
- **Only the character can change their own key** (owner, 2026-12-09, #45). A pin switches
  only on a handover the WoW server stamped as from the character (KR whisper, their own
  keyrot Net record whispered by them, or their key shown first-hand matching a handover we
  hold: `K.FromPending`). A handover passed on by anyone else is checked and stored in
  `pins[name].pending`, shown "key change pending, unconfirmed", and we ask them (N.AskKey):
  it changes no pin, starts no contest and freezes nothing. Only two different handovers from
  one old key that the character whispered themself make a contest and freeze.
- **Every inbound addon message goes through `ns.Admit`** (Core.lua) before it is parsed. A new
  prefix or handler calls it first; a new kind of table partner (someone we have a seat, gold or
  a book with) registers in `ns.PartnerChecks` so it is delayed, never dropped. Don't lower the
  allowances without re-running `tools/test_gate.lua`.
- **Addon messages are untrusted input.** The server stamps the sender, nothing else. Every
  `CHAT_MSG_ADDON` handler checks the prefix, that the text is a string of at most `ns.MAX_WIRE`
  bytes, the channel (whisper only, except the PING/NP discovery pings) and that the sender is
  the seat, account or asked-for peer it should be. Files that read messages start with
  `local tonumber = ns.WireNumber` (plain decimals only: no nan, inf, hex or exponents). Never
  `loadstring`/`RunScript` received text. No outcome may rest on `/roll` chat lines or on one
  client's `math.random`: use the commit-reveal in Fair.lua.
- **SavedVariables are not proof.** A saved balance or ledger is this client's claim only; money
  decisions rest on the other side's signed statement or a both-agreed trade.
- No localization: there is no `Locales/` folder and text is English only. If one is added, give
  it its own AGENTS.md.

## Work Guidance

- Every game meets the minimum standard: own skin (cabinet, panel, LED, tile, spin buttons from
  `tools/make_media.js`, a SKINS entry in UI.lua), icons with fallbacks, voice lines in
  Voices.lua, reel spin, anticipation, bonus overlays, big-win tiers, a paytable/rules page, a
  simulator tuned to the original's RTP (~96%), a quick test, and a passing `tools/audit_polish.js`.
- On top of that, the polish standard (Models.lua, Voices.lua, SKINS): an NPC with at least two
  display IDs and its own moves per moment, a bonus effect no other game uses plus a big-win
  ladder (`ladder`), at least 3 lines per core voice cue, 3+ theme sound cues, a `burst`, and a
  fallback backdrop. `audit_polish.js` lists what's open. New client IDs come from the community
  listfile or the mangoszero creature table, stay marked unverified until `/bilgewater models`
  shows them in game, and always have a fallback.
- Stakes: no per-game stake ranges. The house sets one max bet (or auto from its bankroll); each
  game's max is scaled to its top win.
- Engine math must stay below 2^31 or wrap on purpose: the harness is 32-bit, the game is not.
- Gold moves only by agreement of both clients; table gold moves by trade only (`ns.TABLE_MAIL`
  is off). Read [ROADMAP.md](../ROADMAP.md) for the decision behind any money rule before you
  change it.

## Verification

Preflight in [docs/agents/quality-gates.md](../docs/agents/quality-gates.md): syntax check,
the quick test of each touched game, the money suites for any change in the money files,
`test_version_quick.lua` for engine/Core/.toc changes, and `audit_polish.js` for game/UI/media.

## Child DOX Index

| Path | What it owns |
|---|---|
| [Libs/AGENTS.md](Libs/AGENTS.md) | SHA-256 and Ed25519 |
