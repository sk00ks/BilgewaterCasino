# Bilgewater Casino

Goblin slot machines for WoW Forever, run from **Bilgewater Casino**: **Goblin Gumbo
Kettles**, **Drek'thar's Spirit Wolves**, **Genn Greymane's Gilneas Moonrage**, **Charlga's Blood Hoard**, **Old Murk-Eye's Rainbow
Catch**, **Al'Akir's Four Winds**, **The Horseman's Hallow's Treats**, **Westfall's Most Wanted**,
**Silas Darkmoon's Faire Sweets**, **Nat Pagle's Big Splash**, **Ravenholdt's Golden Heist**, **Kel'Thuzad's Plague Crew**,
**Ahn'Qiraj's Hand of the Anubisath**, **Booty Bay Boys: Fully Loaded**, **Lady Katrana's Onyxia's Hoard**, **Cairne Bloodhoof's Mulgore
Gold**, **Zin-Azshari's Queen Azshara**, **The Ironforge Mint's Ironforge Vault**, **Ragnaros's Firelands 1000**,
**Greatfather Winter's Smokywood Sweets 1000**, **The Elders' Lunar Fortunes** and **Short John Mithril's Gurubashi Brawl**, plus the table games
**Steamwheedle Roulette**, **Tinker Town Keno**, **Grim Guzzler Dice** (Hi-Lo and Deathroll), **Undermine Blackjack** and **Darkmoon Drop** (Plinko), and one game you play against the other players at the table, **Marin Noggenfogger's Gadgetzan Deathroll**, for now, with more to come. Each one copies the rules and odds of a real
slot (with its own Warcraft names and art). A player who runs a
**house** banks the games with their own gold and can seat several players at once.
Players deposit gold by trade and spin against it. Everyone involved needs the addon.

## Install

1. Copy the `BilgewaterCasino` folder into your WoW Forever `Interface\AddOns` folder.
2. In game, check the client's interface number: `/dump select(4, GetBuildInfo())`.
   If it isn't 16001, 16000 or 11508, put that number on the `## Interface:` line
   of `BilgewaterCasino.toc` (or tick "Load out of date AddOns").
3. **Fully restart the game** after installing or updating. WoW only picks up new
   texture and sound files (the `Media` folder) at startup, so `/reload` isn't enough.

## The casino lobby

Click the gold-coin **minimap button** (left-click: menu, right-click: the machine, drag to
move), the **MENU** button on the machine, or type `/bilgewater menu`.

Every command works as `/bilgewater` or the shorter `/casino`.

| Tab | What it's for |
|---|---|
| **Games** | Every game as a card with its RTP, volatility, top win and features. Type in the search box to filter by name, feature or theme ("wolf", "jackpot", "bonus buy"). Click a card to put it on the machine. |
| **My Table** | Find a house (searches your guild and group), sit down by name, practice with pretend gold. Once seated: balance, max bet, deposit or cash out by trade, your cash-out request and who has seen it, BOOKS, rejoin, leave. |
| **My House** | Open or close your house, see your gold, what you owe players and your max bet per seat, every account with its BALANCE and CASH-OUT ASKED, TRADE / BOOKS / STAND UP buttons, PAY NEXT, and a live feed. |
| **History** | Every deposit, spin, seed and payout, newest first, and the SPIN CHECKER. |
| **Stats** | Totals over time only: REAL GOLD, PRACTICE and MY HOUSE (spins hosted, cashed in and out, house net, by game or by player). |
| **Bilgewater Net** | Who's online with the addon, net chat, communities with their join codes. |
| **Debt board** | Your gold with each host (with ASK FOR PAYOUT), then every unpaid cash-out heard on the net. |
| **Settings** | Auto-seat, seats, bankroll limit, idle timeout, max bet, voices, sound, turbo, character and spell effects on wins (PREVIEW WIN EFFECTS), deposit warnings, cash-out point, minimap button, REHEARSE A BUSY HOUSE. |
| **Is it safe?** | What the addon can and can't do with your gold, and your kept spins checked again, house by house. |

## Playing

| Step | Player | House |
|---|---|---|
| Sit down | Menu > My Table: search or type the host's name (or `/bilgewater play Name`) | Click **Host** on the popup (or turn on auto-seat) |
| Deposit | Type an amount, **DEPOSIT BY TRADE**: once the house's addon agrees, the trade opens with the gold filled in | Accept the trade |
| Spin | Pick a bet with `<` `>` and click **SPIN** | Nothing to do: the house answers automatically |
| Cash out | **CASH OUT BY TRADE** (also when not seated, or while the host is offline) | **TRADE** on the account row or **PAY NEXT**: once the player's addon agrees, the gold goes in; then accept |

Only these agreed trades count: exactly the agreed amount, one way, no items. A hand trade, a
cancelled one or a different amount is a private trade and isn't booked by either side. Table
gold never moves by mail.

**Stakes.** Every game takes every stake from 1c up. What you can actually bet is the
house's max bet: set by the host, or worked out automatically from their bankroll.

| Game | Top win | RTP | Volatility |
|---|---|---|---|
| Goblin Gumbo Kettles | 5,000x | ~95.6% | High |
| Spirit Wolves | 5,000x | ~96.5% | High |
| Gilneas Moonrage | 5,000x | ~96.4% | High |
| Blood Hoard | 10,000x | ~96% | Medium |
| Rainbow Catch | 15,000x | ~96.3% | Medium |
| Four Winds | 5,000x | ~96.5% | High |
| Hallow's Treats | 5,000x | ~96.5% | High |
| Most Wanted | 12,500x | ~96.4% | High |
| Faire Sweets | 25,000x | ~96.5% | Very High |
| Big Splash | 5,000x | ~96.7% | High |
| Golden Heist | 10,000x | ~96.3% | Medium |
| Plague Crew | 20,000x | ~96.3% | High |
| Hand of the Anubisath | 10,000x | ~96.2% | High |
| Booty Bay Boys | 20,000x | ~96% | High |
| Onyxia's Hoard | 5,000x | ~96% | High |
| Mulgore Gold | 5,000x | ~96% | Medium |
| Queen Azshara | 10,000x | ~96% | Medium |
| Ironforge Vault | 1,000x | ~96% | Medium |
| Firelands 1000 | 15,000x | ~96% | High |
| Smokywood Sweets 1000 | 25,000x | ~96.5% | Very High |
| Lunar Fortunes | 2,500x | ~96% | Medium |
| Gurubashi Brawl | 15,000x | ~96.2% | High |
| Steamwheedle Roulette | 36x | 97.3% | Your pick |
| Tinker Town Keno | 5,000x | ~96% | Your pick |
| Grim Guzzler Dice | 32x | 96% | Your pick |
| Undermine Blackjack | 4x (two doubled split hands) | ~98% (basic strategy) | Low |
| Darkmoon Drop | 1,000x | ~99% | Your pick |

Machine buttons: **MAX BET**, **AUTO** (cycles 10/25/50/100 spins; stops on a feature or
when you click STOP), **TURBO**, **SOUND**, **PAYTABLE** and **GAME** (switch machines;
same table, same balance). Ctrl + mouse wheel over the machine resizes it. Click a big-win
banner to skip ahead.

Solo? `/bilgewater practice` (or **Practice** in the menu) opens a table against a pretend 5000g
bank. No real gold moves and nothing is whispered.

Commands:

| Command | What it does |
|---|---|
| `/bilgewater`, `/bilgewater menu` | The machine; the casino menu |
| `/bilgewater play Name`, `/bilgewater leave`, `/bilgewater practice [gold]` | Sit at a house; leave (your balance stays there); a practice table |
| `/bilgewater cashout [host] [copper]`, `/bilgewater cashout cancel <host>`, `/bilgewater cashout confirm <host>` | Ask for your gold back, seated or not, host online or not; take the request back; agree that the host paid part of it (when it says less is owed) |
| `/bilgewater dispute <name>` | The books window: both books side by side (same as BOOKS) |
| `/bilgewater paid <host>` | Accept a host's signed word that it paid you (a "disputed" claim on the debt board) |
| `/bilgewater debts` | Print the debt board |
| `/bilgewater flags [name]` | Signed warnings from trades where an addon went silent; `flags answer <name> <text>` answers one about you |
| `/bilgewater house open\|close` | Open or close your house |
| `/bilgewater house paid\|received <name> <copper> [reason]` | Offer a correction to a player's balance; it counts only once their addon accepts |
| `/bilgewater payout Name [copper]` | Offer a player a payout by trade |
| `/bilgewater pit`, `/bilgewater pit rake <0-3>` | Gadgetzan Deathroll: open it and show your rounds; your house's rake |
| `/bilgewater stats [house]`, `/bilgewater safe`, `/bilgewater verify [n]` | Stats; Is it safe?; check a spin again |
| `/bilgewater net`, `/bilgewater chat <text>`, `/bilgewater netchat on\|off`, `/bilgewater mute\|unmute <name>` | Bilgewater Net page; talk; net chat in your chat window; hide someone |
| `/bilgewater communities`, `/bilgewater invite [code]`, `/bilgewater autoinvite on\|off`, `/bilgewater alts on\|off` | Communities list; share or check an invite code; auto-invite; linked characters |
| `/bilgewater rotate-key [revoke\|confirm\|cancel]` | A new signing key handed over by the old one; `revoke` if it may have leaked |
| `/bilgewater deny [name entry reason]` | List debt-board records under your old keys, or deny one you didn't sign (shown as disputed) |
| `/bilgewater models`, `/bilgewater models preview`, `/bilgewater models host on\|off` | Which 3D models and spell effects this client has; preview them on the open machine; the host standing beside the machine |
| `/bilgewater voices on\|off`, `/bilgewater log`, `/bilgewater version`, `/bilgewater bug [what happened]` | Voices; the security log; your build; a bug report to copy, with where to post it |

**Same build only.** A house only seats players running exactly the same build: the same
version and the same game math (`/bilgewater version` shows both, e.g. `v0.17.0 (795abc00)`). If
you're turned away for a different build, one of you needs to update.

