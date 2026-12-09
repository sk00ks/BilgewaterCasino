# Bilgewater Casino

A World of Warcraft: Forever addon (Classic-based client) for provably fair slots and table
games between players. One player runs a **house** that banks the games with their own gold;
other players with the addon sit down, deposit gold by trade, and spin against it.
Both clients work out every result from secrets committed in advance, so neither side can
cheat the other. Gold moves only by trades both addons agreed to, every balance is signed by
both sides, and if the two books ever disagree the account freezes until both accept a fix.

22 slots, 5 table games (Roulette, Keno, Hi-Lo/Deathroll dice, Blackjack, Plinko) and one
player-vs-player game, Gadgetzan Deathroll (2 to 8 players).

> **Test build.** This is an early version shared with friends. Expect rough edges.

## Install

1. Go to the [latest release](../../releases/latest) and download
   **`BilgewaterCasino-<version>.zip`** (not the "Source code" zips).
2. Unzip it. Copy the **`BilgewaterCasino`** folder into
   `World of Warcraft\_forever_\Interface\AddOns\`
   (so you end up with `...\Interface\AddOns\BilgewaterCasino\BilgewaterCasino.toc`).
   Had an older test build? Delete the old `GallywixEmporium` folder from `AddOns` first
   (the addon was called Gallywix's Emporium before v0.20.0).
3. **Fully restart WoW** (quit and relaunch, not just `/reload`). Art and sounds only load
   at startup.
4. On the character screen, open **AddOns** and make sure **Bilgewater Casino** is ticked.
   If it says "out of date", tick **Load out of date AddOns**.

Everyone at a table needs **the same version**. Type `/bilgewater version` in game and compare
with the host's.

## Getting started

- `/bilgewater practice` opens a practice table with 5000g of pretend gold. No real gold moves.
- `/bilgewater menu` (or the gold-coin minimap button) opens the casino: games, your table,
  your house, history and settings. `/casino` works as a short alias.
- To play for real, stand near the host and type `/bilgewater play HostName`. Deposit and cash
  out with the buttons on My Table: only those agreed trades count, never mail or a hand trade.
- `/bilgewater safe` opens **Is it safe?**: what the addon can and can't do with your gold.

The full friends' guide is in [FRIENDS_GUIDE.md](FRIENDS_GUIDE.md), and the in-game details
are in [BilgewaterCasino/README.md](BilgewaterCasino/README.md).

## What's in this repository

| Folder | What it is |
|---|---|
| `BilgewaterCasino/` | The addon itself (this is the folder that goes in `AddOns`). |
| `docs/` | The player guide (HTML and PDF). |
| `tools/` | Test harness (Lua via Fengari on node), simulators and build scripts. |
| `website/` | A local-only stats/verification page. |
| `ROADMAP.md` | Design notes and change history. |

Running the tests: `cd tools && npm install`, then `node run.js test_<name>.lua`.

All game names, characters and art are original Warcraft-themed creations; no real-money
gambling is involved, only in-game gold.

## License

Copyright (c) 2026 sk00ks. **All rights reserved.** You may download the add-on and use it,
unmodified, for your own play, and read the code. You may not redistribute it, re-upload it,
modify it, or reuse its code, art or sounds without written permission. The fonts (SIL Open
Font License) and the vendored agent skills in `.claude/skills` keep their own licences, and
Blizzard's names and game content stay Blizzard's. Full terms: [LICENSE](LICENSE) (the same
text ships inside the add-on as `BilgewaterCasino/LICENSE.txt`).
