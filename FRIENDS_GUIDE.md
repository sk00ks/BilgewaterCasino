# Bilgewater Casino: quick start for friends

Thanks for testing! This is still a test build (English only, made for WoW: Forever), so expect rough edges.
Please report anything odd (see "Something broke?" below).

## 1. Install (2 minutes)

1. **CurseForge app:** set the game version to **Forever** first (otherwise it fetches Retail
   files), then install Bilgewater Casino. **By hand:** unzip and copy the `BilgewaterCasino`
   folder into `World of Warcraft\_forever_\Interface\AddOns\`.
   Had an older test build? Delete the old `GallywixEmporium` folder from `AddOns` first.
2. **Fully restart WoW** (not just `/reload`). The art and sounds only load at startup.
3. On the character screen, open **AddOns** and make sure **Bilgewater Casino** is ticked. If it says "out of date", tick **Load out of date AddOns**.

Everyone at a table needs **the same build**. Type `/bilgewater version`: it should match the
host's (for this release, `v0.21.1`). v0.20.0, v0.21.0 and v0.21.1 share a build fingerprint,
so slots and table games still mix, but update anyway: the newer fixes protect whoever has them.
**Gadgetzan Deathroll needs v0.21.1 on every seat and the house** (its round rules changed). A
v0.19 client (still called Gallywix's Emporium) can't sit with any of them. If a house turns
you away for a "different build", update.

## 2. Try it with pretend gold first

- `/bilgewater practice` opens a table with a pretend 5000g bank. No real gold moves.
- Click **GAME** on the machine (or `/bilgewater menu` > Games) to pick a machine: 22 slots,
  five table games (Roulette, Keno, Hi-Lo dice with Deathroll, Blackjack and Plinko) and
  **Gadgetzan Deathroll**, where you play the other players instead of the house.
- `<` `>` set the bet, **SPIN** spins, **PAYTABLE** shows the rules. **AUTO** and **TURBO**
  are there too.
- Big wins and bonuses bring out your own character and the machine's NPC or creature. Settings
  has a box to turn that off and **PREVIEW WIN EFFECTS** to see it.

## 3. Play for real at a friend's house

1. Stand near the host. `/bilgewater play HostName` (or Menu > My Table).
2. They click **Host** on their popup. You're seated.
3. **Deposit**: type an amount and click **DEPOSIT BY TRADE**. The house's addon has to agree
   first; then a trade window opens and the gold is filled in. Check the amount, and both of
   you click Trade. If your client didn't take the amount, the note beside the trade window
   says so: type it in yourself or click **REFILL**.
4. Spin. Your balance lives on the house's books, and both clients check every spin.
5. **Cash out** when you want your gold back (see below).

**Only gold moved with these buttons counts.** Each one is agreed by both addons first, and the
trade has to move exactly that amount, one way, with no items. A trade you start by hand, a
cancelled one, or one with a different amount is a private trade and isn't on either book.
Table gold never moves by mail: mail can't be checked by both addons, so gold you mail to a
host isn't booked (they can send it back).

Your max bet is whatever the house's gold can cover for that game's top win.

### Your balance and cashing out

- **Your balance stays with the house until you cash out.** Leaving, going offline or being
  stood up loses the seat, never the gold, and nothing is asked for on your behalf: cashing
  out is always your own click.
- **Cash out** with **CASH OUT BY TRADE** on My Table, **ASK FOR PAYOUT** beside the host on the
  debt board ("Your gold with hosts"), or `/bilgewater cashout HostName [copper]`. It works when
  you're not seated and when the host is offline: the request goes out as soon as both of you
  are online. `/bilgewater cashout cancel HostName` takes it back.
- **The host's addon signs a receipt** for your request when it hears it. Your request also
  goes on the debt board at once, showing how long it has been unpaid, and the page shows
  "seen by N Bilgewater Net members; the host's addon has (not) confirmed it". (N is a guide:
  one person can play many characters.)
- **Settings > "Cash-out point"** only stops autospin when your balance reaches it and reminds
  you to cash out. It doesn't ask the host for anything.

### When the books disagree

- If your book and the house's book ever disagree, the account **freezes on both sides**: no
  spins, deposits or payouts between you until it's sorted. My Table shows FROZEN and why.
- **BOOKS** (on My Table, or `/bilgewater dispute HostName`) puts both books side by side. Both
  addons first try to fix it themselves: a deposit or payout the house booked that neither
  addon agreed to is reversed, and an agreed trade that never got booked is added. Anything
  else needs a correction.
- **A correction counts only when both addons accept it.** The house offers it, your addon shows
  the amount, the reason and your new balance, and you click Accept or Reject. A rejected one
  stays disputed on both sides. Nobody can change your balance on their word alone.
- **Trade warnings:** if the other player's addon goes silent or offline in the middle of a
  table trade, your addon writes a signed note of what it saw. It doesn't book or freeze
  anything; it's evidence for the books window and shows beside their name as "flagged by"
  and who. Only reports that carry the flagged player's own signature on a trade offer to the
  reporter count, so nobody can flag a player they never traded with. If you're flagged,
  answer it: `/bilgewater flags answer <their name> <your answer>` (shown beside the flag).
  `/bilgewater flags [name]` lists them.

## 4. Want to run a house?

`/bilgewater house open`. Players' deposits are kept separate from your bankroll, and max bets
are sized so you can always pay every seat's top win.

- **My House** shows each player's **BALANCE** and **CASH-OUT ASKED** apart, with TRADE,
  BOOKS and STAND UP buttons. **PAY NEXT** opens a trade with the player whose cash-out has
  waited longest; their addon still has to accept before the gold goes in.
- A trade you or the addon got wrong is fixed with a correction the player must accept:
  `/bilgewater house paid <name> <copper> [reason]` or `/bilgewater house received <name>
  <copper> [reason]`, or the Credit and Debit buttons in the BOOKS window.
- `/bilgewater stats house` shows your house's totals: spins hosted, gold cashed in and out,
  house net, by game and by player.
- **Rehearse a busy house** (Settings) runs 4 to 40 bot seats against a pretend house inside
  your own client, to watch max bets and checks under load. Nothing is sent and no gold moves.
- Running Gadgetzan Deathroll? Your house only holds the pot and referees. You may take a rake
  of 0 to 3% (default 0): `/bilgewater pit rake <0-3>`. Players see it before they sit.

## Stay safe

- **Every spin is provably fair**: the house commits to its seeds before you spin and your
  client checks every result. What the addon *can't* do is force anyone to pay out, so only
  play at houses you trust and keep deposits small with new ones.
- **Gold only moves when someone clicks Trade.** The **Is it safe?** page in the menu
  (or `/bilgewater safe`) spells out what the addon can and can't do with your gold.
- **Fake rolls mean nothing.** A real `/roll` is a yellow system message. A "rolls 37 (1-100)"
  line in /say, a whisper or coloured text is just typing. The addon never takes rolls from
  chat: Deathroll uses secrets every player commits to in advance.
- **Gold counts at a table only through the addon's agreed trade.** Mail, a hand trade and
  promises in chat don't count.
- **Run only addons you trust alongside this one, and never share your `WTF` folder** (or its
  SavedVariables). It holds your character's signing key: whoever has it can sign as you.
  If you ever shared it, or think your key leaked, type `/bilgewater rotate-key revoke` and then
  `/reload`. Your old key hands over to a new one; your balances, debts and cash-outs stay as
  they are. What the old key signed still counts: type `/bilgewater deny` to see debt-board
  records under it and deny any you didn't sign (they show as disputed). (`/bilgewater rotate-key` swaps keys without the hurry, once a day.)
- **"Key change pending, unconfirmed"** beside someone means another player passed on a key change
  for them. It counts only once they show you the new key themselves (a whisper, a seat, a trade);
  until then nothing changes and nothing freezes. **"Signing key contested"** means they sent you
  two different key changes themselves: gold with them freezes until they show you one key
  (`/bilgewater rotate-key confirm` on their side). "New key, unverified" means their key changed
  with no handover from the old one: be careful.
- **Linked characters are public.** If you tick Link my characters, the addon signs and posts
  every character on this account (both factions) to Bilgewater Net, and everyone on the Net
  can see they belong together. Debt claims and host records travel the net too.
- **Don't take our word for the fairness:** **History > SPIN CHECKER** re-runs any spin on
  your own PC and shows every check, and **REPLAY** plays it again with the proof, your bet and
  your balance beside the machine. `/bilgewater verify` checks the last spin in chat.
- Next to every max bet you'll see the **most one spin can pay** at that house.
- Moving gold for games of chance is at your own risk under Blizzard's rules. Keep it
  among friends; the addon never advertises.

## Bilgewater Net: who's around

Menu > **Bilgewater Net** (or `/bilgewater net`) shows everyone with the addon who's online, a net
chat, and your communities. You only see players, houses and communities on your own faction
(and realm, where the client tells the addon its realm).

- **Net chat:** one line every 10 seconds each, so nobody can flood it. Long messages wrap, up
  to 480 characters (sent as up to 3 lines). Net chat also shows in your chat window:
  `/bilgewater netchat off` (or the checkbox on the page) turns that off.
- **Finding each other:** join a community whose name starts with **Bilgewater**. The addon also
  finds addon users in your guild, group and friends list, and anyone you've played with.
- **First time?** A **Welcome to Bilgewater Net** popup offers a community to join. Join it:
  that's how other addon players find you. The **Communities** list shows every Bilgewater
  community on the net with its **join code**. **JOIN** puts Blizzard's own invite link in your
  chat (click it to open WoW's join window) and shows the code to copy. `/bilgewater communities`
  lists them too.
- **Got a "Join Bilgewater Net" popup?** A community member's addon invited you. Click
  **Join** and you're in; **No thanks** and you won't be asked again for a week.
- **Leading a community?** Your addon invites addon users who are in no community for you
  (`/bilgewater autoinvite off` to stop it). When it's nearly full the addon asks you to make the
  next one (e.g. *Bilgewater Net 2*). Give it an invite link that never expires (Communities
  window, Invite Members) and the addon puts its join code on everyone's list by itself;
  `/bilgewater invite <code>` also works.
- **Several characters?** Tick **Link my characters** so the reputation you earn on one
  counts for all of them. Each character's own key signs the link, so nobody can fake it.
- `/bilgewater chat <text>` talks on net chat; `/bilgewater mute Name` hides someone (or
  right-click them in the list).

## Something broke?

Type `/bilgewater bug what you saw` (or `/casino bug`), e.g. `/bilgewater bug reels froze on Onyxia after free spins`,
or click the **!** button at the top right of the casino window. A box opens with:

1. The report, already selected: press **Ctrl+C**.
2. Two links to copy (click one, Ctrl+C): a **new GitHub issue** (it opens a bug report form)
   and the **CurseForge page**. WoW can't open a browser, so paste the link into yours.
3. In the form, say what you did, what you expected and what happened, then paste the report.

The report has your build and fingerprint, client, table, last ledger entries and log lines,
and any Lua errors from the addon. It never holds keys or seeds; it does name the house you sit
at, so blank names out if you'd rather. You can also paste it to the host on Discord or in a
whisper. Nothing is sent automatically.

Useful commands (`/casino` works the same as `/bilgewater`):
`/bilgewater` (machine), `/bilgewater menu`, `/bilgewater leave`, `/bilgewater cashout <host>`,
`/bilgewater dispute <name>`, `/bilgewater debts`, `/bilgewater stats`, `/bilgewater log`,
`/bilgewater voices off`.
