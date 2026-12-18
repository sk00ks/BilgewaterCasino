# Bilgewater Casino (formerly Gallywix's Emporium): anti-cheat and network roadmap

Decided 2026-12-02. Goal: nobody can lie about what they owe, and unpaid debts are public.
No addon can force payment or stop someone editing their own files; we make cheating
provable and visible instead.

## Facts this rests on (checked)

- The server stamps the real sender name on every addon message, so it can't be spoofed.
- Classic clients (WoW: Forever included) block addon messages on custom channels, and
  ordinary channel messages need a key press or click behind them. Addon messages over
  WHISPER, GUILD and PARTY/RAID need neither.
- WoW: Forever has the Communities API, enabled and unrestricted. Player-made (character)
  and Battle.net communities are allowed, and an addon can read a club's full member list
  with no clicks (probe, 2026-12-02: 37 of 37 guild members read).
- Creating a community is restricted to Blizzard's own interface. Posting messages into a
  community is protected, so addons can't do it.
- Addons can only write their saved data, and only on /reload or logout. No web requests.

## Phase 1: tamper-evident ledgers

- Each ledger entry includes the hash of the one before it (SHA-256, already in the addon).
- Every spin, deposit and cash-out message carries the running ledger hash; both sides
  store it. Editing any past entry breaks the chain on the next message.
- Spins themselves are already protected by the seed commit-reveal.

## Phase 1 addition: host gold-drop warning

