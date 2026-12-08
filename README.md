# Gallywix's Emporium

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
   **`GallywixEmporium-<version>.zip`** (not the "Source code" zips).
2. Unzip it. Copy the **`GallywixEmporium`** folder into
   `World of Warcraft\_forever_\Interface\AddOns\`
   (so you end up with `...\Interface\AddOns\GallywixEmporium\GallywixEmporium.toc`).
   Had an older test build? Delete the old `GallywixKettles` folder from `AddOns` first.
3. **Fully restart WoW** (quit and relaunch, not just `/reload`). Art and sounds only load
   at startup.
4. On the character screen, open **AddOns** and make sure **Gallywix's Emporium** is ticked.
   If it says "out of date", tick **Load out of date AddOns**.

Everyone at a table needs **the same version**. Type `/gallywix version` in game and compare
with the host's.

## Getting started

- `/gallywix practice` opens a practice table with 5000g of pretend gold. No real gold moves.
- `/gallywix menu` (or the gold-coin minimap button) opens the Emporium: games, your table,
  your house, history and settings. `/casino` works as a short alias.
- To play for real, stand near the host and type `/gallywix play HostName`. Deposit and cash
  out with the buttons on My Table: only those agreed trades count, never mail or a hand trade.
- `/gallywix safe` opens **Is it safe?**: what the addon can and can't do with your gold.

The full friends' guide is in [FRIENDS_GUIDE.md](FRIENDS_GUIDE.md), and the in-game details
are in [GallywixEmporium/README.md](GallywixEmporium/README.md).

## What's in this repository

| Folder | What it is |
|---|---|
| `GallywixEmporium/` | The addon itself (this is the folder that goes in `AddOns`). |
| `docs/` | The player guide (HTML and PDF). |
| `tools/` | Test harness (Lua via Fengari on node), simulators and build scripts. |
| `website/` | A local-only stats/verification page. |
| `ROADMAP.md` | Design notes and change history. |

Running the tests: `cd tools && npm install`, then `node run.js test_<name>.lua`.

All game names, characters and art are original Warcraft-themed creations; no real-money
gambling is involved, only in-game gold.
