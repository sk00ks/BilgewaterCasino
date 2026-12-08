
## Backlog

- **Final tuning pass on every machine** (decided 2026-12-03, for later): one long, consistent
  set of runs per game and per mode/buy, so every option is confirmed near 96% before a wide
  release. Rare top wins make plain runs noisy (Booty's base game is still +/- 5% after 2.1
  million spins), so build a variance-reduced simulator first.
- **In-game look at the four Vegas slots** (added 2026-12-03): Onyxia's Hoard, Mulgore Gold,
  Queen Azshara and Ironforge Vault pass their harness tests and audits but haven't been seen
  in the live client yet. Check layout (Vault's 3-reel window and payline, Kodo's pips),
  loading-screen art, and that every voice ID plays.
- **Queen Azshara's RTP is touchy**: its strip shuffle moves RTP by a point or more. Re-run
  `tools/sim_azshara.lua` after any strip change.

## Table games and website (Dec 2026)
- Blackjack is built (v0.14.0, protocol 7 dealt games): the house deals card by card and reveals its seed
  when the hand ends; the player replays every card. 6:5, dealer hits soft 17. Not yet seen in the live client.
- Website prototype is in `website/` (local only, not published). `node tools/export_site.js <saved data>`
  refreshes data.js; `node tools/serve_site.js` previews it on 127.0.0.1:8765. With no board records it
  shows signed demo data (`tools/make_site_demo.js`), flagged with a banner.

## Wave 2 slots (2026-12-04)
- Built to the slot minimum standard, harness-tested, not yet seen in the live client:
  Firelands 1000 (Gates of Olympus 1000), Smokywood Sweets 1000 (Sugar Rush 1000, with the 500x
  Super Free Spins) and Lunar Fortunes (88 Fortunes: 243 ways, Moonkin jackpot pick, gong free spins).
- Firelands and Smokywood swing hard (x1,000 orbs, x1,024 ornaments): their RTPs are within a few
  points of 96.5%; they belong in the final variance-reduced tuning pass.

## Plinko and pachinko (2026-12-04)
- Darkmoon Drop (Plinko, table game): Stake's 27 tables, ~99%, up to 1,000x.
- Darkmoon Drop is not seen in the live client yet. Blood God Pachinko was built and then shelved
  (2026-12-04); it lives in `archive/pachinko/` with restore steps.