**Found a bug?** `/bilgewater bug the reels froze on Onyxia` (or `/casino bug`, or the **!** button at the
top right of the casino window) opens a box with how to report it, two links to copy (a new
GitHub issue, which has a bug report form, and the CurseForge page) and the report itself, already
selected: your build and fingerprint, client, table, last ledger entries and log lines, and any of
the addon's Lua errors. Ctrl+C, open a link in your browser, say what you did, what you expected
and what happened, and paste the report. It never holds keys or seeds (long codes are cut to 8
characters); it does name the house you sit at. Nothing is sent for you.

## Running a house

- **Players' gold is never your bankroll.** Everything you owe players is set aside first;
  only the rest of your gold (or less, if you set a **bankroll limit**) is at risk.
- **Max bets are sized so you can always pay.** Every seat gets an equal share of your
  bankroll, and each spin in flight reserves its game's full top win (5,000x to 15,000x). A bet is only accepted
  if you could pay that top win on top of every other reservation, so even if every seat hit
  the top win at once you'd have the gold. With one seat and 1000g spare, the max bet is 20s
  on a 5,000x game (about 6s on Rainbow Catch); with four seats, a quarter
  of that.
- **Max bet** (Settings) is the biggest bet you'll take on any game: **auto** (the default) uses
  only what your bankroll covers, or pick a fixed amount from 1s to 100g. A fixed max bet
  only ever lowers the automatic one; it can never let a bet through that your gold couldn't pay.
- **Accounts outlive seats.** A player who leaves, goes offline or idles out (15 minutes by
  default) loses the seat, not the gold: their balance stays on your books until you pay it,
  and they pick up where they left off when they sit back down. A spin that was interrupted
  is finished when they reconnect (or refunded, if its seed never went out). A spin whose
  seed went out but whose reveal never comes back counts as lost after ten minutes; if the
  reveal turns up later, its win is still paid. A blackjack hand left waiting stands.
- If your gold drops below what you owe, max bets go to zero and you're warned.
- **Corrections need the player's yes.** `/bilgewater house paid|received <name> <copper> [reason]`
  (or Credit / Debit in the BOOKS window) sends an offer; the player's addon shows the amount,
  reason and new balance, and only an accepted offer is booked. A rejected one stays disputed.
- **House stats** (`/bilgewater stats house`): spins hosted, gold cashed in and out, house net
  today, this week and overall, by game or by player, and a books check.
- **Watch a seat** (the spyglass on a My house row): that player's spins play on your machine as
  they land, with their bet and balance, and a panel beside it shows their seat, balance and last
  spin. Your client already works out every spin at your house, so nothing extra is sent. It is
  display only (you can't spin, bet or move gold for them) and your own play comes first: a spin
  that lands while your machine is busy waits, and only the newest one waits. Using the machine
  yourself, closing it, or STOP WATCHING ends it.
- **PAY NEXT** (My house) offers the oldest cash-out a player asked for by trade and opens the
  trade with them; their addon still has to accept before the gold goes in. Books that disagree
  are frozen and skipped. The trade note checks the gold box after filling it: if your client
  didn't take the amount it says **enter it yourself** and offers **REFILL**, and it warns when
  the other side puts in a different amount than agreed. Out of trade range, it says so.
- **Rehearse a busy house** (Settings) runs 4 to 40 bot seats against a pretend house inside
  your client: they spin every machine (a third always at their max bet, a few asking for more
  than allowed), and the window shows the gold held for spins in flight, every seed and balance
  check, and anything turned down. Nothing is sent to anyone and no gold moves.

## Balances, cash-outs and disagreements

- **A balance and a cash-out request are separate.** Your balance stays with a house until you
  ask for it, even after you leave, go offline or are stood up. Nothing asks for it for you:
  the **cash-out point** in Settings only stops autospin and reminds you.
- **Asking:** CASH OUT BY TRADE on My table, ASK FOR PAYOUT on the debt board, or
  `/bilgewater cashout <host> [copper]`. It works unseated and while the host is offline; the
  request is resent until the host's addon signs a receipt for it, and a house coming online
  asks every account holder for anything it missed. A part payout leaves the rest requested.
- **The debt board** shows a request at once, with how long it has been unpaid and "seen by N
  Bilgewater Net members; the host's addon has (not) confirmed it". Only what was asked for
  counts as owed.
- **Frozen books.** When the two books still disagree after a quiet re-check, the account freezes
  on both sides: no spins, deposits or payouts until a correction both accept, or both books show
  the same figure. **BOOKS** (My table, or each account row on My house) or
  `/bilgewater dispute <name>` swaps the two books, lines them up and shows where they part.
- **Automatic fixes first.** Both addons work out the same fix on their own: a deposit or payout
  on the house's book that neither addon agreed to is reversed; an agreed trade both saw but
  nobody booked is added. The player's addon accepts it only if it reached the same fix. Anything
  else needs a manual correction, which is complete only after propose, accept and acknowledge
  from both sides.
- **Trade watch.** While a table trade is open both addons check on each other every 3 seconds.
  If one goes quiet for 11 seconds, the other signs a note of what it saw (gold in the window,
  whether the trade went through, offline or just silent). It's one side's report: it never
  books or freezes anything, but it shows in the BOOKS window's Logs and as "flagged by" beside
  the name. A report counts only if it carries the flagged player's signature on a trade offer
  or acceptance to the reporter (TRI/TRA are signed). `/bilgewater flags [name]` lists them;
  `/bilgewater flags answer <name> <text>` posts your signed answer beside a flag about you.

## Bilgewater Net

Menu > **Bilgewater Net** (`/bilgewater net`): everyone with the addon who's online (level, class,
open house, communities), net chat, and your Bilgewater communities. Everything on it is a
record signed by the character it's about and passed from player to player by addon
whispers; nobody can forge or alter one.