- If an honest host's gold falls below what they owe their players, every seated player is
  warned at once and it goes on record. (A modified host client could hide this; the
  player can't see anyone else's gold, so it's a courtesy check plus evidence, not a guarantee.)

## Phase 2: signatures

- A signing key per character, tied to the name the first time it's seen; later key
  changes are flagged.
- Ed25519 is ported and measured (2026-12-03): `Libs/ed25519.lua`, built by
  `tools/gen_ed25519.js`, checked by `tools/test_ed25519.js` against OpenSSL. In game on
  WoW: Forever it signs in about 6 ms and verifies in about 20 ms; a one-time 51 ms table
  is built on first use. Signatures made in game matched OpenSSL byte for byte.
  - **Decision: sign every spin.** The host signs each spin result (6 ms), and the player
    verifies it (20 ms). The player signs deposits and cash-outs. Refusing to sign is flagged.
  - **Built (protocol 5):**
    - Each character makes its own key on first use, kept in saved data.
    - Keys are swapped when a player sits down (the player's in INV, the host's in KEY) and
      pinned the first time they're seen. A different key under the same name is flagged
      and the old one is kept on record.
    - After every ledger entry the host signs a statement (both names, entry count, chain
      head, balance) and sends it as SIG. The player checks it, keeps it, and countersigns
      (PSIG) only if its own ledger agrees.
    - Deposits and payouts are kept as receipts on both sides (last 100).
    - Forged signatures, entries left unsigned and missing countersignatures are counted
      and logged. Practice tables don't sign.
    - Tested in `tools/test_signatures.lua` with the real Ed25519.
    - WoW only loads the new library after a full client restart; until then the
      addon carries on without signing.
  - Verifies now wait until the reels are under way: the UI marks the moment a spin is
    sent and lands as busy (0.3 s), and the player's check of the host's signature waits
    for it to pass (Fair.lua F.WhenQuiet).
  - `/gallywix sigmem` measures what signing keeps in memory after a full collect, and
    the cost of one sign and verify. To run in game.
  - Signatures are 64 bytes, which is 128 hex characters; addon messages cap at 255, so
    they may need their own message or a denser encoding.
- Keys are tied to the character's permanent server ID (GUID), read by the player's client when
  the host is targeted, grouped or traded. A deleted character's replacement starts with no
  history, even under the same name.
  - **Built:** IDs are read from target, mouseover, group and trade, only for people you've
    dealt with. A new ID under a known name is flagged in chat and the log, and the old
    character's history is set aside. Tested in `tools/test_protect.lua`.
- A signature covers the whole chain before it, so either side can prove the other's
  agreed balance to anyone.

## Phase 3: Gallywix Net (in game, no guilds needed)

- **Data:** addon whispers. Each user forwards to about 6 to 8 peers, every message has an
  ID, duplicates are dropped and sends are rate-limited. There are no dedicated relays.
- **Directory:** Gallywix communities, read only for "who's online".
  - Every user joins a home community plus one bridge community, so anyone in two links them.
  - When a community fills up, the addon prompts a leader to create the next one (one click).
  - Joining is by invite link, one click.
  - Where two communities have no online link, the addon asks an online member to join.
- **Fallback with no communities:** players you've played with, friends, your group, addon
  users in your existing guild, and short /say beacons in capital cities.
- **Only signed facts spread.** A debt appears only if the host's own signature backs it,
  and a payment clears it only with the player's signature. Relays can't forge records and
  fake characters can't accuse anyone.
- Peers bring each other up to date on login by comparing which records they hold.
- One network per realm and faction (whispers don't cross factions).
- Carries: presence, open houses, the debt and reputation board, in-addon chat with a
  slow-mode, and the member list.
- **Core built (`Net.lua`, tested in `tools/test_net.lua`):**
  - Signed records (NR) with IDs and hop limits, forwarded to 6 peers each.
  - Duplicates dropped; each sender gets 60 messages a minute; our own sends are paced at 4 a second.
  - Long messages are split into pieces (NX).
  - A key we don't hold yet is asked for from its owner and from whoever passed the
    record on (NK). A key from anyone but the owner is marked "relayed": it never
    replaces one we hold, the owner's own answer always replaces it, and it never
    confirms a debt or a payment.
  - Peers come from everyone you've played with or hosted, plus anyone who sends us net
    traffic. "Not online" errors for our own net whispers are hidden and mark that peer
    offline for 10 minutes.
  - On login a player asks 4 peers for what they missed (NS).
  - First record type: open houses. They are announced on opening and closing and renewed
    every 5 minutes, and they show up in the host list.
  - Test: 12 players on a sparse web of contacts all heard an opening within seconds;
    forged, stale and flooded messages were rejected.
- **Built 2026-12-04 (`Community.lua`, tested in `tools/test_community.lua`):** presence and the
  member list, net chat with a slow mode every client enforces, the communities directory
  (scan, invites, the full-community prompt, bridge suggestions), guild/group/friends pings
  and the /say hello, all on the new Gallywix Net page in the lobby.
- **Still to check in game (owner):** whether community invites need a click, the most communities one
  character can join, and whether member lists include the other faction.

## Security review (2026-12-03)

A pass over the signatures, Gallywix Net, the debt board and key pinning. Fixed:

- **Fake keys passed on (serious).** A player answering "what's this character's key?"
  could hand out their own key. Then they could invent debts against an innocent host,
  forge "paid" answers that clear real debts, or block a real player's claims.
  - Now the key is always asked from its owner too. The owner's own answer replaces a
    passed-on key without a "changed key" alarm.
  - Key answers are accepted only from someone we asked, within 2 minutes.
  - A passed-on key is never repeated to others.
  - Debts are confirmed only under the host's own key. "Paid" answers count only under
    the player's own key.
  - Tested in `tools/test_net.lua` section 7.
- **Forged copies blocking real records.** A record was marked "seen" before its signature
  was checked, so a forged copy sent first got the real one dropped. Now it's marked only
  once it checks out.
- **Records dated in the future** could never be replaced; refused past 1 hour ahead.
- **Floods:**
  - Long-message pieces now have their own per-sender limit, and at most 4 half-sent
    messages per sender.
  - Catch-up requests are answered once per 2 minutes per sender.
  - Signature checks are capped at 200 a minute.
  - Parked records (waiting for a key) are capped.
  - Each character can keep at most 20 records, and only record kinds the addon knows travel.
- **Board:**
  - Each player can have at most 10 claims on our board.
  - Unconfirmed claims go away when nobody renews them.
  - Names are checked.
  - A malformed key or signature can't raise a Lua error.
- **Unsigned "asked to be paid" date.** The player sets this date and the host never signs
  it. Now a claim is "pending" for a day after we first see it, and doesn't flag the host
  until then. The host is told in chat and can pay in that time.

Known limits (not fixable in an addon):

- A player can refuse to countersign the payout itself, or be offline when a mail payout
  is sent. **Built (2026-12-03):** the host's client answers such a claim with its own
  signed later balance. It proves nothing alone, so the claim shows as **disputed**, never
  cleared, and host lists show "N disputed payouts". The player is told and can accept
  it with `/gallywix paid <host>`, which republishes the claim with the host's own
  statement. Settled house accounts keep their last proof when cleared, so old claims
  can still be answered. Tested in `tools/test_board.lua` sections 6 and 7.
- A host who never answers key requests keeps claims against them unconfirmed. The host
  list still shows "unconfirmed debt claim".

## Phase 4: debt board, reputation, host search, chat

- Hosts with signed debts unpaid past a few days are flagged in every host list.
- New hosts are shown as having no history.
- **Built (`Board.lua`, tested in `tools/test_board.lua`):**
  - The player's client keeps the host's latest signed balance for every host, and when
    they asked to be paid.
  - **Claim:** a cash-out still unpaid after 3 days is published as record "owed:<host>". It
    carries the host's own signature over the balance, is renewed daily, and is republished
    with balance 0 once paid.
  - **Checking a claim:** anyone checks it against the host's key. Doctored amounts and
    made-up host keys are rejected. A claim whose host key we haven't learned anywhere else
    shows as unconfirmed.
  - **Answer:** the host's client answers any claim it can, even an old one replayed, with
    record "paid:<player>": a later balance the player countersigned. A paid player can't
    keep a debt up.
  - The host is told in chat when a claim against them appears.
  - Host list: "owes Xg to N players (Nd)", "unconfirmed debt claim", or "new to you".
    `/gallywix debts` prints the board.
- **Built (2026-12-03):** a **Debt board** page in the lobby: your own gold with each host
  (and when an unpaid cash-out goes public), then every claim heard, worst first, with
  its status explained on hover.
- **Built:** reputation on the host list: "known 12d, paid you 3x" for hosts you've played
  with, and a tooltip with the first-met date, deposits, payouts and debts.

## Phase 4 additions: deterrents the player's own client enforces

- Hosts can bypass rules in their own copy, so protections run on the player's side.
- **Built (a warning, not a limit, by decision):** a popup before any deposit that would
  leave more than 500g with one host, or more than 100g with a host who hasn't paid you
  out yet or that you met in the last 3 days. It also warns about a host that reported
  being short, ledger or signature faults, unsigned entries, or a remade character. Both
  amounts can be changed in Settings; 0 turns them off.
- **Built:** optional auto cash-out. At a balance you choose, autospin stops and a mail payout
  is requested.
- **Built:** a per-host record of first-seen date, deposits, payouts and payout count, which
  will feed the host list.
- Host list shows signed sessions, payouts, unpaid debts, level and first-seen date.
- Opt-in: honest hosts can sign their alts with the same key to share reputation.
  **Built 2026-12-04:** `/gallywix alts on` (or the box on the Gallywix Net page). Each alt's own
  key signs the link, so nobody can claim someone else's character. Host lists use your
  history with any linked character, show levels, and count signed balances.
- Not used: vouching (easy to fake with alts), third-party bonds, hardware IDs (addons
  can't read them; a modified client would lie anyway), required BattleTags.

## Phase 5: public website, run by the owner alone

- **Archive mode:** the owner's own client keeps every signed record it sees, and catches
  up from peers on login.
- **Upload script:** runs on the owner's PC only. When the addon's saved-data file changes,
  it converts the records to a data file and pushes it to the site.
- **Website:** static (GitHub Pages or Cloudflare Pages), with no server or database. It
  checks every signature itself and shows who owes what, payment history and host
  reputation.
- Players install nothing. The site updates when the owner reloads or logs out.
- Settled debts can be pruned from the in-game archive once they're on the site.
- Publishing the site is the owner's step, or needs the owner's explicit go-ahead.
- **Built 2026-12-04:** archive mode (`/gallywix archive on|off|prune`; asks 12 peers for
  everything on login), `tools/upload_site.js` (export once or `--watch`; runs the owner's own
  deploy command if one is set; never prints the saved-data path), and a History section on
  the site that checks every archived record's signature in the browser. Not published.

## Ruled out

- **Guild-only network:** players won't join guilds for gambling.
- **Hidden custom channel:** addon messages are blocked there.
- **Always-online relay characters:** botting, against the rules.
- **Battle.net addon messages:** they only reach Battle.net friends.
- **Encrypting saved data:** the key would sit on the same machine.
- **Companion app for every player:** unnecessary with the owner-run archive.

## Other to-dos (not part of the phases)

- Fixed 2026-12-03: the Anubisath strip text crossed the gold border, and long win lists
  wrapped into the credit panel on several machines (now one line, biggest win first, "+N more").
- Icon audit across all 14 machines (and the lobby tiles/banner) - check every symbol,
  emblem and button icon still resolves on the WoW: Forever client.
- See the new big-win banner in game (needs a 10x+ win on the practice table).
- Done 2026-12-03: house test 5b (the spoofed client now ignores the told max bet too);
  README RTPs show the tuned targets.
- Long runs, 4 million spins each (2026-12-03):
  - Golden Heist 97.99% ±3.8
  - Plague Crew 95.97% ±5.6
  - Hand of the Anubisath 97.41% ±4.4

  All three fit the ~96.3% targets. The rare 10,000x-20,000x wins make even 4 million
  spins too noisy to confirm them more closely; a variance-reduced simulation would be
  needed for that.
- Checked in game 2026-12-03 after a full restart:
  - no errors at login
  - the signing key is made
  - the open-house record is signed
  - the Settings rows fit
- Found in game: WoW: Forever reports no realm name, so names are "Name-". The network's
  name check now allows an empty realm (`tools/test_names.lua`).
- Practice spins checked in game: they play and verify, and nothing on the practice table
  is signed or counted as unsigned.
- Still to see in game: host-list notes and debt flags (needs a second player), and the
  deposit warning popup.

## New machine: Booty Bay Boys: Fully Loaded (2026-12-03)

An original's rules with a Booty Bay theme: Bloodsail sailors on shore leave.
4 reels of 3-5-5-3 (225 ways), a multiplier on every position, win respins, Hot Spots,
Message in a Bottle (expanding ways), Flaming Grog (molotov), coconuts / powder kegs / naval mines,
Shore Leave (5 spins) and Shipwrecked & Loaded (7 spins), the Extra Spin after a round,
Riding the Kraken at 20,000x, Bonus Booster / Big Load / Bigger Load and four buys.

- Choices where the original's public rules are silent: a way pays its positions' multipliers
  **multiplied** (adding them can't make Big Load pay back), and the Extra Spin price is a
  fitted function of how loaded the board is.
- Built: `BootyEngine.lua`, `BootyUI.lua`, its own skin, voices (Bloodsail pirates,
  parrots, gulls, cannon), `tools/sim_booty.lua` + `tools/par_booty.js` (parallel runs),
  `tools/test_booty_quick.lua`.
- Needs a full client restart (new files and textures).
- 2026-12-03, later: heavier innuendo throughout, at the owner's request (Tramp Stamp Anchor,
  Well-Hung Hammerhead, Pearl Necklace, Sailor's Sausage, Hairy Coconuts, Big Stick of
  Dynamite; Pump It Up, Lucky Dip, Coconut Cream; the Extra Spin is "Sloppy Seconds"; big
  wins climb Big Finish to The Motherlode). Icons now match the names, and the buys sit on
  the header plaque like every other machine. Tuned: base ~97% (+/- 5), buys 94-98%.
  Big Load first measured ~100% (no house edge), so its stacking went 0.80 -> 0.81: now
  95.7% (+/- 3.4) over 308,000 spins; Bigger Load 95.2% (+/- 4.6) over 140,000.
- Icon audit of every game (`tools/dump_icons.lua`, and `/gallywix icons` in game reports any
  symbol whose first-choice icon the client lacks): fixed about 15 mismatches (Faire grapes
  were a pumpkin, the Big Splash lure a spyglass, the silver bullet a rock...). In WoW
  Forever only Ivory Scarab falls back (to a near-identical one).
- Icon/backdrop pass 2026-12-08 (harness only, NOT seen in game): real-item icons where the item exists
  (Lava Core, Mr. Pinchy, Westfall Stew, Citrine, Jade, Shiny Bauble, Bright Baubles, Qiraji Idol of War),
  Winter Veil Bell is a bell, Golden Kodo is the gold Sunwalker kodo, no more human skull on the Harvest Golem;
  Kodo, Roulette, Lunar, Booty, Blackjack, Azshara and Smokywood backdrops changed so no two games share one
  and none starts on a bare continent map. audit_polish.js now lists shared icons/backdrops as warnings.
  Check with `/gallywix icons` (reports any first-choice icon the client lacks).
- Buy-confirm popups no longer leave the buy button's tooltip stuck over them (all games).

## Plan to the soft launch (decided 2026-12-03)

Order chosen by the owner:
1. **The 4 remaining Vegas slots:** a hold-and-spin, a 1024-ways game, a 20-line game and a
   three-reel classic (each to the slot minimum standard).
2. **Launch prep:** host/player version check (refuse to play across builds), `/gallywix bug`
   (copyable report), a one-page friends' guide and a zip, a real two-account test.
3. **Table games:** Blackjack, Roulette, Keno, Deathroll + Hi-Lo dice.
4. Website prototype (Phase 5, local only).
After this list, stop and wait for the owner to pick more slots.

## 2026-12-04: tables polished, Blackjack, wave 2 slots (v0.14.0)
- Roulette, Keno and Dice: sounds, voices and visual polish to the slot standard.
- **Undermine Blackjack** (6 decks, 6:5, dealer hits soft 17): dealt card by card (protocol 7),
  the seed revealed at the end of the hand. A reload mid-hand settles the hand on rejoin; a
  refused action rolls back. `tools/test_blackjack_quick.lua`.
- **Firelands 1000**, **Smokywood Sweets 1000** (plus the 500x Super Free Spins) and **Lunar
  Fortunes** (a second hold-and-spin was skipped as a duplicate of Onyxia's Hoard). Each has its skin, icons, voices, anticipation, overlays,
  paytable, sim and quick test.
- Still needs the owner: an in-game look at all four new machines and a two-account test of a
  blackjack hand.

## 2026-12-04, later: blackjack deal fix, Darkmoon Drop (Plinko)
- **Blackjack deals were often 8 seconds late**: the player's reveal could reach the house before
  its SPIN, the house dropped it, and the hand only started on the 8-second retry. The house now
  keeps an early reveal for the SPIN it belongs to, and the practice table's pretend wire delivers
  in send order. Deals now land in 0.3s (`tools/test_blackjack_speed.lua`).
- **Darkmoon Drop** (Plinko, table game): 27 published tables, 8-16 rows x Low/Medium/High, ~99%,
  up to 1,000x. Board, pegs, pockets, history, skin, sounds, voices, test.
- Next, owner-approved: **Japanese pachinko** (start pocket lottery, kakuhen, attacker rounds;
  a common modern spec: 1 in 319, 65% kakuhen, 10-round jackpots). Built below.

## 2026-12-04, last: Darkmoon Drop readability, Blood God Pachinko
- **Darkmoon Drop**: the Darkmoon Island loading screen behind it, a darker board, round pegs,
  pocket numbers bright and outlined on dark pockets with coloured rims.
- **Jin'do's Blood God Pachinko** ("pachinko"): a classic max-type machine. 250-ball tray a bet,
  3-ball start pocket, 1 in 319.7, 10 rounds x 10 x 15, 65% loop kakuhen (Blood Rush, 1 in 39.9),
  100 spins of jitan (Hex Time) otherwise. Hidden math: start-pocket rate 4.8% a shot, attacker 92%.
  ~96%, 500x cap. Zul'Gurub skin, troll and Zul'Gurub boss voices, its own sounds, sim and test.
  Not seen in the live client yet.
- **Pachinko screen** (presentation only, results unchanged): pre-notices, saved-spin icons,
  restarts, super reach, rush upgrade, rush screen. Hint rates are honest and printed on the paytable.

## 2026-12-04, end: pachinko shelved
- The owner shelved Blood God Pachinko ("I have no clue what is going on and how to judge if it's any
  good"). It is out of the addon; everything (engine, UI, test, sim, media, the UI/Voices snippets and
  restore steps) is in `archive/pachinko/` (RESTORE.md). Its media only builds with GK_PACHINKO=1.

## 2026-12-04: security audit fixes
An audit found two ways to cheat and five smaller holes. All are fixed; `tools/test_cheats.lua`
plays each attack against the real code.
- **Taking back a losing spin (fixed).** A modified player client could see the seed (so know the
  result), then rejoin without revealing and get the bet refunded. Now a spin whose seed went out
  can't be taken back: the house sends the seed again after a minute, and after ten minutes it
  counts the bet as lost. A reveal that turns up later is still paid what it won, once ("late").
  An honest player's client re-sends its reveal on its own, so a dropped message costs nothing.
- **Swapping the blackjack seed mid-hand (fixed).** A host could send a new seed chain after
  seeing the player's secret and deal from a seed it picked. Every spin and hand is now pinned
  to the commitment held when it started; a new chain mid-spin is refused and logged.
- **Re-seat messages** no longer wipe a spin in flight. A balance change on a re-seat the player
  didn't ask for is shown in red with the difference and goes on the host's record.
- **Hanging spins** no longer hold the house's max-win reserve forever (ten-minute limit above;
  a blackjack hand left waiting on the player stands, one that never started is handed back).
- **A host that goes quiet mid-hand** (2 minutes) is noted in the log and on its record in
  host lists. It can't be forced to deal; the last signed balance still covers the stake.
- **Trades with items** in them count as purchases, not deposits or payouts, on both sides.
- A spin the player gave up on ("host didn't answer") is kept: if it did reach the house, the
  next click or the late seed finishes it.
- Still a known limit: a host can take a trade deposit and never credit it. The player's own
  trade record and the signed balances are the evidence.

## 2026-12-04: the network finished (v0.15.0)
Everything on the phase lists is built and tested; what's left needs the owner in game:
- Check with two accounts: community invites (does the Join button work, or only the link?),
  how many communities one character can join, whether member lists show the other faction.
- Make the first community ("Gallywix Net 1") and share its invite with `/gallywix invite`.
- A real two-account session: deposit, spin, blackjack hand, cash out, and a net chat line.
- Look at the new Gallywix Net page and the sidebar (one more entry, rows slightly tighter).
- Publishing the website: pick a host and set the deploy command in
  `tools/upload_site.config.json` (made on the first run of `tools/upload_site.js`).

## 2026-12-05: auto-invite, ante retune (v0.15.1)
- **Auto-invite:** a client that may invite to a Gallywix community (leaders, or every member
  if the community allows it) invites addon users online who are in none, one every 20 s;
  the player gets a Join / No thanks popup (No thanks: not asked again for a week). If WoW
  refuses invites not made by a click, it stops after one try and the Gallywix Net page shows
  an INVITE (n) button. `/gallywix autoinvite on|off`. Tested in `tools/test_community.lua` (8).
- **To check in game (two accounts):** does the welcome popup show on a fresh character, and
  does its Join work? Does the automatic invite go through, or does WoW show
  "Interface action failed" once and switch to the button? Does the Join popup's Join work, or
  does the player have to accept in the Communities window?
- **Welcome popup** on first load for a player in no Gallywix community (Join / Not now, a week
  between asks).
- **Community directory** (`/gallywix communities`, COMMUNITIES tooltip): member counts (carried
  on presence records as name:members:canInvite), addon users on the net, inviters, and
  linking players per community, with a health note. Relay nudges: bridge prompts, and a
  leader who is the only inviter online is asked to let members invite. No always-online
  relays (that would be botting); coverage comes from overlapping players. Tested in
  `tools/test_community.lua` (9).
- The Join button now always prints the clickable invite too (a blocked call raises no error),
  and community re-reads are held to one every 20 s in big communities.
- **Payout sweep of every machine** (2026-12-05, ~1-3 million spins each, 14 seeds): all base
  games, buys, Blackjack (97.9%) and the table games (exact odds) match their targets within
  noise, except the **ante / Double Chance modes**: Faire Sweets and Four Winds paid ~92%
  with ante on, about 4 points under the base game (the originals keep the same RTP). Their
  ante scatter weights went 1.55 -> 1.59 and 1.60 -> 1.65, solved from pooled trigger rates
  (low noise) for ~96.5% (free spins with ante: Faire 1 in ~210, Four Winds 1 in ~200).
  Firelands' ante was already right. Mulgore Gold's first high reading (98.1%) didn't hold
  up on fresh seeds (96.2%).
- Worth a long base run some day: Firelands 1000's base game models at ~97-99% (target ~96%);
  free-spin wins are too heavy-tailed to tell from 2 million spins.

## 2026-12-05, later: the addon is Gallywix's Emporium (v0.15.2-0.15.4)
- Commands: `/gallywix` is the main one, `/casino` is the same, and the old `/kettle` and
  `/kettles` still work.
- The addon's name is **Gallywix's Emporium** (AddOns list, chat prefix "Emporium:", docs).
  The folder and toc are `GallywixEmporium`, and the zip is `GallywixEmporium-<version>.zip`.
  The saved-data global (`GallywixKettlesDB`), addon-message prefix, frame names and the
  Goblin Gumbo Kettles slot keep their names, so the network and saved data don't change.
- Saved data lives in a file named after the folder, so the owner's `GallywixKettles.lua`
  saved-data files were copied to `GallywixEmporium.lua` when the folder was renamed.
- If an old `GallywixKettles` folder is still installed, the new addon switches it off at
  login and asks the player to delete it.
- Darkmoon Drop stays at ~99% (owner's call; the common online Plinko tables return 97% to 99%).
- The Blackjack quick test now redeals when a natural ends a hand it needs open (deals come
  from clock-based seeds, so it failed now and then).

## 2026-12-06: trust and transparency (v0.16.0)

From a friend's feedback (max payout, several roulette bets, clicking deathroll rolls, a way
to check spins, "you rigged it / it'll steal my gold" worries):

- **Max payout shown** next to every max bet: host list, your seat, the machine's deposit
  hint, the House page and the max-bet setting. Max bets are scaled to each game's top win, so
  the figure is about the same on every machine.
- **Roulette: up to 10 chips a spin**, one per spot, each its own bet; the spin pays the sum.
  The opt is a sorted comma list. A spread whose combined top win tops 36x gets a lower bet per
  chip (`ns.MaxBetFor`), and the house reserves the real top win for it (`ns.SpinTopX`).
  Sim: every set tested still returns 97.3%.
- **Deathroll: ROLL: BY HAND** makes each of your rolls wait for ROLL or SPIN. Display only:
  the rolls are fixed by the seed, and the button says so.
- **Spin checker** (`Verify.lua`): the last 500 spins kept with seed, secret, commitment,
  picks and levels. CHECK re-runs one and shows PASS/FAIL per step; REPLAY plays it again with
  nothing staked; `/gallywix verify [n]` in chat.
- **Is it safe?** page (`/gallywix safe`): what the addon can and can't do with gold, every
  kept spin re-checked per house, the build fingerprint.
- History lines show the return on what was staked (`paid / cost`).
- New test `test_verify.lua`; tables and house tests extended. Harness only so far: not yet
  seen in game.

## 2026-12-06, later: Gurubashi Brawl (v0.17.0)

A new slot on an original's multiplier-edition rules, reskinned as a Horde-against-Alliance
brawl in the Gurubashi Arena (Short John Mithril's): 5x4, 14 lines, gauntlets that rise into
wild reels and punch the other side for x2-x200, three chests for the 15,000x top win, Arena
Brawl / Grand Brawl free spins with Glory and Champion's Charges, the chest edition's roar,
Bonus Hunt 3x, Haymaker 50x, Champion's Charge 250x, buys 110x / 275x.

- `ArenaEngine.lua`, `ArenaUI.lua`, skin media from `tools/make_media.js`, voices (reused
  clips: pirates, orcs, crowd cheers, anvil hits), `tools/sim_arena.lua`, `tools/test_arena_quick.lua`.
- Tuned (hidden math only): pay scale, reel weights, token and chest rates, the odds of big
  punches per kind of spin, and a wild weight for the Haymaker / Charge spins (the punch odds
  alone couldn't lift those modes to target).
- Harness-tested only so far: not yet seen in game.

## 2026-12-07: spin checker flow, History colours, stake shown (v0.17.1)

From a friend's feedback ("the interface closes every time you run it") and the owner's notes:

- **REPLAY opens the spin check beside the machine.** The main window still steps aside (it
  covers the machine), but a "Spin check" panel docks to the machine's right (left if there's
  no room): the proof, what happened, and the money: game and mode, bet, what it staked (a mode,
  buy or chip spread costs a multiple of the bet), paid, net, your balance before and after.
  BACK TO HISTORY reopens the spin checker on the same page; REPLAY AGAIN; CLOSE or Escape.
- **The replay shows its own bet and balance.** The BET LED shows the record's bet (and STAKED
  when it cost more); the CREDIT LED reads BALANCE THEN and counts from the record's balance to
  where the spin left it. Spinning, changing the bet or the game leaves the replay. A replay away
  from any table now shows the LEDs too.
- **Clicking a spin's line** opens its proof (same as CHECK), which now leads with the bet,
  stake and balance.
- **History colours**: WIN (green, a profit), HIT (amber, paid something but less than the
  stake), PUSH (grey), LOSS (red, nothing paid). The paid amount takes the same colour. Older
  lines are re-coloured when shown (a "LOSS" that paid something reads HIT).
- **What a spin costs**: when a mode or a chip spread costs more than the bet, the BET LED's
  caption reads e.g. "BET x3 = 30s A SPIN". Display only; no math changed (build fingerprint
  unchanged, so it plays with v0.17.0).
- `test_verify.lua` extended (spin check panel, replay LEDs, back to history, colours, stake
  caption); `test_blackjack_quick.lua` accepts HIT. Harness-tested only: not yet seen in game.

## 2026-12-07: one WIN readout through every bonus

Friend feedback: during a bonus the WIN field blinked out at every free spin on most slots
(each machine's StartReels blanked it; it only came back on the next winning spin).

- `UI:ClearWinLED()` (UI.lua) replaces the blanking in all 27 StartReels: a spin started
  inside a play (free spin, respin, tumble round) keeps the play's running total on the LED.
  A new play still starts blank.
- After a slot feature the LED is captioned **BONUS WIN** with the total until the next spin;
  then the caption reads `WIN (last bonus 12g)` for that machine, and hovering WIN shows the
  amount and bet. Table games (flagged `table = true` in `UI.MACHINES`) and spin-checker
  replays don't record one.
  Display only: no math or mechanics changed.
- New test `tools/test_winled.lua` plays a feature on 21 slots (Vault has none) and fails on
  any blank mid-play; on the old code 18 of them blinked. Harness only: not yet seen in game.

## 2026-12-07, later: friend feedback round 3 (v0.17.2)

Display and checker fixes only: no game math or mechanics changed (build fingerprint
unchanged, so it plays with v0.17.0 / v0.17.1 at the same table). Harness-tested only.

- **Bought bonus readout**: the big-win banner's multiple was always of the base bet, so a
  100x buy that paid 120x read "120x YOUR BET". It now reads the multiple of what the play
  really cost ("1.2x WHAT YOU PAID") whenever that is more than the bet (buys and paid modes).
  The cost comes from the spin record (`s.lastSpin.cost`, or `rec.cost` for a replay), via
  `UI.playCost`. Win tiers are unchanged (still on the base bet, as the originals do). The WIN
  tooltip's last bonus also shows what was paid.
- **Plague Crew bonus reels**: the board looked blank because most respins land 0-2 skulls or
  cats on 25 cells, and empty cells drew nothing and nothing moved. Now every cell shows an
  empty slot during the bonus, and each respin spins the free (non-sticky) cells like the base
  reels before the columns land left to right. Same symbols, same order, same results.
- **Spin checker false FAILs**: the seed chain check looked for "spin n-1 at the same table"
  anywhere in the kept list, so after a second sitting (spins numbered from 1 again) it matched
  spins against another sitting's and failed them; CHECK ALL AGAIN couldn't change that. It now
  looks back only at the nearest earlier spin at that table. This is very likely the friend's
  78 of 116 (practice table, several sittings); the spins themselves were fine.
- **Is it safe? loads instantly**: each record keeps its last verdict (`rec.chk`, keyed to the
  build and `ns.CHECKER_VERSION`), and opening the page only reads them. Unchecked spins are
  counted with a prompt; CHECK NEW (n) works out only those, CHECK ALL AGAIN every one, a few
  per frame with a progress line.
- **Paytable headers**: the count columns are labelled (SYMBOLS IN THE CLUSTER / IN A ROW ON A
  LINE / HOW MANY ANYWHERE ON THE GRID) on the 11 games with column headers, and the 3 / 4 / 5
  games say what the numbers mean in the note under the title.
- **Plinko last drops**: newest on top and larger, each in its pocket's colour, older ones
  fading, under a LAST DROPS label.
- Tests: `test_verify.lua` (cached verdicts, CHECK NEW, two sittings), `test_plinko_quick.lua`
  (history colour), `test_winled.lua` (bought readout).

## 2026-12-07, later still: stats, pinned paytable, multi-ball Plinko (v0.18.0)

The owner asked for these three after the friend's feedback. Built on v0.17.2. The build
fingerprint CHANGES (Plinko's engine gained multi-ball), so everyone at a table needs v0.18.0.
Harness-tested only: not yet seen in game.

- **Stats page** (sidebar under History, or `/gallywix stats`): five tiles (spins, staked, paid
  back, net, return %), a won / paid-back-part / paid-nothing line with a win/loss ratio and the
  biggest win, and a per-game table (most played first, paged, hover for details). REAL GOLD and
  PRACTICE are kept apart. Totals live in `ns.db.stats` (Verify.lua: `ns.CountStat`,
  `ns.Stats`, `ns.StatTotals`, `ns.ResetStats`), counted as each spin is recorded and started
  once from the kept spin records, so old saves begin with what they have. RESET (with a confirm)
  zeroes them and keeps the spin records. Sidebar rows are 28 px now so 16 entries fit.
- **PIN on every paytable** (bottom left, all 27): pins the paytable beside the cabinet (right,
  or left if there's no room), where it stays open while you spin, re-shows the amounts when
  the bet changes, and follows you to the next game. UNPIN puts it back over the machine. The
  choice is kept in `ns.db.payPinned`. `UI:TogglePaytable` now wraps each game's toggle
  (`UI:ToggleGamePaytable`) and places the result (`UI:PlacePaytable`).
- **Multi-ball Plinko**: a BALLS button on the header steps 1 / 5 / 10 / 25 / 50 / 100
  (right-click steps back). The opt is `<rows><risk>x<balls>` (one ball keeps the old opt, so old
  records verify the same); each ball costs the bet (`BuyCost`), all balls come from the one
  committed seed stream in order, and the pay is their sum (step type `drops` with per-ball
  paths and pocket counts). `MaxWinX` = balls x edge, so the house sizes the per-ball bet down
  above 1,000x, like roulette chips. Playback draws the first 10 balls along their real paths;
  the rest land straight in the tally (pocket badges `x7`), and the board says so above 10.
  Per-ball return is unchanged (40,000-ball run: 0.987 vs the table's 0.990).
- New tests: `test_stats.lua`, `test_paypin.lua`, `test_plinko_balls.lua`.

## 2026-12-08: new communities go on everyone's list with their join code (v0.18.1)

The owner asked that a community, once found or made, show up on the net's list with its join
code. Built on v0.18.0. Only Community.lua and Lobby.lua change (no game math), so the build
fingerprint is UNCHANGED: v0.18.0 and v0.18.1 still sit at each other's tables. Harness-tested
only: not yet seen in game.

- **Communities list on the Gallywix Net page** (below the online list and chat, which are
  now 10 rows and 11 lines): every Gallywix community the client knows of, ours in gold, with
  members, on-the-net count, health and its join code; JOIN (or LINK, for our own, which puts
  a clickable invite in chat to shift-click into a message). Paged 5 a page. Hover for details.
- **Codes go out as soon as there is one:** anyone who may invite (not only leaders) asks for the
  community's invite links; `CLUB_TICKET_CREATED` re-reads them, so a link made in the
  Communities window is on the net at once. An unlimited link is preferred, a used-up one skipped.
- **One club record carries every community** the sender may invite to
  (`name~code~count,name~code~count`, up to 6). Before, a leader of two communities (as when
  making the next one) kept only the newer one's code on the net. One community still goes out
  in the old single form, so v0.18.0 clients keep hearing it; a v0.18.0 client drops a record
  with two or more entries (its gate wants one). A community missing from the sender's newer
  record loses that sender's code.
- **Heard codes survive a reload:** stored club records (2 days) are put back at login.
- **New community notices:** the first time a client hears of a community (after the first
  minute online) it prints its name, join code and a clickable join; the maker sees "on the
  communities list". A leader whose community has no invite link is told how to make one
  (once a day). `/gallywix communities` lines show the join code too.
- **To check in game:** does `C_Club.GetTickets` return codes for a member who may invite (not
  only leaders)? Does `CLUB_TICKET_CREATED` fire when a link is made? Do the five list rows fit
  above the bottom buttons?
- Tests: `test_community.lua` section 10 (13 checks).

## 2026-12-08: names on WoW: Forever (v0.18.2, on v0.18.1 communities)

First real two-player test in game (the owner and Grizzle Gearbolt): sitting down failed with "No player
named 'Grizzle Gearbolt-'", a seat vanished right after "seated", guild & group search found no
houses, and net chat and the community found nobody. One cause: WoW: Forever has no realm name
(`GetNormalizedRealmName()` is "") and characters are "First Surname" (`UnitName` returns first
name and surname). The addon keyed everyone "Name-" and whispered "Name-", so every whisper
bounced, and the house's bounce handler freed the seat it had just given.

- `Core.lua`: `ns.CleanName` tidies typed or pasted names (spaces, trailing "-", brackets,
  colour codes, player links, case per word). With no realm, a "-Surname" joins the name
  ("Grizzle-Gearbolt" is "Grizzle Gearbolt"). `ns.FullName` is "First Surname" there, "Name-Realm" elsewhere.
  `ns.UnitFull(unit)` reads both names from `UnitName`; `ns.Me()` uses it. Whispers and mail
  go to `ns.WhisperTarget`: the bare name on your own realm. `ns.DisplayName` for status lines.
- `Session.lua`: invite replies match case-insensitively (`ns.SameName`); `/gallywix payout`
  and `/gallywix paid` take two-word names. The "Asked X for a seat" line names the real target.
- `Lobby.lua`: SIT DOWN shows the cleaned name in the box; JOIN explains itself (also when greyed).
- Fingerprint unchanged (no game math touched), but both sides need v0.18.2 for whispers to work.
- `Fair.lua`: `F.ValidName` also takes "First Surname", so net records from Forever names pass.
- `test_names.lua` grew (Classic realm names, a realm-less client, Forever first+surname).
  The harness now routes whispers sent to a bare name. Harness-tested only.

## 2026-12-08: stood up, and the debt board (v0.18.3)

From the first in-game test of v0.18.2 (seating works now):
- Stood up by the host, My table said "not seated - reconnecting" forever. KICK and DEC now
  keep the reason (`s.standReason`) and the page says "not seated - the house stood you up.
  Your balance stays with them: REJOIN to ask for a seat, or cash out." "Reconnecting" is only
  for the wait after a reload. ACC clears it.
- The debt board was right to stay clear (no cash-out was asked for), but it didn't say so.
  Under "Your gold with hosts" it now says a claim goes on the board only after you cash out
  and the host hasn't paid within 3 days. Being stood up with gold owed is not a claim.
- `test_names.lua` section 2b: stood up with gold owed, the reason, REJOIN clears it.

## 2026-12-08: debt board, cash-outs and hosting (v0.18.4)

From the owner and Grizzle Gearbolt's in-game test of v0.18.3. The owner's calls:
- **Every cash-out goes on the debt board at once** (no 3-day wait, no "pending" day). Each claim
  shows how long it has been unpaid ("unpaid 5 min", "unpaid 2 hours", "unpaid 3 days",
  `Board.Ago`), live on the page. Claim body gained a 7th field: when the host mailed it.
- **"Mailed X ago, awaiting receipt"** when the host mails a payout (BAL mpay): the claim keeps
  the statement from before the mail until the player's own mailbox shows a "Gallywix payout"
  mail from that host (`Mail.lua ns.ScanPayoutMail`, `Board.MailArrived`), then clears.
- **Leaving or being stood up with gold there asks for it by mail** automatically, and that goes
  on the board. A player who has left still hears the host's BAL/SIG (`Board.AwayMessage`).
- **Cash out without sitting down:** ASK FOR PAYOUT beside each host under "Your gold with
  hosts", or `/gallywix cashout <host> [mail|trade]`.
- **No hosting while seated anywhere:** sitting at a real table closes your house (refused if
  anyone is seated there or you owe your players anything); opening your house is refused while
  you sit or hold gold at another table. A cash-out asks for the host-signed balance and says so
  when the player's ledger disagrees.
- **The ledger mismatch:** the owner and Grizzle played at each other's houses, so each client booked
  the same trades as its own player-side deposit or payout and Grizzle's house never saw the owner's
  1g. Trades are now tagged (`TRI|dep|amt` before a deposit, `TRI|pay|amt` before a house
  payout); a trade between two players who are each other's host and player is booked by the
  tag, or not at all with a warning. Logs say whether a payout was asked for or sent unasked.
- Old "Name-" records (before v0.18.2) are tidied once on a realm-less client: empty ones go,
  ones holding gold are listed for settling by hand (`Board.TidyOldNames`).
- `/gallywix house paid <name> <copper>` books a payout made in a trade the addon didn't count (to clear the phantom 1g from that night).
- Tests: test_board (immediate claims, times), test_names sections 2b, 7 and 8.

## 2026-12-08: invite links read more reliably (v0.18.5)

The owner saw "Gallywix Net 2 has no invite link yet" while the community already had a
never-expiring, unlimited link. Only Community.lua changes (plus the harness's GetTickets
stub), so the fingerprint and protocol are unchanged. Harness-tested only.

- **The addon can't make a link itself.** `C_Club.CreateTicket` is protected (only Blizzard's
  own Communities window may call it, like creating a community), so the leader makes one
  link once: Invite Members, Expires After: Never, Number of Uses: Unlimited. The addon can
  read links (`RequestTickets` / `GetTickets` / `CLUB_TICKETS_RECEIVED`), and does.
- **Likely cause:** the warning came from the first link list after login or after making the
  community, which can arrive before the client has the links (or before the link was made);
  it then stayed in chat for a day. Now one empty list isn't trusted: the warning needs two
  empty answers (the 2-minute rescan asks again), and it says how to make the right link.
- **A new link is taken straight from `CLUB_TICKET_CREATED`'s ticket info** (and the list is
  read again), and community ids are compared as strings too, in case the event hands one
  over in another type.
- **Best link wins:** never-expiring + unlimited, then never-expiring, then unlimited, then the
  longest-lasting; expired (`expirationTime` is in microseconds, 0 = never) and used-up links
  are skipped. Before, the first usable one won, even a 29-minute one.
- **Feedback:** "Gallywix Net: found the invite link for X (join code ...) and is sharing it"
  when the code is new (warned if the link expires or runs out).
- **`/gallywix invite`** with nothing after it shows, per community, whether you may invite, the
  code being shared and how many links the last list held, and asks for the list again.
  `/gallywix invite <web link>` now takes the code from a pasted worldofwarcraft.com/invite/...
  link (it used to grab "Alliance" from the end).
- Tests: `test_community.lua` section 10 (updated) and 11 (new, 4 checks).

## 2026-12-08: small houses get per-game max bets (v0.18.5)

From the in-game test: a house with 90c at risk and one seat showed "Max bet per seat 0c" and
the player couldn't even play blackjack. The house already checked each bet against that game's
own top win, but it told players one "base" figure (the max bet on a 5000x game) and the player's
client scaled it to every game. 90c / 4999 rounds to 0, so every game read 0c.
- The house now sends the gold it risks on that seat ("seat risk", copper): an equal share of
  the riskable bankroll, less what other seats' spins in flight hold back
  (`ns.HouseSeatRisk`). Every game's max bet is `floor(risk / (MAX_WIN_X - 1))`, the house's
  cap on top, worked out the same way by house and player (`ns.GameMaxBet`, `ns.SeatGameMax`).
  At 90c: blackjack 12c, roulette and dice 2c, every 1000x+ game 0c.
- The house still decides: it refuses any bet over its own per-game sum and resends the limits.
- Wire: seat risk is appended to ACC, SEED, SYNC, LIM and HOST, and to the Gallywix Net "host"
  record. The old base still goes out in its old place. Protocol (7) and build fingerprint
  (3de43000) are unchanged, so v0.18.2 and later sit with it. An older player at a v0.18.5
  house sees the old (rounded) limits; a v0.18.5 player at an older house falls back to base.
- LIM now goes out when the seat risk moves (it used to wait for the base to move, which never
  happened on a small bankroll).
- House page: "Per seat", "Biggest max bet (game)", and a line under it saying which games
  seats can play now (or "All 27 games"), and the next game to open with the per-seat risk it
  needs. The host list shows "N of 27 games" instead of the 5000x max bet.
- `tools/test_smallhouse.lua` (new): 90c house, per-game limits on both sides, a 10c blackjack
  hand, spoofed limits refused, older-house fallback, the playable line.

## 2026-12-08: balances stay in sync, money moves only by agreement (v0.18.7)

From the owner's first live two-player test: his client showed 1g 1s 23c at his friend's house until a
/reload, then the right 1s 23c; his house still listed the friend with a phantom 1g "wants trade".
The owner's rules: a trade or mail counts at a table only when both clients agreed to it first;
anything else is a private trade. Built on v0.18.5. **Protocol 8: the whole table needs v0.18.7**
(the fingerprint changes with it). Harness-tested only: not yet seen in game.

- **Balance sync** (Session.lua `ns.SyncCheck`, `CHK`): the house's ledger is the one it signs
  and pays from, so the player's balance follows it. When a SYNC or BAL disagrees, the client
  waits 3 s for messages in flight, asks again (`CHK`, answered with `BAL|bal|chk|0|lh|lc` and a
  signature), and if it still differs takes the house's figure, prints both, logs them and
  shows "Synced N min ago: the house's ledger says X, this client had Y" on My table for 30
  minutes (`s.drift`, last 20 in `s.drifts`). Checked on sitting down and rejoining (ACC), at
  login (Resume), every 2 minutes while seated or stood up with gold there, and 5 s after every
  trade. Before, a mismatch was printed once and the client kept its own number until a reload.
  A BAL that crossed a spin in flight no longer reads as a mismatch.
- **Agreed transfers** (Session.lua `ns.TradeOffer` / `ns.TradeAccepted`): the giver offers
  (`TRI|kind|amount`; dep, pay, mdep, mpay) and the receiver's client accepts (`TRA`) only if it
  has a table with the giver. A trade is booked only if it matches an accepted offer exactly,
  one way, no items; otherwise both sides print "wasn't counted at the table" and why. The
  house page's TRADE (PAY OUT) is an offer too: no more booking a payout the player's client
  never agreed to. A payout trade that went through unaccepted tells the host how to book it
  (`/gallywix house paid`). The trade window's note says "waiting for ... to accept", "accepted"
  or "Not a table trade: it won't be counted". Offers last 5 minutes and end with a reload.
- **Mail payouts** go out only if the player asked by mail (that amount or more) or their client
  accepted an offer: MAIL on an unasked account sends the offer, and when it's accepted a popup
  sends the mail (mail needs a click). An offline player who never asked gets nothing mailed.
- **Mail collection, however it happens** (Mail.lua `review`): the inbox before and after, and
  gold landing in the bags, decide which deposit was collected: the addon's COLLECT, the mail
  window's Take money, Open All or another mail addon all book it. A deposit with its subject
  changed is booked by sender and an amount the player said they mailed (`MAIL`); other gold
  mail from a player at the house, or from your host, is flagged "isn't booked ... Check it".
  Returned payout and deposit mails are flagged (a returned deposit leaves the "in the mail"
  total), COD mail from table players is flagged. The mail panel says to send table gold with
  its buttons only. Mails the addon sends carry a "please don't change this mail" line.
- **`/gallywix house received <name> <copper>`** books by hand a deposit that reached the house
  unbooked (the counterpart of `house paid`). Both find accounts saved under old "Name-" keys
  or another case, refuse while a spin is in flight, and give pre-ledger accounts a chain first.
- **Per-character records** (Core.lua `ns.PER_CHAR`): saved data is account-wide, so an alt
  used to inherit its main's house (players, gold owed, open state), seat and claims. House,
  seat, cash-out claims and host records now live in `db.chars[name]`; `ns.db` reads them for
  whoever is logged in. Records from before go to the character whose signed statements they
  hold. A renamed character (same GUID) takes its records along, with a warning.
- **Stood up mid-spin**: the spin is kept (`s.cancelled`) and settles when the house resends its
  seed or counts it lost, instead of being dropped (which left the player's balance a bet high).
- **House offline**: a bounced whisper marks it ("The house is offline right now."); no more
  checks for 10 minutes. Still "reconnecting" after a reload, the client asks for its seat
  again every 2 minutes.
- Seat requests: one per player per 15 s reaches the host's popup. Offers above the gold cap or
  in fractions are ignored.
- Tests: `tools/test_moneyflow.lua` (new, 19 cases). The harness's `completeTrade` lets the
  offer and acceptance cross first; `c.db()`/`c.house()`/`c.session()` read the per-character view.

## 2026-12-08: the money audit's leftovers (after v0.18.7, no protocol change)

Harness-tested only, not seen in game. Same protocol (8) and fingerprint as v0.18.7, so it mixes with v0.18.7 at a table.
- A trade that finishes while the HOST is mid-/reload is booked when the house comes back, if its gold moved by
  exactly the agreed amount with the player whose trade window was open. Otherwise the host is shown the exact
  `/gallywix house received` (or `paid`) line.
- A trade PAY OUT waits for the house's ledger before it leaves the player's balance, so a lost acceptance no longer
  shows a payout for a few seconds and then takes it back. My table says "waiting for the house to book it".
- A flood of spins the house must turn down gets 8 answers per 10 seconds, not one each.
- Debt board times (asked, mailed, ages) use the realm server's clock (GetServerTime), the same for every player,
  not each player's own computer clock.
- test_moneyflow: 24 cases (20-24 new).

## 2026-12-08: no "No player named ..." spam when your host is offline (v0.18.8)

From a friend's login (Discord screenshot): still seated at a house whose host was offline, his
chat filled with about a dozen "No player named 'Gallywix Pitboss' is currently playing." lines.
v0.18.7 already paused the reconnect for ten minutes after a bounce, but the error lines still
reached chat: the old filter (Net.lua) deliberately let bounces for your own host through, and
the INV, the net catch-up and every piece of a long net record each bounced on their own.
Built on v0.18.7 plus the money audit's leftovers. Fingerprint and protocol unchanged (any mix of v0.18.7/v0.18.8 can play).
Harness-tested only: not yet seen in game.

- Core.lua: every addon whisper notes its target (`ns.whisperedAt`); one chat filter hides a
  "No player named X" line if we addon-whispered X in the last 10 s (`ns.IsOurBounce`), whoever X
  is: host, seated player or net peer. A bounce from a whisper you typed yourself still shows.
  The `SYSTEM_MESSAGE` event still fires, so the house still frees the seat and the net still
  marks the peer offline.
- Net.lua: queued net whispers to a peer that bounced in the last 30 s are dropped instead of
  sent (a long record goes out in several pieces). The old net-only filter is gone.
- Session.lua: instead of the errors, one line per offline spell: "X is offline. Your seat and
  your N balance there are kept: you'll sit back down when they log in." Any addon message from
  that host (their net catch-up at login, for one) ends the offline pause and rejoins at once
  ("X is back. Sitting back down."), instead of waiting out the ten minutes. Seat, balance,
  cash-out request and debt claim are untouched throughout.
- Tests: `tools/test_offline_host.lua` (new): seated with gold and a cash-out on the board, host
  logs off, player relogs: no error lines in 10 minutes, one note, everything kept; your own
  typed whisper's error still shows; host logs back in and the player is re-seated with the same
  balance. The harness now runs chat filters (`c.chat` holds the system lines actually shown).
## 2026-12-08: house stats, one Stats page for every total

The owner asked for the house's own stats (gold cashed in, cashed out, won or lost as the house)
and for the stats to live in one historical place. Display only: no change to game math,
protocol or fingerprint, so it works at any v0.18.7 table. Harness-tested only.

- **Stats page tabs**: REAL GOLD, PRACTICE and **MY HOUSE**. Stats holds totals over time only;
  what's happening now (balances, who's seated, debts) stays on My table, My house and the debt
  board. `/gallywix stats house` opens the house tab.
- **House totals** (Verify.lua `ns.HouseStats`, kept in `db.house.stats`, so per character):
  counted from the house's own ledger as each entry is written (Fair.lua `F.LedgerAppend` calls
  `ns.OnLedgerEntry`), so they follow the signed books: deposits and payouts count only once
  booked (agreed trades, collected mail, `house received/paid`). Practice tables never count.
  Survives accounts being tidied. The first time, it starts from the open accounts' totals
  (those spins aren't split by game).
- Tiles: SPINS HOSTED, CASHED IN, CASHED OUT, HOUSE NET (bets taken less wins paid), PAID BACK
  (actual return). Lines: house net today and last 7 days (35 days of daily totals kept),
  players served, biggest win paid (who, game, x), and a books check: cashed in - cashed out -
  house net should equal what players hold; a gap is shown in amber with the likely reasons.
- Table BY GAME (spins, wagered, paid out, house net, return, biggest win) or BY PLAYER (spins,
  wagered, house net, cashed in, cashed out, last seen). RESET zeroes the totals only.
- Tests: `tools/test_housestats.lua` (new).

## 2026-12-08: table gold moves by trade only (mail turned off)

The owner spotted that mail collected with the addon off (or on another computer) leaves nothing to
read back: Blizzard keeps no record of collected mail. We looked at making the sender's record
count, with the mail system as the witness (a player's gold mail can only be taken or returned,
not deleted), and at having the recipient confirm. Neither holds against a tampered addon: a
sender's client could claim a mail it never sent, and a recipient's could deny one it took. Only
a trade is seen by both clients at the same moment. The owner's call: **turn off table mail**.
No protocol or fingerprint change (protocol 8). Harness-tested only.

- `ns.TABLE_MAIL = false` (Core.lua). The old mail code stays behind it.
- No DEPOSIT BY MAIL, CASH OUT BY MAIL, house MAIL buttons, mailbox panel or auto-collect
  setting. `ns.MailDeposit` / `ns.MailPayout` refuse with a note to use trade.
- Every cash-out request is by trade: the button, the cash-out popup (no By Mail), auto cash-out,
  leaving or being stood up with gold, `/gallywix cashout <host>` and the debt board's ASK FOR
  PAYOUT. A "mail" CASH from an older client is booked as a trade request.
- Older versions: a mail-deposit or mail-payout offer (TRI mdep/mpay) isn't accepted, so an
  older house can't mail a new player. An older player who mails a deposit anyway: the house is
  told (MAIL), the mail is flagged in the inbox ("RETURN it, or keep it and book it with
  /gallywix house received NAME AMOUNT"), and collecting it books nothing.
- A payout mail that comes back now names the command that puts it back on the balance.
- "Is it safe?" page: "Table gold moves by trade only" replaces the mail entry.
- Tests: `tools/test_nomail.lua` (new). test_moneyflow and test_house run their mail sections
  with mail switched back on; test_protect expects a trade request.
- The guide HTML is updated; the PDF needs reprinting with Edge on the owner's PC.

## 2026-12-08: Gadgetzan Deathroll, player vs player (harness only)

The owner asked for a multiplayer deathroll.
Game id `pit`: PitEngine.lua (rules, payouts), Pit.lua (wire prefix GWPIT, house and player
sides), PitUI.lua (the cabinet), tools/test_pit_quick.lua, tools/sim_pit.lua.

- 2 to 8 seats, Last Man Standing (heads-up pays 2x) or Sudden Death (first 1 loses, the rest
  split the pot). Rail bets on Last Man rounds (the owner chose "even split, add rail bets").
- House rake 0-3%, default 0, shown before sitting and signed into the lock (the owner approved).
- Fairness: group commit-reveal among the seats; the house signs the lock (terms, every
  commitment, every rail bet); secrets go out only when all are in; every client plays the round.
  Chose commit-reveal over reading /roll lines: it needs no group, no chat parsing (Forever's
  "First Last" names), and the result is the same on every client by construction.
- Money: ledger kinds pits (stake), pitb (rail bet), pitw (winnings), signed and countersigned like
  every entry; each player's client checks them against its own result and freezes the pair
  (ns.DisputeMark) on a wrong or missing one. Locked pots count as owed (ns.PitHeld).
- Known limit: 3+ seats, a dishonest house plus two colluding seats can drop one seat to redraw a
  losing round (costs that seat's stake). Heads-up is immune.
- New game, so the build fingerprint changes: the whole table needs the same build.

## 2026-12-08: security checklist audit (harness only, no protocol change)

The owner's addon-security checklist, checked point by point (issue #8). Most of it the design
already covers; two hardening fixes:

- **Numbers off the wire are strict.** The game's Lua 5.1 `tonumber` also reads "nan", "inf", hex
  and exponents (the harness's Lua 5.3 already refuses "nan" and "inf", so it never showed). A NaN amount passes every `<`/`>` check (they're all false) and then sits in the
  saved data: a player's `CASH|nan` put a NaN cash-out request on the house's books. The files
  that read addon messages (Session, House, Board, Net, Pit, Dispute, TradeWatch, Community) now
  use `ns.WireNumber` (Core.lua): plain decimals only, finite, within 2^53.
  A CASH whose amount or id is there but isn't a number is now ignored (before, an unreadable
  amount counted as "cash out everything").
- **Message shape checks on every prefix.** GWKETTLE, GWDISPUTE, GWPIT and the trade watch drop
  anything that isn't a string of at most 255 bytes (`ns.MAX_WIRE`). Seat messages from a house
  (ACC, SEED, BAL, SIG, ...) are accepted only by whisper; before, the sender was checked but not
  the channel.

Checked and already in place: the server stamps the sender on every addon message, and every
handler checks it against the seat, house account or asked-for key; nothing runs received text
(no `loadstring`/`RunScript` anywhere); no game reads `/roll` chat (dice, blackjack and Deathroll
use commit-reveal); `math.random` only animates, or feeds secrets that are hashed and combined
with the other side's committed secret; gold is booked only from the trade window
(`GetPlayerTradeMoney`/`GetTargetTradeMoney`, items checked, "Trade complete" from the client)
after both clients agreed (TRI/TRA), and table mail is off; saved balances are never the last
word: the other side's signed ledger is compared at every rejoin and balance check, and a
mismatch freezes the pair. `Libs/` holds only the project's own SHA-256 and Ed25519 (no Ace3 or
LibStub); there is no `.pkgmeta` and no CI, so nothing to pin yet.

New checks: `tools/test_wire.lua` (the above), and `tools/check_limits.js`, preflight check 2b:
WoW's Lua 5.1 won't load a file with a function using more than 60 upvalues, and the harness's
Lua 5.3 allows 255, so the harness can't catch it (most today: 41).

Known limits: the signing key's seed lives in SavedVariables, so any other addon the player
runs (they share one Lua environment) or anyone with a copy of the WTF folder can sign as that
character. Don't share SavedVariables files.

## 2026-12-08: the rest of the changes since v0.18.8 (for v0.19.0)

These were merged without their own entry here; listed so the changelog is complete. All
harness-tested only, not yet seen in game. With the 32-bit strip fix and Gadgetzan Deathroll
the build fingerprint changes, so the whole table needs v0.19.0 (protocol stays 8).

- **Balance and cash-out request are separate** (Session/Board/House). A balance stays with the
  host until the player asks; leaving or being stood up asks for nothing, and the old "auto
  cash-out" is now a **cash-out point** that only stops autospin. Cash-out is manual only and
  works unseated and while the host is offline: `CASH|amount|mode|id`, the host's signed receipt
  `CACK`, resent until confirmed, the house asks every account holder (`CQ`) when it comes online,
  part payouts leave the rest requested. `/gallywix cashout cancel <host>`, and
  `/gallywix cashout confirm <host>` to accept a host's lower figure. My house shows BALANCE and
  CASH-OUT ASKED apart. (`test_cashout`)
- **Freeze on disagreement ("Option C").** Books that still differ after a quiet re-check freeze the
  pair on both sides (`DSP`/`DSPX`): no spins, deposits or payouts until both accept a correction or
  both books agree.
- **Corrections are settlements.** `/gallywix house paid|received` and the BOOKS window's Credit and
  Debit send an offer (`ADJ`); booked only after the player's addon accepts (`ADJA`), then booked
  (`ADJB`) and acknowledged (`ADJK`). A rejection (`ADJR`) stays disputed on both sides.
  (`test_plaintrade`)
- **Dispute resolver** (Dispute.lua, DisputeUI.lua, prefix `GWDISPUTE`, `/gallywix dispute <name>`,
  BOOKS buttons on My table and each My house row): both books exchanged, chain-checked and lined
  up. An automatic fix runs first (unagreed house entries reversed, agreed-but-unbooked trades
  added), accepted by the player's addon only if it computed the same fix; anything else is a manual
  proposal. (`test_dispute`)
- **A cancelled trade calls off its DEPOSIT/PAY OUT offer** on both clients; no ACCEPT TRADE button.
- **Trade helper**: the agreed gold goes in only after the other addon accepts, only into the same
  trade window, and is read back; **REFILL** if the client didn't take it; a warning when the other
  side puts in a different amount; a trade-range check; **PAY NEXT** on My house. (`test_tradefill`)
- **Trade watch** (TradeWatch.lua, prefix `GWTRADEW`): a signed note when the other addon goes silent
  or offline mid-trade; evidence only, never books or freezes. `/gallywix flags [name]`.
- **Debt board hardening**: claims under an older host key still count ("host changed key"), unknown
  keys show as "other key"; claims live 30 days and renew daily; the newest statement wins across
  the net; relayed keys never replace first-hand ones; known peers are never evicted by strangers.
  **Delivery tracker**: "seen by N Gallywix Net members; the host's addon has (not) confirmed it".
  (`test_boardsec`)
- **MAX BET** only offers stakes the balance pays for (roulette chips, Plinko balls, mode prices).
- **Net chat**: long messages wrap (up to 480 characters, sent as up to 3 lines), your own lines show
  in your chat window, `/gallywix netchat on|off`.
- **Faction and realm**: communities and houses on another faction (or realm, where known) are hidden.
- **Community JOIN** no longer calls a protected function: it prints Blizzard's clickable invite and
  shows the join code to copy.
- **32-bit strip fix**: eight slots built different reel strips in game than the harness tuned (the
  harness wraps at 32 bits). The shuffle now wraps on purpose in both. Fingerprint changes.
- **Win models**: your character, the machine's NPC or creature (with fallbacks) and a spell effect on
  big wins and bonuses; Settings box and **PREVIEW WIN EFFECTS**. Cosmetic.
- **Busy-house rehearsal**: Settings > REHEARSE A BUSY HOUSE, 4 to 40 bot seats against a pretend house
  in your own client. (`test_sim`)
- **Icons and backdrops**: real-item icons and one backdrop per game, with fallbacks. Cosmetic.
- **Docs**: README, FRIENDS_GUIDE (with the safety notes from the threat model), the addon README,
  the guide HTML, the slash-command help and the "Is it safe?" page brought up to date. The guide PDF
  needs reprinting on the owner's PC.

## 2026-12-08: signing keys and message limits (PR #20, harness only)

Issues #11, #12 and #14. No protocol or fingerprint change, but Keys.lua is a new file: a full WoW
restart is needed. Not yet seen in game.
- `/gallywix rotate-key` (once a day), `rotate-key revoke` (now, for a leaked key), `confirm`
  (whisper your key to your partners, which settles a contested key) and `cancel`. The old key
  signs a handover; balances, debts, disputes and cash-outs never change; old signatures stay valid.
- Two handovers from one old key: "signing key contested" and money with that character freezes
  until they show their key. A key change with no handover: "new key, unverified" for 30 days.
  "rotated key" in host lists and on the debt board.
- The seed stays out of GallywixKettlesDB while the game runs and is written back at logout. New
  keys get extra randomness.
- "Is it safe?" has a new card: keep your saved data to yourself.
- Inbound message gate per sender: partners 40/s (burst 400, delayed, never dropped), known
  characters 12/s (burst 200), strangers 4/s (burst 40), 120/s shared, then a 600-message queue.
- Docs (README, FRIENDS_GUIDE, guide HTML) describe all of this. The guide PDF needs a reprint.

## 2026-12-08: harness blind spots (#2, #15, #27; harness only)

- Net member list: the class colour and "Level N <class>" tooltip were always blank, because
  `local _, class = UnitClass and UnitClass("player")` keeps only the first return value. Fixed
  in `Community.lua C.AnnounceHere`; `test_community` checks the class token.
- `tools/check_syntax.lua` reads its file list from the `.toc`, so the 14 files it skipped
  (Libs, PitEngine, Models, Net, Board, Community, Keys, Sim, PitUI, Dispute, DisputeUI,
  TradeWatch, Pit) are checked now.
- `tools/run.js` holds `string.format`'s `%s` to Lua 5.1's rule, so a nil there fails in the
  harness as it would in game. No suite tripped it.

## 2026-12-08: v0.19.0 released (everything since v0.18.5)

The release build. `## Version: 0.19.0`. Protocol stays 8; the build fingerprint changes (the
32-bit strip fix and Gadgetzan Deathroll), so **everyone at a table needs v0.19.0**: no v0.18
build can sit with it. Harness-tested only: none of it has been seen in game yet.

What's in it, in order (each has its own dated section above):
- Balances stay in sync and money moves only by agreement (v0.18.7, protocol 8), then the money
  audit's leftovers and the offline-host bounce fix (v0.18.8).
- House stats on one Stats page; table gold by trade only (mail off).
- Gadgetzan Deathroll, player vs player (2 to 8 seats). The house can't be sent a Deathroll
  "spin" (`ns.Spin` refuses pvp games, PR #23).
- Security checklist audit: strict wire numbers, message shape checks, Lua 5.1 upvalue check.
- Separate balance and cash-out request, freeze on disagreement, corrections as settlements, the
  dispute resolver, trade helper and trade watch, debt board hardening, the 32-bit strip fix,
  win models, the busy-house rehearsal, icons and backdrops (see "the rest of the changes").
- Signing keys hidden at runtime, `/gallywix rotate-key`, the inbound message gate (Keys.lua is a
  new file: fully restart WoW after installing).
- Gadgetzan Deathroll gets a win model (Plugger Spazzring, then Kebok), so test_models passes.
- Docs brought up to date. The guide PDF in the zip still needs reprinting with Edge.

## 2026-12-08: debt board, forged claims under a passed-on key (#25, #26; harness only)

- A claim or answer that checked out only under a key a third player passed on can no longer
  outrank one checked under the character's own key. Before, someone could answer our key
  request for a player with their own key, send a forged claim "from" that player numbered far
  ahead with balance 0, and the player's real claim was refused from then on: the debt read
  "settled" on every board that hadn't met the player first-hand. `Net.lua accept` now lets a
  first-hand record replace a second-hand one whatever its number; claims, rebuttals and
  disputes remember which they were (`direct`). `tools/test_netforge.lua`.
- Broken pieces of a long net message (piece 0, zero pieces) are dropped instead of raising a
  Lua error.
- No protocol or fingerprint change: mixed v0.19.0 tables are fine.

## 2026-12-08: the addon is Bilgewater Casino (v0.20.0, harness only)

The owner renamed the addon so a search for it says "casino". Gallywix (Trade Prince of the
Bilgewater Cartel) stays as a character: the Goblin Gumbo Kettles wild, the practice house,
voice lines and lore. Everything above this section is history and keeps the old names.
- Name **Bilgewater Casino**; folder, .toc and zip are `BilgewaterCasino` /
  `BilgewaterCasino-<version>.zip`. The .toc notes say it's a casino and gambling addon.
  Chat prefix "Bilgewater:".
- Commands: `/bilgewater` and `/casino`. `/gallywix`, `/kettle` and `/kettles` are gone.
- Saved data `GallywixKettlesDB` is now `BilgewaterCasinoDB`. **No migration**: the only
  installs were test installs and the owner chose to start fresh (old ledgers, balances and keys
  are left behind in the old file).
- Addon-message prefixes `GWKETTLE`/`GWDISPUTE`/`GWPIT`/`GWTRADEW` are now
  `BWCASINO`/`BWDISPUTE`/`BWPIT`/`BWTRADEW`, and every signed text tag `GALLYWIX-*` (ledger,
  net records, keys, alts, pit, disputes) and `GWCASH`/`GWFLAG` is now `BILGEWATER-*` /
  `BWCASH`/`BWFLAG`. Protocol number stays 8, but **the whole table needs v0.20.0**: older
  builds can't hear the new prefixes at all.
- **Gallywix Net is Bilgewater Net.** Communities count when their name starts with
  "Bilgewater" (new ones are suggested as "Bilgewater Net 1", 2, ...); a community still named
  "Gallywix..." is no longer read, so rename it in the Communities window.
- Frames, popups and the slash global start with `Bilgewater`/`BILGEWATER`. Mail subjects are
  "Bilgewater deposit"/"Bilgewater payout". The website reads `BILGEWATER_DATA`/`BILGEWATER_DEMO`
  (demo data re-signed with the new tag).
- At login an old `GallywixEmporium` (or `GallywixKettles`) folder that is still installed is
  switched off, with a message asking the player to delete it.
- The guide HTML is renamed `docs/BilgewaterCasino-Guide.html`; the PDF was only renamed and
  still shows the old name until it's reprinted with Edge on the owner's PC.
- The GitHub repository is renamed `sk00ks/BilgewaterCasino` (owner's choice); GitHub redirects the old URL.

## 2026-12-08: cash-out receipts and the host-offline warning (harness only)

The owner asked that a cash-out request always says whether the host got it.
- **Received:** when the host's addon signs its receipt (CACK) the player is told once,
  in green: "<host> received your cash-out request for X (their addon signed a receipt)".
- **Not received:** if our whisper to the host bounces, or no receipt comes back within
  `B.ACK_WAIT` (8 s, the host is online but its addon isn't answering), the player is warned:
  the host looks offline, how many Bilgewater Net members are online (signed presence
  records, not counting the player or host; one person can play several characters), and that
  the request is kept and goes to the host as soon as their addon is heard from. A warning
  only: nothing is blocked. When the receipt arrives later the player is told.
- **Relayed when possible:** besides the existing resend (B.Heard, the host's CQ at login),
  the request now also travels along the net. The player's claim (owed:<host>, signed with
  the player's own key) carries the request; a host whose addon never got it takes it from the
  claim (`ns.HouseNetCash`, only under the player's first-hand key, only a request id it hasn't
  had or closed, so a replayed claim can't bring one back) and answers with its signed receipt
  both by whisper and as a net record `rcpt:<player>` (body id~amount~sig, 7 days). Only the
  player it names uses it, through `B.CashAck`, which checks the signature under the host's
  own key. So host and player never need to be online at the same time.
- **Debt board:** a new column "HOST GOT IT?" per claim: "yes, signed" (the host's own key
  signed a receipt for exactly that id and amount), "not yet", or "signed, unchecked" when the
  claim's key isn't confirmed as the host's (a made-up claim can carry its own key and its own
  receipt, so it never shows "yes"). The player's own rows say "the host received it (signed
  receipt)" or "host offline, not received yet (N net members online; relayed when possible)".
- No protocol or fingerprint change. Older clients ignore `rcpt:` records (the net only passes
  on kinds it knows). New saved field: `account.netRcpt` (optional). Suite: `test_cashreceipt.lua`.

## 2026-12-09: dispute resolver and trade watch message checks (harness only)

An audit of the BWDISPUTE and BWTRADEW handlers (`tools/test_dispute_input.lua`).
- **Automatic corrections need our own book too.** When the books aren't frozen, the player's
  addon took an automatic correction that undoes an entry on the house's book without asking,
  even if that entry was only in the copy the house sent. A house could put a made-up deposit
  in that copy and take gold off the player's balance with no popup. Now an undone entry is
  taken automatically only if the player's own book has the same entry (count and chain hash);
  otherwise the usual Accept/Reject popup comes up. Frozen books keep their rule (the fix must
  end at the player's own figure).
- **Times from the other side can't break the window.** A trade or entry time that `date()`
  can't show (negative, fractional, past 2038) from a partner, or a trade flag's time from a
  partner or Bilgewater Net, made a Lua error in the dispute window, the automatic check, the
  My table line and `/bilgewater flags`. They now show as "?".
- **Trade flags:** only a table partner (or someone our own flags name) can send us a flag
  about a trade; a stranger's could push real ones out of the 60 we keep. Only the person a flag
  is about can confirm getting it (the id is on Bilgewater Net, so anyone could stop delivery).
- **No double books:** a second request for our book while the first is still being sent no
  longer queues the whole book again.
- No protocol or fingerprint change, no new saved fields.

## 2026-12-09: house seat fixes (harness only, no protocol change)

- **No seat without the host:** a SPIN from an account that isn't seated sits it down only if
  it has gold on the books (or auto-seat is on), the same rule as a seat request (INV). Before,
  an account with nothing in it could take a seat back by spinning, without the host's yes.
- **An old build's mail note opens no account:** with table mail off, `MAIL|<amount>` is only
  a note to the host. It no longer creates an empty account, which let anyone whisper
  MAIL then SPIN to take a seat (and count as a table partner at the message gate). Junk
  amounts are ignored.
- **CLEAR SETTLED keeps money records:** an account in dispute, or with a forfeited spin a late
  reveal can still win, is no longer cleared.
- Suite: `test_houseseats.lua`.

## 2026-12-09: correction popups only from our own hosts (#29, harness only)

- A balance correction (ADJ) now shows its popup only from our seat's host, a host that holds
  our gold, or a host whose signed statement we keep on the debt board (one we cashed out from
  in full can still offer a positive correction). Anyone else's is logged, at most once a minute
  per sender, and saves nothing. Before, any character could whisper one and get a popup that
  read like free gold (accepting it booked nothing).
- Found on the way: the "does this player hold our gold" check treated a zero balance as yes
  (0 is true in Lua), so every character counted as our host. It now compares the amount. That
  check also guards a negative correction from a host that holds nothing (now refused, as
  intended) and which trades open the table's trade panel (a private trade with someone we have
  no table with no longer does).
- No protocol or fingerprint change, no new saved fields. New suite `tools/test_adjstranger.lua`.

## 2026-12-09: say plainly what's public (#13, part; harness only)

- **Link my characters** (and `/bilgewater alts on`) now says it signs and posts every character
  on this account, both factions, to Bilgewater Net. FRIENDS_GUIDE says the same.
- `tools/export_site.js` (and so `upload_site.js`) prints a note that the exported debt board
  lists character names, and that publishing the website makes that list public.
- **The /say beacon is gone** (owner's call): the SAY HELLO button, `/bilgewater beacon` and the
  listener that whispered back to anyone saying the "[Bilgewater Net]" tag. It advertised a
  gambling addon in public chat and let anyone list nearby users. Communities, guild, group,
  friends and past tables still find players. The guide PDF needs a reprint.

## 2026-12-09: luacheck for leaked globals (#6, tooling only)

- `.luacheckrc` at the root: `luacheck BilgewaterCasino` from the repo root is preflight check 2c.
  It allows only the globals the addon may set and reports any other global write. WoW API
  reads (113) and unused-variable style warnings are ignored as the 2026-12-09 baseline (about
  270 of them, none a bug found so far). `Libs/` is excluded (generated).
- Cloud sessions install it with `apt-get install lua-check` (1.1.2). The owner's PC needs it
  once too (LuaRocks, or the Windows binary from the luacheck releases), or check 2c is cloud-only.

## 2026-12-09: one polish standard for every game (harness only)

The owner asked that every game be held to the same standard for models, emotes, voices,
sounds, backdrops and spell effects, and picked the look-changing options (host at the
machine, new effects).
- **The host.** Each machine's NPC stands beside the cabinet (right side) the whole time:
  it welcomes you with its hello line, plays its feature move on a bonus trigger, reacts to
  big wins and bonus totals there (the banner then shows no second copy), laughs at some
  lost table hands and claps some won ones, and waves on goodbye. Off with the models
  setting or `/bilgewater models host off` (`db.noHost`, optional field).
- **Moves per moment.** NPCs have their own animation lists for hello, feature, win, total,
  lose and bye (Models.lua `npc(..., style, own)`); your character shouts and points at a
  trigger and applauds then bows at a total. Standard emote IDs; a model without one stands.
- **Effects.** 35 more classic-era spell effects (community listfile FileDataIDs). Every
  machine has a bonus effect nobody else uses and its own 5-step big-win ladder by theme;
  a missing effect falls back (`FX_FALLBACK`) to one of the original 17, then the shared
  tier effect.
- **Models.** A second display ID for the 14 NPCs that had one (mangoszero creature_template);
  Deathroll's host is Marin Noggenfogger. `/bilgewater models` loads every display ID and
  effect in a hidden frame and prints what this client lacks.
- **Sounds.** At least 3 lines in the first group of hello/feature/bigwin/bye for every
  game (the same characters' own lines; a file the client lacks is skipped), more theme cues
  for Blackjack, Roulette, Dice and Azshara.
- **Look.** A burst in each game's colours on bonus overlays and big-win banners
  (`SKINS[game].burst`, `FX.ThemeBurst`); glint/dust ambients for Roulette, Blackjack and
  Dice; fallback backdrops for six games.
- `audit_polish.js` checks the burst and the tables' lose cue, and lists the standard's open
  items (single display ID, thin voice groups, few theme cues, shared bonus effect, no fallback
  backdrop) as warnings. None are open now.
- Cosmetic only: no protocol or fingerprint change. None of the new IDs is seen on Forever yet.

## 2026-12-09: all rights reserved licence (no code change)

- New `LICENSE` (copy in `BilgewaterCasino/LICENSE.txt`, so it ships in the release zip):
  copyright sk00ks, all rights reserved. Personal play and reading the code are allowed;
  redistribution, modification and reuse need written permission.
- Exceptions listed: Inter and Montserrat fonts (SIL OFL 1.1), vendored agent skills in
  `.claude/skills` (their own licences), npm packages. Blizzard's names and game content are
  excluded; the add-on only refers to them in the client.
- `.toc` gains `## X-License: All Rights Reserved`; `tools/package.json` licence field is now
  `UNLICENSED` (npm's word for "not open source") instead of npm's default ISC.
- No Lua changed: fingerprint and protocol unchanged.

## 2026-12-09: trade flags need proof, name their reporters, and can be answered (harness only)

- The "(N trade flags)" tag added up the running totals Bilgewater Net records claimed, and one
  Net member could claim up to 100,000 about anyone. Each reporter now counts once.
- **Proof of a trade.** TRI (offer) and TRA (acceptance) now carry the sender's signature over
  "BILGEWATER-TRADE|signer|to|cmd|kind|amount|time". A flag carries the flagged player's last
  one to the reporter, and on the Net it counts only if that checks out under the flagged
  player's key, names the reporter, and is within a day of the flag. So nobody can flag a player
  they never traded with, or reuse someone else's proof. Unproven flags are kept and listed by
  `/bilgewater flags <name>` as "not counted". Older clients send no signature (their flags
  show unproven) and ignore the extra fields, so ns.PROTOCOL stays 8.
- **Reporters named.** The tag reads "(flagged by you, Grizzle +2)": only proven reporters.
- **Answers.** `/bilgewater flags answer <name> <text>` posts a signed "flagre:<reporter>"
  Net record (100 characters) shown beside that reporter's flag everywhere it's listed. Older
  clients don't pass it on.
- Net copies of other players' flags are kept forever, as before (owner's call, 2026-12-09).
- No protocol or fingerprint change. New saved field tradeFlags.answers (defaulted in db()).

## 2026-12-09: watch a seat from My house (harness only)

- A spyglass on each My house row watches that seat. The host's client already works out every
  spin at its house (House.lua `resolve`), so while a seat is watched it fires `HOUSE_SPIN`
  with a display copy (bet, stake, result, balance before and after, a deep copy of the result)
  made after the books are written. The machine plays it like a spin-checker replay, with
  "THEIR BET" / "THEIR BALANCE" on the LEDs, and a panel docks beside it (seat, balance, spins,
  house net, last spin).
- Display only: nothing is sent, no balance or ledger changes, and nothing on the panel or the
  machine acts for the seat. Your own play comes first: a spin that lands while the machine is
  busy waits (only the newest; the rest are counted on the panel). Your own spin, a bet change,
  another game, a spin-checker replay, closing the machine, Escape or STOP WATCHING ends it.
  `ns.HouseWatching` is session-only, not saved.
- Not for Gadgetzan Deathroll (player vs player, not banked by the house) or practice tables.
- No protocol, fingerprint or SavedVariables change. `tools/test_watch.lua` covers it.

## 2026-12-09: polish round 2 (harness only)

The owner's list from the polish pass and issue #30, with his leaderboard choices.
- **Your race's voice.** When your character cheers or laughs on the big-win banner, your
  race and sex's real /cheer or /laugh plays once (eight classic races; `Models.RACE_VOICE`,
  listfile IDs, unverified on Forever). Off with Sound or Voice lines off.
- **Icons.** The 20 icons that two games shared (and Bigglesworth's twin) each got their own
  first choice; the old icon stays as a fallback. Symbols are cosmetic: no fingerprint change.
- **Sparkle.** Every third sparkle is the client's own star (`Interface\Cooldown\star4`,
  additive, `FX.Stars`).
- **Alert sounds** (`FX.Alert`, Sound off silences them, one per kind every 3 s): ready check
  when a deposit offer reaches your house, raid warning when a table's books disagree and it
  freezes (both sides), level-up on a top-tier win.
- **My house seats.** A round portrait (the real one for anyone this client can see, else the
  class circle once seen, else a blank), the name in class colour, a status tick (seated,
  spinning, frozen) and a live bar: the seat's spins against the busiest seat's, green while
  the house is up with them, red while down.
- **Deathroll.** Each seat shows its player as a model when this client can see them; a 1
  knocks them down and holds the last frame of the death animation (`SetSequenceTime`; the
  looping dead pose where the client lacks it); the seat keeps a red glow for the round; the
  winner cheers.
- **Trade helper.** A coloured status line (AGREED, WAITING, CHECK IT, STOP, NOT COUNTED);
  beside the trade window on whichever side has room, else under it, clamped to the screen.
- **Equity curve.** CURVE on the Stats page: running net over the spins kept on this PC, by
  side, as green/red columns.
- **Leaderboard** (LEADERS tab), on figures both sides signed. The owner asked (2026-12-09) that
  it count only what a house signed, and made it a standing rule: only secure, verifiable
  designs, nothing one client can manipulate (root AGENTS.md). Each house/player pair is counted
  on both sides from the ledger they share, as each entry is written (`lbt` on the house's
  account and in the player's hostStats: entries c0+1..lc, spins, bet, won, best). Houses publish
  `lbh` (per player), players `lb` (per house, plus show/nonet/off); a pair counts only when
  both records name the same stretch and the same totals, and the board keeps the last agreed
  figures. A gap in one side's book restarts its count; the other side follows forward from
  its own kept ledger, so history can be dropped, never added. A house and a player lying
  together could still agree on fake figures. New file `Leaderboard.lua` (needs a full WoW
  restart). Settings `db.lb` (players are listed unless they untick it).
- Older clients don't know `lb`/`lbh` and simply don't pass it on. No protocol or fingerprint change.

## 2026-12-09: a key revoke disputes records, never erases them (#44, harness only)

- Every key a character has had keeps verifying what it signed, for good, revoke included.
  `F.RevokedAt`, `F.OldKeyCounts` and the claim field `revokedKey` are gone, the list of old
  keys (`pins[name].changes`) is never trimmed, and a revoke carries no "revoked at" time that
  could be backdated to wipe countersigned payments off the debt board.
- **Denials.** `/bilgewater deny` lists debt-board records signed under one of your old keys;
  `/bilgewater deny <name> <entry> [reason]` publishes a signed `deny:<other>` Net record. A denial counts
  only when it checks out under your first-hand key and names an older-key record. A denied
  record shows as "disputed" with your reason, never as unpaid or erased.
- Fix: the host's debt-board answer now carries the key that actually signed the player's
  countersignature (saved with it), so newcomers still see "answered" after the player changes
  key. Before, it named the player's current key and failed after any honest key change.
- No protocol bump (ns.PROTOCOL stays 8): older builds ignore the new `deny:` kind.
  `tools/test_denials.lua` covers it.

## 2026-12-09: only the character can change their own key (#45, harness only)

- A peer switches a character's signing key only on the character's own word, which the WoW
  server stamps: a KR whisper, their keyrot Net record whispered by them, or their key shown
  first-hand (seat, trade, KC, NK answer) that matches a handover it holds.
- A handover passed on by anyone else is checked (both signatures) and kept as pending:
  "key change pending, unconfirmed" by the name, and the peer asks the character for their
  key. It changes no pin, starts no contest and freezes nothing. Net records signed by a
  pending key are held until the character answers.
- A stolen old key can no longer move an identity or freeze tables from afar. Only two
  different handovers from one old key whispered by the character themself (their account,
  not just their key) still mark them contested and freeze money with them. The "a second
  rotation within a day, passed on" contest is gone. The owner's alarm is unchanged.
- No protocol bump (ns.PROTOCOL stays 8); new saved field `pins[name].pending`.
  `tools/test_keys.lua` sections 7 to 7d cover it.

## 2026-12-10: key-vault wording matches what it protects (#46)

- The Fair.lua comment, the "Is it safe?" page, the README and the addon's AGENTS.md now say
  the key vault hides signing keys from casual reads only. WoW can't stop an addon written to
  steal them (one that loads first and wraps shared functions, or one that copies them at
  logout). The recovery is `/bilgewater rotate-key revoke`, then `/bilgewater deny`.
- Text only: no code, protocol, fingerprint or saved-data change. The optional hardening in
  #46 (local copies of shared string functions) is not done; it would only help against
  addons that load after this one.

## 2026-12-10: v0.21.0, a test build (everything since v0.20.0, harness only)

`## Version: 0.21.0`. Protocol stays 8 and the build fingerprint is unchanged (`fa232a00`, the
same as v0.20.0), so v0.20.0 and v0.21.0 can sit at one table. Update anyway: most of the fixes
protect whoever has them. Harness-tested only; none of it has been seen in game yet, so it
ships as a pre-release.

What's in it, in order (each has its own dated section above):
- Gold safety: cash-out requests say whether the host received them (signed receipts, relayed
  over the net); automatic corrections need the player's own book; no seat without the host's
  yes; CLEAR SETTLED keeps money records; correction popups only from our own hosts.
- Signing keys: a revoke disputes records and never erases them (`/bilgewater deny`, #44); only
  the character can change their own key, relayed changes stay pending (#45).
- Trade flags need signed proof of a trade, name their reporters and can be answered
  (`/bilgewater flags answer`).
- Privacy: the /say beacon is gone; linking characters and exporting the website say what
  becomes public (#13).
- Watch a seat from My house; the signed leaderboard (LEADERS tab, counts only what both sides
  signed); equity curve on the Stats page.
- Polish: the host NPC at every machine, own bonus effects and big-win ladders, fuller voices,
  your race's cheer, unique icons, star sparkles, alert sounds, seat portraits and bars,
  Deathroll seat models and death pose, trade helper status colours.
- Key-vault wording: in-game and docs say the vault hides keys from casual reads only (#46).
- All rights reserved licence (`LICENSE`, `BilgewaterCasino/LICENSE.txt`); luacheck in the
  preflight.
- New file `Leaderboard.lua`: fully restart WoW after installing.
- `tools/make_zip.ps1` leaves the AGENTS.md files out of the friends' zip, as the cloud-built
  zips already did.
- The guide PDF in the zip still needs reprinting with Edge (it is the old 0.17 one).

## 2026-12-10: money above 214,748g in signed texts (#58, harness only)

Checked every place that adds money up or signs an amount. Ledger statements, Deathroll lock
and result texts, trade proofs, Net records and the leaderboard already format amounts with
`%.0f`, and sums are plain Lua numbers (doubles in game). The one exception was the cash-out
receipt text (`F.CashText`), which used `%d`: Lua 5.1 passes `%d` through a C `long`, which is
32 bits on Windows, so a receipt for more than 214,748g (a balance grown by winnings) would sign
a wrong number there and a different one on a Mac. It now uses `%.0f` on the whole number; for
amounts under 2^31 the text is byte-for-byte what it was, so receipts from older builds still
check out. No protocol or fingerprint change. `tools/test_bigsums.lua` checks the signed texts,
the wire and the sums with amounts past 2^31 (in the harness's float path: it can't show what
the game's own `%d` does, which is why the fix removes it).

## 2026-12-10: Deathroll and debt-board audit fixes (#57, harness only)

No protocol or fingerprint change; v0.20.0/v0.21.0 clients still sit at the same table.
- A Deathroll round held over a house's computer restart now settles. The reveal and open
  clocks used `GetTime()` (the computer's uptime, which starts again at 0 after a restart),
  so a round saved before one stayed "locked" with every stake held until the uptime caught
  up. Rounds now also save the wall-clock time (`lockT`) and settle by either clock.
- After a login or `/reload` a seated player asks the house what's on at the pit (`Q`), as
  the protocol always meant: nothing sent it before. The house now sends the lock and result
  again to a rail bettor too, not only to seats. A result that comes again for a round whose
  payout was already checked doesn't raise a false "the house hasn't booked it" (which would
  have frozen the pair), and the round isn't filed twice in the player's history.
- A player's client drops a lock's rail bet with a seat that isn't a whole number from 1 to 8
  or an amount that isn't a positive whole number (a seat of 1.5 broke the lock text).
- A claim on the debt board against us, signed with a key that is neither our current key nor
  one of our old ones, no longer tells the host "pay them out". It says it isn't signed with
  any key of ours and not to pay gold for it (unless they reinstalled and lost their keys).

## 2026-12-10: a missed Deathroll reveal cancels the round (#72, harness only)

Owner's decision (2026-12-10): "Cancel + warning". Before, a seat whose secret never came in
was out first and the round was played from the other secrets. The house sees every secret
before relaying them, so a house with two of its own characters seated could check the result
and hold one back to get a second, different round (in a 3-seat round, a winning option about 11
times in 12). A lone player can't: nobody else sees a secret before sending their own.
- Now a missing secret **cancels** the round: no roll; every seat that revealed gets its stake
  back plus an even share of the missing stakes (odd coppers to the first seats in order); rail
  bets come back; no rake (`PitEngine` `res.cancel`, `G.Settle`, `G.SettleRail`). Holding a
  secret back can only cancel, at the cost of that seat's whole stake. It can't be removed
  entirely without a trusted party (whoever stops last always has some choice), so:
- Each client counts, from rounds it checked itself, whose secrets went missing and at which
  houses (`db.pitMissed`, `P.Missed`, `P.MissedAt`), and warns at the table. Wording says "didn't
  reveal (or the house didn't pass it on)".
- Pit rules version `P.RULES = 2`: OPEN/JOIN/BET carry it, the T message announces the house's.
  A house turns away clients without it, and a client won't sit at a house without it, so
  nobody is paid by rules their client doesn't check. **Every Deathroll player and host needs
  the new build**; slots and table games are unaffected (protocol 8 and fingerprint unchanged).
- README, guide HTML and the friends' wiki page updated (the guide PDF needs reprinting, #59).

## 2026-12-17: v0.21.1 docs for a wider test, guide PDF reprinted (#59)

- `## Version: 0.21.1` (#78). This entry changed no Lua; the v0.21.1 build does (see the
  v0.21.1 summary below). Protocol 8 and the build fingerprint are the same as v0.21.0:
  `/bilgewater version` tells the two apart only by the version number. Gadgetzan Deathroll
  needs v0.21.1 on every seat and the house (pit rules 2, #72).
- The guide prints with the addon's own Inter font (`@font-face` to `BilgewaterCasino/Media/fonts`),
  so Edge and Chrome on any OS lay it out the same. Reprinted with headless Chrome: 35 pages, no
  page left with a stray line.
- Guide brought up to date: CurseForge install (set the app to the Forever game version), the
  v0.21.1 compatibility note, key changes as they work since #44/#45 (a revoke disputes, never
  erases; `/bilgewater deny`; relayed handovers stay pending), `/bilgewater flags answer` and
  `deny` in the command list, the Lua 5.1 runner and CI, the new suites, the file map
  (Pit, PitEngine, PitUI, Leaderboard) and what has been seen in game.
- `FRIENDS_GUIDE.md` (the zip's READ ME FIRST): CurseForge install, v0.21.1, bug reports can go to
  GitHub issues.

## 2026-12-18: ready for CurseForge (#80, #81, #82, #83; harness only)

Owner's calls (2026-12-18): Forever only for now, don't name real slots, fix the flag cap,
clear the old sim output.
- **Zip (#80):** `tools/make_zip.ps1` puts only `BilgewaterCasino/` at the zip root; READ ME FIRST
  and the guide PDF go inside it, so the CurseForge app unpacks it cleanly into AddOns. The
  `.toc` lists `## Interface: 16001, 16000`: Classic Era (11508) is off until it's tested there.
- **No real slot names (#81):** comments, READMEs, ROADMAPs, the guide and tests say "the
  original" instead of a commercial slot, its studio or the Plinko site. A rule in AGENTS.md.
  Comments and text only, so the fingerprint is unchanged.
- **Trade-flag copies capped (#82):** proven flags (the subject's signed trade offer to the
  reporter) are kept for good, as before. Unproven Net copies go once 30 days old (by when
  they reached us), past 20 per reporter and 1,000 in all; flag answers past 20 per player and
  1,000 in all. `test_tradewatch.lua` section 8.
- **tools/ tidy (#83):** 141 old sim output files removed; `tools/*.txt` ignored.
- The stale `BilgewaterCasino/ROADMAP.md` (last written around v0.14, shipped in the zip) is removed:
  this root ROADMAP.md is the changelog and isn't shipped.
- All 71 suites pass on Lua 5.1 (harness only). Protocol 8, fingerprint unchanged.

## 2026-12-18: a host's word alone never pays a debt down (#85, harness only)

From the pre-CurseForge security audit. A tampered house addon could whisper a signed "paid"
balance for gold it never sent, and the player's client went along with it: away from the
table it cut the cash-out request and replaced the debt-board claim (the debt vanished from
the board), and seated a mail payout (`mpay`, with table mail off) came off the balance with
no dispute. Now:
- A host's lower figure counts only for a payout this client saw: the agreed trade finished
  here, or a correction the player accepted. A trade offer that was accepted but then
  cancelled no longer vouches for anything (also in cash-out receipts).
- `mpay` is never booked while table mail is off.
- The debt board's copy of the host's statement only goes down when the player's own book
  says the same figure.
- A signed "paid" statement with no payout behind it is kept and shown ("says it paid you,
  but your addon saw no such payout"), never adopted.
- A payout trade that finishes while the player's addon is off is no longer taken on the
  host's word: the host proposes a correction, as for any unbooked trade.
Protocol and fingerprint unchanged. Test: `tools/test_forgedpay.lua`.

## 2026-12-18: made-up Net identities can't pile up or fake the boards (#88, harness only)

From the pre-CurseForge security audit. Whoever passes a Bilgewater Net record on can answer
our question for its author's key with a key of their own, for any name, so one character
could invent any number of "characters". Now:
- At most 200 keys passed on by third players are kept (`F.MAX_RELAYED_PINS`); when full, the
  oldest one nothing of ours depends on makes room. Keys from their owners are never dropped.
- Only first-hand keys make a character a trusted peer at login.
- A full net store drops records checked only under a passed-on key first.
- The leaderboard counts a house/player pair only while both keys are first-hand (it asks the
  characters for them), so one character can't sign both sides.
- An expired claim whose host key we never had first-hand leaves the debt board; claims from
  players with second-hand keys are capped at 200.
Protocol and fingerprint unchanged. Test: `tools/test_netidentities.lua`.

## 2026-12-18: bug reports for outside testers (#84, harness only)

For the CurseForge test build. The project website isn't shipping with it, so reports go to
GitHub issues or the CurseForge page.
- `/bilgewater bug [what you saw]` (also `/casino bug`) and a new **!** button at the top right
  of the casino window open the report box. It now starts with three how-to steps and two
  one-line boxes to copy (WoW can't open a browser): a new GitHub issue on the bug report form
  (`.github/ISSUE_TEMPLATE/bug_report.yml`) and the CurseForge page (`ns.BUG_LINKS`, Report.lua).
- The report adds the fingerprint on its own line, the client's locale, the last 8 entries of
  the player's ledger at the table and, for a house, the last 4 entries of its 3 most recent
  accounts, by seat letter rather than name.
- No secrets: every run of 16+ hex characters (a seed, key, commitment or hash) is cut to its
  first 8, in the note, the log lines and the Lua errors too. `test_version_quick.lua` checks
  the real key seed and the table's secrets never appear.
- No wire or fingerprint change: anyone can update without the rest of their table.
- The CurseForge address is a guess at the project's slug until the page exists: correct
  `ns.BUG_LINKS.curseforge` before release if it differs.

## 2026-12-18: v0.21.1, the CurseForge test build (everything since v0.21.0, harness only)

Built from main 6bb1bca. Protocol 8 and the build fingerprint are unchanged from v0.20.0 and
v0.21.0, so slots and table games still mix; **Gadgetzan Deathroll needs v0.21.1 on every seat
and the house** (pit rules 2). Everything below is harness-tested only (all suites on Lua 5.1).
- Deathroll: a missed reveal cancels the round (#72); rounds survive a house restart, a seated
  player asks what's on after a login, rail bettors get updates (#57).
- Debt board: a claim against you under a key that was never yours says not to pay (#57); a
  host's word alone never pays a debt down (#85); made-up Net identities can't pile up or fake
  the boards and leaderboard (#88).
- Cash-out receipts sign amounts over 214,748g correctly (#58).
- Unproven trade-flag copies and flag answers are capped in saved data (#82).
- Bug reports for outside testers: a **!** button and `/bilgewater bug` with how-to steps,
  GitHub and CurseForge links, and secrets cut from the report (#84).
- Packaging and docs: only `BilgewaterCasino/` at the zip root, Forever-only .toc (#80); no real
  slot names (#81); guide brought up to date and reprinted (#59); old sim output gone (#83).