- **Presence** is renewed every 10 minutes and lasts 20. A logout says goodbye.
- **Net chat** keeps the last 200 lines. Slow mode: one line every 10 seconds per character,
  enforced by every client (a modified client's extra lines are dropped, not passed on).
  Messages wrap; you can type up to 480 characters, sent as up to 3 lines. Net chat also shows
  in your chat window (`/bilgewater netchat on|off`, or the page's checkbox).
  `/bilgewater chat <text>`, `/bilgewater mute|unmute <name>`, or right-click a name.
- **Your side only.** Players, houses and communities from the other faction (or another realm,
  where the client names its realm) are hidden.
- **Message limits.** Each client also limits how fast any one character's addon messages are handled: table
  partners 40 a second (bursts to 400, slowed down, never dropped), characters you know 12 a
  second, strangers 4 a second, and 120 a second for everyone but your partners together.
  A flood from anyone but a table partner is dropped.
- **Communities** whose names start with "Bilgewater" are a directory: their online members
  become your contacts. Blizzard doesn't let addons create communities or post in them, so
  leaders are prompted to make the next one when theirs is 90% full, and share its invite
  once with `/bilgewater invite <code>`. Players in no community are offered one; a member is
  asked to join a second when nobody online links two of them.
- **Communities list** (Bilgewater Net page): every Bilgewater community on the net, yours in gold,
  with members, health and its **join code** (JOIN, or LINK for yours to share). JOIN puts
  Blizzard's own invite link in your chat (WoW only lets a click join a community) and shows the
  code in a box to copy. A community you
  make or join, or one anyone on the net announces, goes on the list at once, and a new one gets a
  line in chat. Anyone who may invite to a community shares its code: the addon reads the invite
  links from the Communities window (one with no use limit first) and sends every code it has in
  one record, as soon as a new link is made. Addons can't make a link (Blizzard keeps that to its
  own window), so a leader makes one once: Invite Members, Expires After **Never**, Number of Uses
  **Unlimited**. The best link is shared (never-expiring and unlimited first). A leader whose community
  still shows no link is told how to make one; `/bilgewater invite` shows what the addon sees. Heard codes are kept for two days, across reloads.
- **Auto-invite:** anyone who may invite to a Bilgewater community (its leaders, or every
  member if the community allows it) sends an invite, one every 20 seconds, to addon users
  online who are in none. The invited player gets a **Join / No thanks** popup; someone who
  says no isn't asked again for a week. If WoW only allows invites from a click, the addon
  stops after the first refusal and the page shows an **INVITE (n)** button instead (up to 5
  a click). `/bilgewater autoinvite on|off`.
- **Welcome:** on first load, a player in no Bilgewater community gets a **Join / Not now**
  popup offering the biggest community with room (Not now: asked again in a week).
- **Directory and relays** (`/bilgewater communities`, or hover **COMMUNITIES** on the page): every
  Bilgewater community's member count, how many addon users are on the net in it, how many of
  them can invite, and how many also sit in another community (they link the communities
  into one net), with a health note. The counts ride on everyone's presence record. Gaps get
  nudges: a player is asked to join a community nobody online links to theirs, and a leader
  who is the only one online able to invite is asked to let members invite. Nothing can keep
  players online around the clock (a relay character left running would be a bot), so the
  more players overlap, the better the net holds.
- **Without communities:** guild, group and friends-list pings, and everyone you've played
  with.
- **Linked characters** (`/bilgewater alts on`, or the box on the page): each character's own
  key signs the link, and hosts lists show your history with any of them.
- **Archive mode** (`/bilgewater archive on|off|prune`) is for the website's owner: that client
  keeps every debt record it hears. `tools/upload_site.js` turns the saved data into the
  site's data file and (if you set a deploy command) publishes it whenever WoW saves.

## Fair play: what's enforced, and what isn't

| Risk | What the addon does |
|---|---|
| House rigs a spin | Seeds are committed in advance (hash chain) and mixed with the player's secret. Any swapped seed is caught on that spin. |
| Player picks winning spins | The player commits to their secret before seeing the house's seed, so they can't back out of a losing spin. |
| Ledgers drift | Both clients compute every spin and the house sends its balance after each one; any difference is flagged on screen and logged. |
| House takes bets it can't pay | Max bets cover every seat's top win at once; the house checks every bet itself, so a modified client can't bet more. |
| Deposit isn't credited | Trades are credited from the actual trade amounts, and only when both addons agreed to that exact amount first. Gold sent by mail is never credited: table gold moves by trade only. |
| Balance changed on one side's word | Every correction is an offer the other addon must accept. Unaccepted, it shows as disputed on both sides. |
| Books disagree | The account freezes on both sides until both accept a fix. The BOOKS window lines both books up, and an automatic fix runs first. |
| An addon goes quiet mid-trade | The other addon signs a note of what it saw. Evidence only: it never books anything. |
| Player hides a losing spin | A spin whose seed went out can't be taken back: the house asks for the reveal again, and after ten minutes counts the bet as lost. A late reveal is still paid. |
| House swaps seeds mid-hand | Every spin and hand is pinned to the commitment held when it started; a new seed chain mid-spin is refused and logged. |
| House goes quiet mid-hand | Noted on its record in your host list after 2 minutes. The last signed balance still covers your stake. |
| Purchase counted as a deposit | A trade with items in it is never a deposit or payout. |
| House keeps the gold | **Can't be prevented.** Gold only moves when someone clicks Trade, and no addon can force a payout. The host's addon signs a receipt for every cash-out request, the debt board makes an unpaid one public at once, and the player's own log records every balance and seed as evidence. Play at houses you trust. |

### Check any spin yourself

Every spin you play is kept (the last 500) with the house's seed, your secret, the commitment
and your picks. **History > SPIN CHECKER** lists them: **CHECK** works a spin out again on your
own PC and shows each step of the proof (seed matches the commitment, it continues the seed
chain, the re-run gives the same result, your balance moved by exactly that), plus what
happened in words (the cards, the rolls, where the ball landed). **REPLAY** plays it again on
the machine with nothing staked. In chat: `/bilgewater verify` (the last spin) or
`/bilgewater verify 5` (the 5th latest).

**Is it safe?** (in the menu, or `/bilgewater safe`) says in plain words what the addon can and
can't do with your gold, and re-checks all your kept spins house by house.
Its newest card, **Your signing key**, says why: your key lives in your SavedVariables file,
which any other addon can read while WoW runs, so use only addons you trust and never share it.

### Your signing key

- `/bilgewater rotate-key` makes a new key (once a day). It goes live after a `/reload` saves
  it; the old key signs a handover sent to everyone you have a seat, gold or a debt with, and
  across Bilgewater Net. `/bilgewater rotate-key cancel` throws a waiting key away.
- `/bilgewater rotate-key revoke` does the same at once for a key that may have leaked. Everything the
  old key signed still counts (a revoke can't undo a payment you countersigned). `/bilgewater deny`
  lists debt-board records under your old keys; `/bilgewater deny <name> <entry> [reason]` denies one you
  didn't sign, and everyone sees it as **disputed**, with your reason, never as unpaid.
- A rotation never changes balances, debts, disputes or cash-outs, and old signatures stay valid.
  Recent rotations show "rotated key" in host lists and on the debt board.
- Only the character can change their own key. A key change you hear from them (a whisper, being
  seated, a trade) takes effect; one passed on by someone else only shows **key change pending,
  unconfirmed** until they show you the new key themselves, and it never freezes anything. So a
  stolen old key can't move your identity or freeze your tables. Two different key changes
  whispered by the character themself show **signing key contested** and freeze gold with them
  until they show one key (`/bilgewater rotate-key confirm`). A key change with no handover
  shows **new key, unverified** for 30 days.
- While WoW runs the key's seed is kept out of the saved data; it's written back at logout (a
  crash keeps the last saved copy). New keys mix in extra randomness. This hides the key from
  casual reads only: WoW can't stop an addon written to steal it (one that loads first, or one
  that copies it at logout). Run only addons you trust; if one may have had your key, use
  `/bilgewater rotate-key revoke` and then `/bilgewater deny`.

### Max payout

Wherever a max bet is shown (the host list, your seat, the machine, the House page and the
max-bet setting) the most one spin can pay at it is shown too. Max bets are sized to each
machine's top win, so that figure is about the same on every machine.

## Limits and policy worth knowing

- **Blizzard rules.** Casinos have a long history of enforcement, and advertising one is
  reportable. WoW Forever also watches unusual gold movement between players closely. The
  addon never advertises (house search only reaches your guild and group), but moving gold
  between players for games of chance is at your own risk.
- **Trial and veteran accounts can't send addon messages** in WoW Forever, so they can't play
  or host.
- **Same or connected realms only.** Addon whispers don't cross unconnected realms.
- **Table gold moves by trade only.** Both addons watch a trade as it happens. Mail can't be
  checked that way (only the recipient sees it arrive, and mail collected with the addon off
  leaves no trace), so the addon never mails table gold and doesn't book gold mailed to a table.
- **Every trade needs a click.** Accepting a trade is a protected action; the addon fills in
  the amount, you press the button.

## Game rules: Goblin Gumbo Kettles

The rules follow the published help file of the game this parodies (rules version 9).
The exact odds aren't published, so they're tuned here to the same RTP and max win.

**Base game**
- 5 reels x 3 rows, **243 ways** (left to right, adjacent reels).
- **Gallywix** is wild on reels 2-4. When he's part of a win he nudges to fill his whole reel.
- Before a spin, some positions can be replaced with one paying symbol (a mystery stack),
  and some with **Pots**.

**Pots and Stack 'N' Heat**
- Each Pot shows a prize or a jackpot. There are three colours, one per feature:

  | Pot | Feature |
  |---|---|
  | Rocket Fuel (green) | 4 spins instead of 3 |
  | Hot Sauce (purple) | Hot Sauce lands too and adds its prize to every kettle on the grid |
  | Double Batch (red) | played on 2 grids at once |

- 1-3 Pots *may* trigger **Stack 'N' Heat**. 4 or more always do, and so do exactly 3 of
  one colour. Every colour on screen joins the feature, so there are 7 combinations.
- The Pots turn into **Gumbo Kettles** and keep their prizes. More kettles are added to
  make 3-10.
- Each new kettle or sauce resets the spins. If nothing lands in the opening spins, you
  get that many spins again (once).
- Every empty spot spins like its own little reel, and the columns stop left to right.
- Before each spin, a full column pays its kettles straight away and clears. That lights
  its **G-R-A-N-D** flame. Light all five on one grid for the **GRAND**.
- That's how a feature keeps going: a cleared column frees up spots for new kettles, and
  every new kettle resets the spins. There's no bonus for a full row. The **D** column is
  the hardest to fill, so the GRAND stays rare.
- The pots heating up above the reels is decoration only, just like the original.

**Lanterns**
- 3 or more **Goblin Lanterns** anywhere spin the **Trade Prince Wheel**. It lands on the
  GRAND, the MAJOR, or a **SUPER** feature (any of the 7), where full columns pay double.

**Jackpots and cap**
- Fixed jackpots: MINI 15x, MINOR 40x, MAJOR 200x, GRAND 1000x your bet.
- Wins are capped at 5000x the bet.

Measured on 1,200,000 simulated spins (`tools/sim.lua`):

| Stat | Value |
|---|---|
| Payout % (RTP) | ~95.6% (official game: 95.96%) |
| Split | base game ~55.5%, Stack 'N' Heat ~38.5%, wheel jackpots ~1.7% |
| Hit frequency | 31% |
| Stack 'N' Heat | 1 in 82 spins, averages 30x |
| Feature length | 15 spins on average, 2 in 5 go past 15, longest seen 117 |
| Columns cleared | about 2.5 per feature |
| Single-colour feature | each about 1 in 300 spins |
| Two colours / all three | each about 1 in 1,150 / 1 in 4,000 |
| Trade Prince Wheel | 1 in 1,250 spins |
| GRAND jackpot | about 1 in 10,000 spins |

## Game rules: Drek'thar's Spirit Wolves

Wolf Run Eclipse rules: 5 reels x 4 rows, **40 fixed lines** left to right. Every symbol sits
on the reels in tall stacks, the wild included.

- The **Howling Wolf** is wild and stacks.
- **Spirit Totems** land on reels 2 and 3. **Moons** and the **Spirit Wheel** land on reel 4.
- Four **meters** sit above the reels: Crescent (Mini, starts at 5), Half (Minor, 6),
  Full (Major, 7) and Blood Moon (Mega, 100). **Every moon that lands adds 1 spin to its
  meter** (up to 250). The meters stay with your bet size between spins, so you can watch
  them grow.
- **A totem on reel 2, a totem on reel 3 and a moon on reel 4** plays that moon's meter as
  free spins, then the meter resets. Every free spin has **1-3 full wild reels**.
  Two totems with a full wild reel 4 during the free spins add **10 more** (up to 300).
- **Two totems with the Spirit Wheel** spin the wheel: any meter's free spins, 5 free spins
  with 0-3 wild reels, or the **5,000x Grand**.
- **BUY WHEEL** spins the Spirit Wheel straight away for **58x the bet** (a house extra, ~96% RTP).

| Symbol | 3 | 4 | 5 (x line bet, before scaling) |
|---|---|---|---|
| Howling Wolf (wild) | 50 | 150 | 500 |
| Drek'thar / Frostwolf | 20 | 75 | 250 |
| Staff / Banner | 15 | 50 | 200 |
| Fire / Earth totem | 5 | 30 | 150 |
| Water / Air totem | 5 | 20 | 100 |

(The line bet is the bet / 40; line pays are scaled by 0.47 to hit Wolf Run Eclipse's 96.46%.)

Measured on 1,000,000 simulated spins with the meters carried over (`tools/sim_wolf.lua`):

| Stat | Value |
|---|---|
| Payout % (RTP) | ~97% (+/- 3%; Wolf Run Eclipse: 96.46%) |
| Volatility | High, top win 5,000x |
| Hit frequency | ~19% |
| Meter free spins | Mini 1 in ~300, Minor 1 in ~390, Major 1 in ~560, Mega 1 in ~8,000 |
| Spirit Wheel | 1 in ~1,300 spins; Grand 1 in ~200,000 |

## Game rules: Genn Greymane's Gilneas Moonrage

The house's own design (it was the first Spirit Wolves). 5 reels x 4 rows, **50 fixed lines**
left to right. Every symbol sits on the reels in tall stacks.

- The **Worgen** is wild on reels 2-4 and stacks. It completes lines but pays nothing alone.
- A **Moonrage Howl** can turn any of reels 2-5 fully wild (about 1 spin in 40).
- **3 Gilnean Sigils** (reels 2-4) start **the Moonrage**: 10 free spins. Each sigil brings a
  pack blessing for the round:
  - **Bloodfang**: wild stacks twice as tall
  - **Greymane**: a reel that ends fully wild stays wild for the next 2 spins
  - **Elune**: 2 sigils also retrigger (+5 spins)
  - **Goldrinn**: a Moonrage Howl reel on every free spin
- 3 sigils during the free spins add **10 more** (up to 60) and their blessings.
- **BUY BONUS** starts the Moonrage for **285x the bet** with 3 random blessings.

| Symbol | 3 | 4 | 5 (x bet, per line) |
|---|---|---|---|
| Genn Greymane | 0.82 | 2.46 | 8.2 |
| Bloodfang Alpha | 0.66 | 1.64 | 4.92 |
| Gilnean Blunderbuss | 0.49 | 1.23 | 3.28 |
| Greymane Wall Banner | 0.41 | 0.98 | 2.46 |
| Silver Bullet / Wolfsbane | 0.16 | 0.41 | 1.23 |
| Fortified Brandy / Lamplighter's Lantern | 0.12 | 0.33 | 0.98 |

Measured on 1,000,000 simulated spins plus 40,000 bought rounds (`tools/sim_worgen.lua`):

| Stat | Value |
|---|---|
| Payout % (RTP) | ~96.4% (+/- 2.8%), ~96% on bought rounds |
| Volatility | High, top win 5,000x |
| Hit frequency | ~20% |
| The Moonrage | 1 in ~940 spins, averages ~265x |

## Game rules: Silas Darkmoon's Faire Sweets

Sweet Bonanza 1000 rules: 6 columns x 5 rows, **pay anywhere**.

- **8 or more** of the same sweet anywhere on the screen pay. Every win **tumbles**: the sweets
  vanish, the rest drop and new ones fall in, until no win is left.
- **Darkmoon Balloons** are the scatter: **4 / 5 / 6** anywhere pay **3x / 5x / 100x** the bet and
  start **10 free spins**. 3 or more during the free spins add **5 more**.
- In the free spins **Darkmoon Fireworks** land worth **2x to 1,000x**. They stay through the
  tumbles; when the tumbles are done, if they won anything, every firework on the screen is
  added up and multiplies that spin's win.
- **ANTE** makes each spin cost 1.25x the bet and balloons land about twice as often.
- **BUY 100x**: the free spins. **SUPER 500x**: the free spins with every firework at least 20x.

| Symbol | 8-9 | 10-11 | 12+ (x bet) |
|---|---|---|---|
| Prize Heart | 27.2 | 68 | 136 |
| Amethyst Drop | 6.8 | 27.2 | 68 |
| Peridot Drop | 5.44 | 13.6 | 40.8 |
| Sapphire Drop | 4.08 | 5.44 | 32.64 |
| Tel'Abim Apple | 2.72 | 4.08 | 27.2 |
| Moonberry | 2.18 | 3.26 | 21.76 |
| Darkmoon Melon | 1.36 | 2.72 | 13.6 |
| Faire Grapes | 1.09 | 2.45 | 10.88 |
| Tel'Abim Banana | 0.68 | 2.04 | 5.44 |

(Sweet Bonanza's pays, scaled up 2.72x because each cell is drawn on its own rather than from
reel strips; the round still returns Sweet Bonanza 1000's 96.53% target.)

Measured on 800,000 base spins, 400,000 ante spins and 40,000 bought rounds of each kind
(`tools/sim_faire.lua`):

| Stat | Value |
|---|---|
| Payout % (RTP) | ~96.6% base (+/- 1.7%), ~97% buy, ~96% super buy |
| Volatility | Very high, top win 25,000x |
| Hit frequency | ~30% |
| Free spins | 1 in ~457 spins (1 in ~210 with ANTE), averages ~93x |

## Game rules: Nat Pagle's Big Splash

Big Bass Splash rules: 5 reels x 3 rows, **10 fixed lines** left to right.

- **Nat Pagle** is wild. **Stranglethorn Fish** carry a cash value of **2x to 1,000x** the bet;
  in the base game they just swim past.
- **3 / 4 / 5 Tackle Boxes** start **10 / 15 / 20 free spins**. If only 2 land, a hook may yank
  a reel round to bring in the third.
- Before the free spins, random modifiers may be added: **More Fish**, **More Nat Pagles**,
  **Bigger Fish** (no small fish), **Extra Spins** or a **Head Start** level.
- In the free spins every Nat Pagle that lands **collects every fish** on the screen.
- Every **4th Nat Pagle** retriggers **+10 spins** and multiplies the catch **x2**, then **x3**,
  then **x10**.
- Fish but no Nat? **Dynamite** may drop one in. Nat but no fish? A **bazooka** may turn
  symbols into fish.
- **BUY 100x** starts the free spins.

| Symbol | 2 | 3 | 4 | 5 (x bet, per line) |
|---|---|---|---|---|
| Nat Pagle (wild) | 0.21 | 1.05 | 10.5 | 42 |
| Arcanite Fishing Pole | 0.105 | 1.05 | 10.5 | 42 |
| Mr. Pinchy | - | 0.63 | 3.15 | 21 |
| Fishing Bobber / Pagle's Hat | - | 0.42 | 2.1 | 10.5 |
| Bright Baubles / Aquadynamic Lure | - | 0.21 | 1.05 | 4.2 |
| Nightcrawlers / Shiny Bauble / Fishing Line | - | 0.105 | 0.525 | 2.1 |

(Big Bass Splash's line pays, scaled 2.1x because the reels are drawn cell by cell.)

Measured on 1,500,000 simulated spins plus 120,000 bought rounds (`tools/sim_bass.lua`):

| Stat | Value |
|---|---|
| Payout % (RTP) | ~96.7% (+/- 2.3%), ~96.4% on bought rounds (+/- 1.3%) |
| Volatility | High, top win 5,000x |
| Hit frequency | ~18% |
| Free spins | 1 in ~255 spins, average ~100x |

## Game rules: Ravenholdt's Golden Heist

Le Bandit rules: 6 columns x 5 rows, **cluster pays** (5 or more touching up, down, left or right).

- The **Wanted Poster** is wild.
- **Super cascades**: a win removes its symbols and every other symbol of that kind, and that
  kind stops dropping for the rest of the spin.
- Every winning position becomes a **golden square**. A **Prismatic Shard** on the screen when
  the cascades end turns them into copper (0.2x-4x), silver (5x-20x) or gold (25x-500x) coins,
  a **Lucky Rabbit's Foot** (x2-x10 added to the coins next to it) or a **Ravenholdt
  Strongbox**, which collects everything on the screen and reveals the rest again.
- **3 / 4 / 5 Stolen Maps**: **Luck of the Rogue** (8 spins, squares stay until a shard cashes
  them), **All That Glitters** (12 spins, squares stay all heist), **The Prismatic Vault**
  (12 spins, a shard every spin, no copper). 2 / 3 maps in a heist add 2 / 4 spins; 4 in
  Luck of the Rogue upgrade it.
- **Bonus Hunt 3x** (5x the heists), **Prismatic Spins 50x**, **BUY 100x**, **GLITTER 250x**.

| Cluster | 5 | 8 | 13+ (x bet) |
|---|---|---|---|
| Master Thief's Mask | 0.8 | 3.2 | 80 |
| Booty Bay Rum / Stormwind Loaf | 0.4 | 1.6 | 40 |
| Dalaran Sharp / Hunter's Snare | 0.24 | 0.96 | 20 |
| Lockpick, Dagger, Powder, Poison, Purse | 0.08 | 0.4 | 12 |

| Stat | Value |
|---|---|
| Payout % (RTP) | tuned to ~96.3% (Le Bandit: 96.34%) |
| Volatility | Medium, top win 10,000x |

## Game rules: Kel'Thuzad's Plague Crew

Chaos Crew 2 rules: 5 reels x 5 rows, **19 fixed lines**, 3 or more of a kind from the left.

- **Mr. Bigglesworth** is wild with a multiplier (x2-x20); several in one win multiply.
- **Epic Drop**: at random a base spin becomes one bonus spin with at least 5 skulls and cats.
- **3 / 4 Naxxramas Sigils** start the **Bonus / Super Bonus**: a multiplier over every reel
  (from 1x) and 3 respins, reset whenever something lands. **Plague Skulls** add 1x-100x to
  their reel, **Bigglesworths** multiply it x2-x20. **Sticky** ones act every spin; **Epic**
  ones act on every reel. Every reel's multiplier is paid at the end. The Super Bonus's first
  spin has at least 7 symbols.
- A **Favour of Kel'Thuzad** with the sigils plays the bonus three times and pays the best.
- **Bonus Hunt 5x**, **Epic Drop spins 200x**, buys **Bonus 100x**, **Super 250x**, and with
  **BEST OF** lit **200x / 500x**.

| Line | 3 | 4 | 5 (x bet) |
|---|---|---|---|
| Phylactery | 3.24 | 8.1 | 16.2 |
| Cauldron / Frozen Rune | 1.62 | 4.86 | 12.15 |
| Abomination Hook / Ghoul Head | 0.81 | 3.24 | 8.1 |
| Bones, Runes, Candle, Talisman, Stitches | 0.16 | 0.81 | 3.24 |

| Stat | Value |
|---|---|
| Payout % (RTP) | tuned to ~96.3% (Chaos Crew 2: 96.3%) |
| Volatility | High, top win 20,000x |

## Game rules: Ahn'Qiraj's Hand of the Anubisath

Hand of Anubis rules: 5 columns x 6 rows, **cluster pays** (5 or more touching) with cascades.

- One **Red** and one **Blue Soul Orb** are wild with a multiplier from x1. They stay through
  the cascades and grow after every win they're in: Red by the size of the cluster, Blue by 1.
  Both in one cluster multiply each other. Everything resets every spin.
- **3 Qiraji Idols**: **The Underworld**, 10 free spins. Clusters add their symbols to the
  multiplier under each of their columns; **Anubisath Skulls** multiply a column x2-x10. A
  column only counts once a **Green Orb** wakes it (+3 spins). Each spin's win is multiplied by
  the awake columns added up.
- **4+ Idols**: **Judgment**, 3 respins on empty reels. Skulls add 1x-100x to their column,
  Anubisath Skulls multiply it (Epic ones every column), **Ice** banks a column, and an
  **Obsidian Crusher** takes every ice block in its column. Anything landing resets the
  respins; everything on the screen pays.
- **BUY** the Underworld 129x or Judgment 200x.

| Cluster | 5 | 8 | 11+ (x bet) |
|---|---|---|---|
| Qiraji Lord's Insignia | 1 | 5 | 60 |
| Sandworm Ring / Idol of War | 0.5 | 4 | 40 |
| Eye of C'Thun / Gold Scarab | 0.3 | 2 | 20 |
| Scarabs | 0.1 | 0.8 | 15 |

(Hand of Anubis's own 5 and 11+ pays; the sizes between are filled in.)

| Stat | Value |
|---|---|
| Payout % (RTP) | tuned to ~96.2% (Hand of Anubis: 96.24%) |
| Volatility | High, top win 10,000x |

## Game rules: Charlga's Blood Hoard

A Razorfen Kraul hoard of quilboar blood gems, on Piggy Bankin' Super Lock's rules.
5 reels x 3 rows, 20 fixed lines.

- **Bristleback Tusk** is wild on reels 2-5.
- **Razorfen Idols** are the scatter. 3 / 4 / 5 anywhere pay **2x / 15x / 100x** your bet right
  away and open the Blood Hoard with **the bonus you picked** (the LOCK / FREE buttons above
  the reels). The pick is sent with the spin, so it's part of what you commit to before the
  result exists; nobody can see the result and then switch bonuses. (The original asks at the
  trigger; picking in advance is what keeps every spin provably fair.)
- **Blood Gems** land on every reel. **6 or more** anywhere start the **Hoard Lock** straight away
  with 5 respins, whatever you picked.

| Bonus | How it plays |
|---|---|
| **Hoard Lock** | The gems lock, and every gem that lands locks too. Picked from idols, it's a guaranteed lock: the hoard tops the gems up to at least **6**, with 5 / 7 / 10 respins for 3 / 4 / 5 idols. At the end, touching gems **fuse**, biggest first: a 3x3 **COLOSSAL** gem (34-135x), 2x3 or 3x2 **GIANT** (13.5-67.5x), 2x2 **BIG** (6.75-34x). Each fused gem, and each lone gem (0.7-13.5x), cracks open for its prize. Fill all 15 spots for the **GRAND, 2000x**. A golden **Heart of Agamaggan** gem spins the **Thornwheel**: MINI 10x, MINOR 25x, MAJOR 100x, MAXI 500x, GRAND 2000x. |
| **Free Spins** | 10 / 15 / 25 spins with **line and idol wins doubled**. A tusk that lands on a reel **nudges** to fill the whole reel. 3+ idols pay again (x2) and add 10 / 15 / 25 spins (up to 100 in all). 6+ Blood Gems start a **Hoard Lock inside the free spins** (its prizes aren't doubled), then the spins carry on. |

**BUY** goes straight to your picked bonus: **55x** for the Hoard Lock (6 gems, 5 respins),
**51x** for 10 Free Spins (each is priced so it returns about 96%).

| Stat | Value (`tools/sim_boar.lua`) |
|---|---|
| Payout % (RTP) | ~96% either pick, ~96% on bought bonuses |
| Split | lines ~49%, idol pays ~1.3%, 6+ gem Hoard Locks ~21%, idol bonuses ~25% |
| Hit frequency | ~17% |
| Bonuses | 6+ gem Hoard Lock 1 in ~250 spins; idol bonus 1 in ~205 (a bonus of some kind 1 in ~113) |
| Averages | Hoard Lock ~52x, Free Spins ~48x |
| Hoard Lock | Thornwheel 1 in ~6 locks, ~1.8 fused gems per lock |
| Free Spins | about 10 spins per bonus |
| Top win | 10,000x (Piggy Bankin' Super Lock: 96.02%, Medium, 10,000x) |

## Game rules: Old Murk-Eye's Rainbow Catch

A murloc fishing trip on Le Fisherman's rules. 6 columns x 5 rows, **cluster pays**.

- 5 or more matching symbols touching up, down, left or right pay (5, 6, 7, 8-9, 10-11, 12+).
- Every win is a **super cascade**: every symbol of the winning kind leaves the grid, the rest
  drop and new ones fall in. The spots of each winning cluster become **golden shoals**.
- A **Rainbow Pearl** on the grid after the cascades opens every golden shoal into:

  | Opens into | What it does |
  |---|---|
  | Copper / silver / gold coin | 0.2-4x / 5-20x / 25-100x the bet |
  | Sea diamond | 150-500x |
  | Kelp charm (green) | multiplies the coins and nets next to it, x2-x20 |
  | Golden kelp | multiplies every coin and net on the grid, x2-x20 |
  | Murloc net | collects the coins around it |

  Multipliers on one coin add up (x3 and x5 make x8). A rare **Epic Pearl** turns the whole
  grid golden first.
- **Fin Tokens** start 10 free spins: 3 for **Murky Shallows** (golden shoals stay until a pearl
  opens them), 4 for **Sticky Tide** (the shoals stay all bonus and open on every pearl, coins
  worth 1x or more), 5 for **Abyssal Depths** (Sticky Tide with the meter already full).
- **The Mrrgl Meter** fills with Fin Tokens during a bonus. Every 5 is a level and +5 spins:
  1) the pearl opens as a kelp charm too, 2) as a net, 3) as golden kelp, 4) a pearl lands on
  every spin.

**Spin modes and buys** (buttons above the grid; the mode is part of the spin's commitment):

| Option | Cost | What you get | RTP |
|---|---|---|---|
| Spin | 1x | the base game | ~96.3% |
| Lure Spins | 3x every spin | Fin Tokens far more often: a bonus about 5x as often (1 in ~70), cluster and coin wins 2.4x | ~96.3% |
| Pearl Spins | 50x every spin | a pearl every spin, at least 3 shoals, coins 1x+ | ~96.1% |
| Epic Pearl Spins | 500x every spin | an Epic Pearl every spin | ~96.3% |
| Buy Murky Shallows | 60x | the 3-token bonus | ~96.3% |
| Buy Sticky Tide | 250x | the 4-token bonus | ~96.3% |

Measured with `tools/sim_fish.lua` (about 1M spins per mode):

| Stat | Value |
|---|---|
| Split (base) | clusters ~55%, pearl reveals ~20%, bonuses ~20% |
| Hit frequency | ~44% (Le Fisherman: ~42%) |
| Murky Shallows / Sticky Tide / Abyssal Depths | 1 in ~380 / ~6,000 / ~80,000 spins |
| Bonus averages | Shallows ~58x, Tide ~245x |
| Top win | 15,000x, Medium volatility (the bonuses swing hard) |

## Game rules: Al'Akir's Four Winds

The Windlord's throne in the Skywall, on Gates of Olympus's rules. 6 columns x 5 rows,
**pay anywhere**.

- 8 or more of a symbol **anywhere** on the grid pay (8-9, 10-11, 12+); they don't have to touch.
- Every win **tumbles**: the winning symbols blow away, the rest drop and new ones fall in, until
  no win is left.
- **Storm Orbs** (x2 to x500) can land on any spin and stay through the tumbles. When the tumbles
  end with a win, every orb on the grid adds up and multiplies that win.
- **Al'Akir's Sigil** is the scatter: 4 / 5 / 6 anywhere pay **3x / 5x / 100x** and start
  **15 free spins**.
- In the free spins a **total multiplier** builds: every orb that lands in a winning spin adds its
  value to the total, then the total multiplies that spin's win. It never goes down. 3+ sigils
  add 5 more spins.

| Option | Cost per spin | What it does | RTP |
|---|---|---|---|
| Spin | 1x | the base game | ~96.5% |
| Double Chance | 1.25x (rounded up to a whole copper) | sigils land more often: free spins about twice as often | ~96% |
| Buy Free Spins | 100x | 15 free spins straight away | ~96.5% |

Measured with `tools/sim_winds.lua` (720,000 spins over 12 seeds):

| Stat | Value |
|---|---|
| Split (base) | tumbles ~49.5%, orb multipliers ~23.5%, sigil pays ~1%, free spins ~22.5% |
| Hit frequency | ~28% |
| Free spins | 1 in ~430 spins (Double Chance: 1 in ~200), averaging ~96x |
| Top win | 5,000x, High volatility (Gates of Olympus: 96.50%, High, 5,000x) |

## Game rules: The Horseman's Hallow's Treats

The Headless Horseman's Hallow's End candy patch, on Sugar Rush's rules. 7 columns x 7 rows,
**cluster pays**.

- 5 or more matching treats touching **up, down, left or right** pay (5, 6, 7, 8, 9, 10-11,
  12-14, 15+). Diagonals don't count.
- Every win **tumbles**: the treats are eaten, the rest drop and new ones fall in, until no win
  is left.
- **Candle spots**: an eaten treat leaves its spot glazed. The next win on a glazed spot lights a
  **x2 candle** there, and each later win on it doubles it, up to **x128**. A cluster's win is
  multiplied by all the candles under it added together. In the base game the spots clear after
  every spin.
- **Wickerman Pumpkins** are the scatter: 3 / 4 / 5 / 6 / 7 anywhere start **10 / 12 / 15 / 20 /
  30 free spins**. In the free spins the glazed spots and candles **stay for the whole round**,
  and 3+ pumpkins add spins on the same table.

| Option | Cost per spin | What it does | RTP |
|---|---|---|---|
| Spin | 1x | the base game | ~96.5% |
| Buy Free Spins | 100x | 10 free spins straight away | ~96.5% |

Measured with `tools/sim_treats.lua` (960,000 spins and about 60,000 buys over 12 seeds):

| Stat | Value |
|---|---|
| Split (base) | tumbles ~73% (candles ~2%), free spins ~24% |
| Hit frequency | ~32% |
| Free spins | 1 in ~420 spins, averaging roughly 100x (very swingy: the candles snowball) |
| Top win | 5,000x, High volatility (Sugar Rush: 96.50%, High, 5,000x) |

## Game rules: Westfall's Most Wanted

The Defias Brotherhood on Westfall's wanted posters, on Wanted Dead or a Wild's rules. 5 reels x
5 rows, **15 fixed lines**; 3, 4 or 5 of a kind from the leftmost reel pay.

- The **Wanted Poster** is wild: it stands in for every paying symbol, and 5 wilds on a line pay the top prize.
- **Duel reels**: a VS symbol (reels 2-4) that is part of a win fills its whole reel, turns it
  wild and draws a multiplier from **x2 to x100**. Several duel reels on one winning line add
  their multipliers together, then multiply that line.
- Three bonus symbols; **3 or more of one kind anywhere** start its bonus:
  - **Deeprun Heist** (the Great Train Robbery): 10 free spins where every wild that lands
    **sticks** for the rest of the round.
  - **Duel at Sentinel Hill** (Duel at Dawn): 10 free spins where duel symbols land far more often.
  - **Dead Man's Hand**: 3 respins collecting wilds (up to 20) and multipliers (up to x31);
    every new one resets the respins to 3. Then 3 **showdown** spins: the collected wilds are
    dealt onto the board and every win is multiplied by the collected multiplier.

| Option | Cost per spin | RTP |
|---|---|---|
| Spin | 1x | ~96.4% |
| Buy the Deeprun Heist | 80x | ~96.3% |
| Buy the Duel at Sentinel Hill | 200x | ~96% |
| Buy the Dead Man's Hand | 400x | ~96% |

Measured with `tools/sim_wanted.lua` (1.9 million spins and 72,000 buys over 24 seeds):

| Stat | Value |
|---|---|
| Split (base) | line wins ~61% (duel reels ~44% of that), Heist ~14.5%, Duel ~11.5%, Dead Man's Hand ~9% |
| Hit frequency | ~22% (the original: 19.4%) |
| Bonuses | Heist 1 in ~520 spins, Duel 1 in ~1,700, Dead Man's Hand 1 in ~3,800 |
| Top win | 12,500x, High volatility (Wanted Dead or a Wild: 96.38%, High, 12,500x) |

## Game rules: Booty Bay Boys: Fully Loaded

The Bloodsail boys have been at sea a long, long time, and Booty Bay is their first port in
months. On Seamen's rules: 4 reels of 3-5-5-3 rows, **225 ways**; 3 or 4 of a kind from the
leftmost reel pay.

- The **Tramp Stamp Anchor** is wild. A **Message in a Bottle** pops its cork and spills 2 to
  4 of one paying symbol (every bottle on a spin shows the same one). **Flaming Grog** turns
  wild and gets its whole reel hot and bothered: Hot Spots all the way up.
- Every position has a **multiplier**, starting at x1. A way pays its positions' multipliers
  multiplied together.
- **They keep coming**: wins pay, then only the winning positions go again. Each one swells
  +1 (+2 on a **Hot Spot**) and a new Hot Spot lights. It goes on while there are wins.
- **Bombs** land on dry spins: a **Hairy Coconut** adds +5 to +100 to its position, a **Big
  Stick of Dynamite** blows its row and column clean, and a **Naval Mine** clears every low
  symbol. Cleared positions swell and refill, which can start more wins.
- **3 Shore Leave passes** start **Shore Leave** (5 spins); **4** start **Shipwrecked &
  Loaded** (7 spins, more Hot Spots). The multipliers and Hot Spots come along and stay up
  for the whole round. Afterwards you can go for **Sloppy Seconds**: one more spin on the
  board as it stands, priced from how loaded that board is.
- **Riding the Kraken**: a win of 20,000x ends the round.
- Big wins climb **Big Finish, Huge Load, Mega Load, Blown Away, The Motherlode**.

Symbols, high to low: Well-Hung Hammerhead, Oiled-Up Deckhand, Long John's Spyglass, Grabby
Squid, then Cream Rum, Pearl Necklace, Moist Clam, Sailor's Sausage and Loose Doubloon.

| Option | Cost per spin | RTP |
|---|---|---|
| Spin | 1x | ~97% (+/- 5) |
| Pump It Up (Shore Leave passes land more often) | 2.5x | ~95% |
| Big Load (every position starts at x3) | 9x | ~96% (+/- 3) |
| Bigger Load (every position starts at x6) | 80x | ~95% (+/- 5) |
| Buy Shore Leave | 100x | ~96% (+/- 6) |
| Lucky Dip (Shore Leave, or Shipwrecked & Loaded 31% of the time) | 220x | ~97% |
| Buy Shipwrecked & Loaded | 500x | ~96% (+/- 4) |
| Coconut Cream (Shipwrecked & Loaded, every bomb drop is two hairy coconuts) | 2000x | ~98% (+/- 2) |
| Sloppy Seconds | priced from the board | ~96% |

Measured with `tools/sim_booty.lua`, run on many cores with `tools/par_booty.js` (2.1 million
spins, 42,000 to 308,000 of each buy). The game is so top-heavy that even that many spins only
pin the base game to about +/- 5%. Pump It Up and Lucky Dip are worked out from their
measured trigger rates and the bonus averages, because their own results swing too much.

| Stat | Value |
|---|---|
| Hit frequency | ~20.1% (the original: ~20%) |
| Bonuses | 1 in ~253 spins; Shipwrecked & Loaded 1 in ~9,600 |
| Top win | 20,000x, High volatility (Seamen: 96.04%, High, 20,000x) |

## Game rules: Lady Katrana's Onyxia's Hoard

A straight Vegas hold-and-spin, on Dragon Link's rules. 5 reels x 3 rows, **25 lines** paying
left to right. **Onyxia** is wild on reels 2-5. No bonus buy.

- Every **Fireball** carries a prize: an amount (about 1x to 24x the bet) or the **MINI** or
  **MINOR** jackpot.
- **6 or more fireballs** start **Deep Breath**. The fireballs lock and the other spots respin.
  You get **3 respins**, and every new fireball locks and resets them to 3. When they run out,
  every fireball pays its prize. In Deep Breath a fireball can also carry the **MAJOR**.
- Fill all 15 spots for the **GRAND**.
- **3 Onyxian Eggs** (reels 2, 3 and 4) hatch **More Whelps!**: 6 free games on reels with the
  low symbols taken off. 3 eggs again add 6 more, and 6+ fireballs start Deep Breath, after which
  the free games carry on.

| Jackpot | Pays |
|---|---|
| MINI | 10x |
| MINOR | 30x |
| MAJOR | 300x |
| GRAND | 3,000x (all 15 spots) |

Symbols, high to low: Quel'Serrar, Drakefire Amulet, Onyxia Scale Cloak, Whelp Scale, then Hoard
Gold, Ruby, Sapphire, Emerald and Amethyst.

| Stat | Value |
|---|---|
| RTP | ~96% (`tools/sim_onyxia.lua`, 3.6 million spins: 95.9%) |
| Deep Breath | 1 in ~131 spins, averaging ~39x |
| More Whelps! | 1 in ~510 spins, averaging ~64x |
| GRAND | 1 in ~200,000 spins |
| Top win | 5,000x, High volatility (Dragon Link: 95-96%, High) |

## Game rules: Cairne Bloodhoof's Mulgore Gold

A straight Vegas ways game, on Buffalo Gold's rules. 5 reels x 4 rows, **1024 ways**: a symbol
pays when it lands on adjacent reels from the left, anywhere on each reel, and every combination
is a way. The **Sunset over Mulgore** is wild on reels 2, 3 and 4. No bonus buy.

- **3 / 4 / 5 Gold Coins** anywhere pay 2x / 10x / 20x the bet and start **the Stampede**: 8 / 15
  / 20 free spins.
- In the Stampede every Sunset wild carries **x2 or x3**, and the wilds in a way multiply
  together.
- **Golden Kodo** heads land in the Stampede. They pay as kodo and are collected, up to 15. At
  3 / 6 / 9 / 12 heads the Prairie Wolf, the Swoop, the Mountain Lion and the Plainstrider turn
  into Golden Kodo heads for the rest of the round.
- 2 / 3 / 4 / 5 coins in the Stampede add 5 / 8 / 15 / 20 spins.

Symbols, high to low: Kodo, Prairie Wolf, Swoop, Mountain Lion, Plainstrider, then War Drum,
Totem, Spear, Horn, Feather and Arrow.

| Stat | Value |
|---|---|
| RTP | ~96% (`tools/sim_kodo.lua`, 3 million spins, retuned from 97.2%) |
| Hit frequency | ~23% |
| The Stampede | 1 in ~200 spins, averaging ~50x |
| Top win | 5,000x, Medium volatility (Buffalo Gold: ~96%, Medium) |

## Game rules: Zin-Azshari's Queen Azshara

A straight Vegas line game, on Cleopatra's rules. 5 reels x 3 rows, **20 lines** paying left to
right. No bonus buy.

- **Queen Azshara** is wild on every reel and stands in for everything but the Well. A win she
  stands in for pays **double**. A line of only Azsharas pays her own pay (5 pay 10,000 coins,
  500x the bet).
- **2 / 3 / 4 / 5 Wells of Eternity** anywhere pay 2x / 5x / 20x / 100x the bet.
- **3 or more Wells** start **Eternal Night**: 15 free spins with **every win x3** (x6 with
  Azshara's double). 3 or more Wells again add 15 more spins, up to 180.

Symbols, high to low: Queen Azshara, Tidal Crown, Eye of Azshara, Moon Lily, Moon Key, then Pearl,
Sea Shell, Highborne Ring, Arcane Tome, Scroll and Moonsilk.

| Stat | Value |
|---|---|
| RTP | ~96% (`tools/sim_azshara.lua`, 3 million spins, retuned from 96.9%) |
| Hit frequency | ~38% |
| Eternal Night | 1 in ~190 spins, averaging ~38x |
| Top win | 10,000x, Medium volatility (Cleopatra: 95.02%, Medium, 10,000x) |

## Game rules: The Ironforge Mint's Ironforge Vault

The old three-reel classic, on Double Diamond's rules. 3 reels, **1 line** across the middle,
stepper strips with blanks between the symbols. No features, no bonus buy.

- The **Azerothian Diamond** is wild for every symbol. One Diamond in a win **doubles** it, two
  make it **x4**, and **three Diamonds pay 1000x** the bet.
- 3 Lucky Rubies pay 80x, 3 Gold Bars 40x, 3 Mithril Bars 25x, 3 Copper Bars 10x, and any 3 bars
  mixed pay 5x.
- **Tirisfal Apples** count anywhere on the line: 3 pay 10x, 2 pay 5x, 1 pays 2x. Once an apple
  is on the line, a Diamond counts as an apple too (and still doubles).

| Stat | Value |
|---|---|
| RTP | 96.13%, exact (`tools/sim_vault.lua` counts every stop; a 1 million spin check gave 95.3%) |
| Hit frequency | ~22% |
| Three Diamonds | 1 in ~62,000 spins |
| Top win | 1,000x, Medium volatility (Double Diamond: ~95%, 1,000 coins per coin on max bet) |

## Game rules: Ragnaros's Firelands 1000

The Firelands, on Gates of Olympus 1000's rules: the same grid as Four Winds, with bigger orbs,
a higher top win and wilder free spins. 6 columns x 5 rows, **pay anywhere**.

- 8 or more of a symbol **anywhere** pay (8-9, 10-11, 12+), and every win **tumbles**.
- **Molten Orbs** (x2 to **x1,000**) can land on any spin. When the tumbles end with a win, the
  orbs on the grid add up and multiply it.
- The **Eye of Sulfuras** is the scatter: 4 / 5 / 6 pay **3x / 5x / 100x** and start **15 free
  spins**, where a **total multiplier** builds from every orb in a winning spin. 3+ eyes add 5 spins.

| Option | Cost per spin | What it does | RTP |
|---|---|---|---|
| Spin | 1x | the base game | ~96% |
| Double Chance | 1.25x | free spins about twice as often | ~96.5% |
| Buy Free Spins | 100x | 15 free spins straight away | ~96% |

Measured with `tools/sim_firelands.lua` (2.4 million spins and 32,000 buys over 8 seeds). Hit
rate ~28%, free spins 1 in ~410. Top win 15,000x, High volatility (Gates of Olympus 1000:
96.50%, High, 15,000x). The x1,000 orbs make single runs swing by several percent.

## Game rules: Greatfather Winter's Smokywood Sweets 1000

Winter Veil in Smokywood Pastures, on Sugar Rush 1000's rules: Hallow's Treats' grid, with
ornaments up to x1,024. 7 columns x 7 rows, **cluster pays**.

- 5 or more matching sweets touching up, down, left or right pay, and every win **tumbles**.
- **Ornament spots**: a winning sweet marks its spot. The next win there lights a **x2
  ornament**, and every win after that doubles it, up to **x1,024**. A cluster's win is
  multiplied by its ornaments added together. In the base game the spots clear after each spin.
- **Winter Veil Bells** are the scatter: 3 / 4 / 5 / 6 / 7+ start 10 / 12 / 15 / 20 / 30 free
  spins, where the spots and ornaments **stay** all round. 3+ bells add spins.

| Option | Cost | What it does | RTP |
|---|---|---|---|
| Spin | 1x | the base game | ~96.5% |
| Buy Free Spins | 100x | 10 free spins straight away | ~96.5% |
| Buy Super Free Spins | 500x | 10 free spins with **every spot already lit at x2** | ~96.5% |

Measured with `tools/sim_smokywood.lua`. Hit rate ~32%, free spins 1 in ~400. Top win 25,000x,
Very High volatility (Sugar Rush 1000: 96.50%, High, 25,000x). The ornaments snowball, so even
runs of 20,000+ buys swing by several percent.

## Game rules: The Elders' Lunar Fortunes

The Lunar Festival, on 88 Fortunes' rules. 5 reels x 3 rows, **243 ways**, played at the full
bet (all five gold symbols live, all four jackpots in play).

- A symbol pays on adjacent reels from the left, anywhere on each reel; every combination is a way.
- The **Lucky Moonkin** is wild on reels 2 to 5.
- **The Moonkin Jackpot**: any spin with a Lucky Moonkin may start the jackpot pick. Twelve coins
  hide three each of **Mini (5x)**, **Minor (20x)**, **Major (100x)** and **Grand (1,000x)**; they
  turn over until three match, and that jackpot is won. Fixed jackpots, not progressive.
- **Elune's Gongs** land on reels 1, 2 and 3. Three start **10 free spins** on reels of only gold
  symbols, Moonkin and gongs. Three more add 10. The jackpot pick can start in the free spins too.

| Stat | Value |
|---|---|
| RTP | ~96% (`tools/sim_lunar.lua`, 1.8 million spins: ways ~57%, jackpots ~13%, free spins ~26%) |
| Hit frequency | ~21% |
| Jackpot pick | 1 in ~133 spins; the Grand about 1 in 30,000 |
| Free spins | 1 in ~300 spins, averaging ~80x |
| Top win | 2,500x, Medium volatility (88 Fortunes: ~96%, Medium) |

## Game rules: Short John Mithril's Gurubashi Brawl

Horde against Alliance in the Gurubashi Arena, on Fist of Destruction's rules (the
Megamultiplier edition). 5 reels x 4 rows, **14 fixed lines**, 3 or more of a kind from the
left. The **Gurubashi Idol** is wild; a line of wilds alone pays as the Stormwind Champion.

- Champions fight for a side: **Horde** (Orgrimmar Gladiator, Darkspear Brawler) or
  **Alliance** (Stormwind Champion, Ironforge Pit Fighter).
- **Gauntlets** (Horde red or Alliance blue, one per reel at most) turn their reel wild from where
  they land up to the top, but only when that makes them part of a win. On the way up each one
  punches every champion of the other side, and every wild: each punch adds **x2 to x200** to
  that reel. With no punches the reel is x1. A line through several gauntlet reels adds their
  multipliers together.
- **Short John's Chests** land on reels 1, 3 and 5. All three at once pay the top win, 15,000x.
- **3 / 4 Brawl Tokens** start **Arena Brawl / Grand Brawl**: 10 free spins. Every punch a side's
  gauntlet lands is a point of **Glory** for that side; 3 points win a **Champion's Charge**, a
  respin with at least that side's level of its gauntlets (3 in Arena Brawl, 4 in Grand Brawl,
  one more after each charge, up to 5). Gauntlets in a charge earn no Glory. 2 tokens give +2
  spins, 3 or more +4.
- A chest landing with the tokens makes it the **chest edition**: the crowd's roar multiplies
  every free spin and charge by x2 to x10.

| Mode | Cost | What you get |
|---|---|---|
| Normal | 1x | |
| Bonus Hunt | 3x | about 5x the chance of the free spins |
| Haymaker spins | 50x | 3+ gauntlets every spin, no tokens |
| Champion's Charge spins | 250x | 4+ gauntlets every spin, no tokens |
| Buy Arena Brawl | 110x | the free spins straight away |
| Buy Grand Brawl | 275x | the Grand Brawl straight away |

| Stat | Value |
|---|---|
| RTP | ~96.2% in every mode (`tools/sim_arena.lua`; Fist of Destruction: 96.23% to 96.32%) |
| Hit frequency | ~35% |
| Free spins | Arena Brawl 1 in ~270 spins, Grand Brawl 1 in ~6,400 |
| Buys | Arena Brawl averages ~106x, Grand Brawl ~264x |
| Top win | 15,000x, High volatility |

The free spins, charges and the roar swing hard, so even long runs differ by several percent;
the base game's figure is worked out from the exact token odds and the measured bonus averages.

## Game rules: Marin Noggenfogger's Gadgetzan Deathroll (player vs player)

A deathroll for 2 to 8 players at one house's table. You play the other players, not the house:
the pot is everyone's stakes, the house only holds it and referees, and it risks none of its gold.

- **Open a round** from the pit: pick **Last Man Standing** or **Sudden Death**, a start (100, 1,000
  or 10,000) and the seats (2 to 8). Your BET is the stake; everyone puts in the same. Others at the
  table **JOIN**; the round starts when the seats fill, or when the opener presses **START** with 2 or more.
- Everyone rolls in turn, 1 to the last number rolled. Who opens is drawn from the round's secrets.
  - **Last Man Standing**: roll a 1 and you're out; the range goes back to the start. The last one left
    takes the pot. Heads-up that's **2x** your stake.
  - **Sudden Death**: the first 1 loses their stake; everyone else splits the whole pot.
- **Rail bets** (Last Man only): players at the table who aren't in the round can **BACK** a player with
  their BET. The rail pool goes to everyone who backed the winner, in proportion to their bets. If
  nobody backed the winner, every rail bet is handed back.
- **Rake**: the house may take 0 to 3% of each pot and rail pool (default 0%). It's shown on the table
  before anyone sits and signed into the round, so it can't change mid-round. Set it with
  `/bilgewater pit rake <0-3>`.
- **Fair by design**: every seat commits to a secret before the round locks. The house signs the round's
  terms and every commitment; your client checks that, and that its own commitment is there, before it
  reveals its secret. The rolls come from all the secrets together, so nobody (player or house) can pick a
  number, and every client plays the round itself. Stakes, rail bets and winnings are entries on your
  signed ledger with the house, and your client checks each one against the round. A wrong or missing
  one freezes your books with that house until it's resolved.
- A seat that never sends its secret (offline, or walking away) **cancels the round**: nobody rolls,
  and every seat that revealed gets its stake back plus an even share of the missing stake. Rail bets
  are handed back and there's no rake. Walking away costs that seat its stake and can never buy anyone a
  second, different round. (In v0.21.0 and earlier the round was played without that seat, which let a house with
  two seats of its own redraw a round it was losing.) Your client counts the rounds it saw cancelled like
  this, by player and by house, and warns you at the table. A house still on the old rules can't take
  your seat, and you can't sit at one: update when the table says so.
- At the practice table, ROLL plays a round against goblin bots for show. No gold moves.

## Table games

Five table games share the cabinet with the slots. Each takes its bet before the draw: your
pick (a roulette spot, keno marks, a dice call) goes out with your seed commitment, so it's
locked in before the house reveals its seed. `tools/sim_tables.lua` checks every bet's exact
return and spins it.

### Gazlowe's Steamwheedle Roulette

European roulette: 37 pockets, one zero, the real layout. Click spots on the layout to place
chips (up to 10 a spin, one per spot; click a chip again to take it off, CLEAR takes them all),
then SPIN. Each chip is one bet, so three chips cost three times your bet, and every chip that
wins is paid. With several chips the bet per chip is capped so all of them together can't win
more than one chip's 36x at the house's max bet.

| Bet | Pays |
|---|---|
| A single number, 0 to 36 | 35 to 1 |
| A dozen, or a column ("2:1" at the end of each row) | 2 to 1 |
| Red / black, odd / even, 1-18 / 19-36 | 1 to 1 |

Zero loses every bet except a straight bet on 0. Every bet returns **97.3%** (36/37), the
real single-zero edge. Top win 36x.

### Mekkatorque's Tinker Town Keno

Video keno. Mark 1 to 10 of 80 numbers (click them, or QUICK PICK), then 20 balls are drawn.
Pays, x the bet (bet included), by marks and catches:

| Marks | Pays |
|---|---|
| 1 | catch 1: 3.8 |
| 2 | 2: 16 |
| 3 | 2: 2, 3: 49 |
| 4 | 2: 1, 3: 6, 4: 160 |
| 5 | 3: 3, 4: 15, 5: 820 |
| 6 | 3: 1, 4: 9, 5: 110, 6: 1,800 |
| 7 | 3: 1, 4: 3, 5: 25, 6: 400, 7: 5,000 |
| 8 | 4: 2, 5: 15, 6: 110, 7: 1,500, 8: 5,000 |
| 9 | 4: 1, 5: 5, 6: 45, 7: 500, 8: 4,000, 9: 5,000 |
| 10 | 5: 4, 6: 24, 7: 150, 8: 1,500, 9: 5,000, 10: 5,000 |

Every table returns 95.0% to 96.4%, worked out exactly. Top win 5,000x.

### Plugger Spazzring's Grim Guzzler Dice

Two tavern games, picked with the tabs:

- **Hi-Lo**: a roll of 1-100. Call **Over** or **Under** a line from 4 to 97. Over 50 wins on
  51-100, Under 50 on 1-49. A win pays 96 / your chance: over 50 pays 1.92x, over 90 pays
  9.6x, over 97 pays 32x.
- **Deathroll**: you and the house take turns. You roll 1 to the start (100, 1,000 or
  10,000), then each roll is 1 to the last roll. Whoever rolls a **1** loses. From starts this
  big, rolling first is as good as a coin flip (49.99% from 100), so a win pays 1.92x.
  **ROLL: BY HAND** makes each of your rolls wait for a click on ROLL (or SPIN), like /roll at
  the tavern; the house rolls on its own. The rolls are already fixed by the seed when the
  deathroll starts, so clicking sets the pace, not the numbers.

Every call returns 96%. Top win 32x.

### Rinling's Darkmoon Drop

Plinko at the Darkmoon Faire, on Stake's Plinko tables. A ball drops through a triangle of
pegs (**8 to 16 rows**). At every peg it goes left or right, 50/50, and lands in one of the
pockets along the bottom, which pays its multiplier of your bet. Pick the rows and **Low,
Medium or High risk** before you drop (part of your commitment). The edges pay the most and
are the rarest: High risk on 16 rows pays **1,000x** on either edge, 1 in 32,768 drops.
Every one of the 27 tables is Stake's own, and returns 98.9% to 99.2%
(`tools/sim_tables.lua` works each out exactly and spins it).

### Baron Revilgaz's Undermine Blackjack

Shoe blackjack at a goblin table, dealt one card at a time, on modern Vegas rules: 6 decks
(a fresh shoe every hand), **blackjack pays 6 to 5**, the **dealer hits soft 17**. The dealer
peeks under an ace or a ten. Double on any first two cards; split one pair once (double after
split allowed; split aces take one card each). No insurance, no surrender. With perfect basic
strategy it returns about 98% (`tools/sim_blackjack.lua`). No autoplay.

Fairness: the house deals each card as you act and reveals its seed when the hand ends; your
addon replays every card and every dealer draw against it. If you reload mid-hand, the house
settles the hand when you come back.

## Why it's provably fair

- **The host can't pick outcomes.** Before play starts, the host commits to a hash chain of
  200 secret seeds. Each spin reveals the next seed, and the player's addon checks it
  against the commitment before showing anything.
- **The player can't pick outcomes either.** The player locks in their own secret (sends
  only its hash) before seeing the host's seed.
- **Neither side can back out of a spin.** The outcome is SHA-256(host seed + player
  secret + spin number), so nobody knows it until both secrets are locked in. A player
  who sees the seed and never reveals loses the bet after ten minutes; a host can't
  switch to a new seed chain in the middle of a spin or hand (the player's addon refuses).
- **Trades with items in them** are purchases, not deposits or payouts.
- **A host that goes quiet mid-hand** is noted on its record in your host list.
- **Both clients get the same result.** Each addon computes every spin itself. Both keep
  a ledger and flag any mismatch.
- **Cheating stops play.** If the host's seed check ever fails, the machine stops and
  tells the player to cash out.

- **Books that disagree freeze.** Deposits, spins and payouts stop between the two until both
  addons accept a fix (see "Balances, cash-outs and disagreements").

What it **can't** stop: the host can refuse to trade the money back. The addon can't
see the host's real gold either, only what the host's addon reports. Only play with
hosts you trust. Every deposit, spin and payout is kept in `/bilgewater log` as a record.

## Notes

- Symbol art uses built-in WoW icons. Each symbol lists fallback icons in `Engine.lua`
  (`sym(...)`), and the first one the client has is used.
- The cabinet art, particles and sounds in `Media/` are generated by
  `tools/make_media.js` (procedural textures and synthesized sounds, no third-party
  assets).
- Blizzard's rules on gold gambling apply. A friends-only table is low-risk.
  Running a public "casino" (especially tied to real-money gold sales) has gotten
  players actioned.

## Themes and voices

Where the client has them, six machines sit on a real Classic loading screen behind a dark
shade: Scarlet Monastery (Hallow's Treats), the Deadmines (Most Wanted), Blackfathom Deeps
(Rainbow Catch), Razorfen Kraul (Blood Hoard), the battleground screen (Spirit Wolves) and
Gilneas or Shadowfang Keep (Gilneas Moonrage). If a
file is missing, the machine's own painted cabinet shows instead. On top of the addon's own
sounds, each game also plays the client's themed effects: loot coins on wins, fishing bobbers,
baby murlocs and murloc war cries, eating crunches and pumpkin soldiers, guns being loaded,
wind serpents and lightning, bubbling cauldrons and rocket chickens, worgen snarls and Genn
Greymane himself where the client has him.

Each game dresses the whole cabinet: Goblin Gumbo Kettles has the red-and-brass
cabinet with rising embers; Spirit Wolves has a night-blue Frostwolf eclipse cabinet,
a moon behind the marquee, frost-glass reels and falling snow; Gilneas Moonrage has a
foggy Gilneas rooftop cabinet under a full moon, pewter trim, claw-marked wild reels and drifting
fog with fireflies; Blood Hoard has a thorny
root-wood Razorfen cabinet with bone trim, a faceted blood-gem spin button, and thorns and
blood motes drifting across it; Rainbow Catch has a sea-green coast cabinet with caustic
light, sandy gold trim, golden shoal tiles, an iridescent pearl and bubbles rising through it;
Four Winds has an indigo storm cabinet with a lightning fork, silver-blue trim, crackling Storm
Orbs, lightning flashes and clouds blowing past; Hallow's Treats has a purple night cabinet with
a harvest moon and jack-o'-lanterns, pumpkin-orange trim, caramel-glazed spots, flickering candles
and autumn leaves falling; Most Wanted has a Westfall dusk cabinet with a windmill on the
skyline, weathered planks, parchment tiles, blazing duel reels and dust blowing across; Booty Bay
Boys has a pink-and-teak harbour cabinet over the Eastern Kingdoms loading screen, with bubbles
rising past; Onyxia's Hoard has an obsidian lair cabinet with lava cracks, a dragon's wing and a
heap of gold, over Blackrock Spire, with embers rising; Mulgore Gold has a golden-plains sunset cabinet with Thunder Bluff's
mesa, tall grass and a stitched hide frame, over the Kalimdor screen, with dust drifting by; Queen Azshara has a moonlit Zin-Azshari palace
cabinet over a glowing Well of Eternity with pearl-and-silver trim, over the Well of Eternity
screen (or Kalimdor), with bubbles rising; Ironforge Vault has a carved-stone hall cabinet
with a round brass vault door and forge light from below, over Uldaman (or Blackrock Depths), with embers rising; Firelands 1000 has a molten cabinet over
Molten Core (or the Firelands), with embers rising; Smokywood Sweets 1000 has a snowy night with a
garland of lights over Wintergrasp, with snow falling; Lunar Fortunes has a red-and-gold festival
cabinet over the Kalimdor screen (or Hyjal), with wisps drifting; Gurubashi Brawl has the arena pit seen from the stands, torchlit crowd, sand floor, Horde red and Alliance blue banners, over an arena screen (or Zul'Gurub), with dust drifting by. The table games have
their own tables: red felt and brass for roulette, gnomish steel and gears for keno, and the Grim Guzzler's
wood and lava glow for dice, a Stranglethorn green felt with a card shoe for blackjack, and a purple-and-gold Faire tent with
marquee bulbs and confetti for Darkmoon Drop.

Voice lines come from the game's own sound files (no audio is shipped for them):
Gallywix and goblin vendors for the Kettles, Drek'Thar and orc voices for the
Wolves, plus real ghost-wolf howls; Charlga Razorflank and real quilboar grunts and squeals
for Blood Hoard; Mr. Mrglglrm and real murloc gurgles (and the baby murloc dance) for Rainbow
Catch; Asim al Akir, Prince Thunderaan, air elementals, wind gusts and real thunderclaps for
Four Winds; the Headless Horseman and his laugh for Hallow's Treats; Edwin and Vanessa VanCleef and real
gunfire for Most Wanted; Bloodsail pirates, Booty Bay goblins, parrots, gulls and ship's cannon for
Booty Bay Boys; dragon roars, whelps and huge wing flaps for Onyxia's Hoard;
Cairne Bloodhoof, kodo bellows and plainstriders for Mulgore Gold; Queen
Azshara and her naga for Queen Azshara; Brann Bronzebeard and the
blacksmith's anvil for Ironforge Vault; Gazlowe at the roulette wheel,
Mekkatorque and cheering gnomes at keno, dwarves at the Grim Guzzler's dice, and Baron Revilgaz and goblin dealers at
blackjack; Ragnaros and Majordomo Executus, lava and eruptions for Firelands 1000; a dwarf
greeter, crowd cheers, a yeti and bells for Smokywood Sweets 1000; night elf greeters, the elders
and festival fireworks for Lunar Fortunes; pirates, orcs, the roaring crowd and heavy hits for Gurubashi Brawl; Faire barkers and gnome carnies for Darkmoon Drop. If your client lacks a newer recording, the next-oldest one is used, and the howl,
grunts, gurgles, gusts, thunder, laugh and gunfire fall back to the addon's own synth sounds.
