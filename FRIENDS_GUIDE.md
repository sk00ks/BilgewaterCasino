# Gallywix's Emporium: quick start for friends

Thanks for testing! This is a weekend soft launch, so expect rough edges. Please report
anything odd (see "Something broke?" below).

## 1. Install (2 minutes)

1. Unzip. Copy the `GallywixEmporium` folder into
   `World of Warcraft\_forever_\Interface\AddOns\`.
   Had an older test build? Delete the old `GallywixKettles` folder from `AddOns` first.
2. **Fully restart WoW** (not just `/reload`). The art and sounds only load at startup.
3. On the character screen, open **AddOns** and make sure **Gallywix's Emporium** is ticked. If it says "out of date", tick **Load out of date AddOns**.

Everyone at a table needs **the same build**. Type `/gallywix version`: it should match the
host's (for this weekend, `v0.18.7`). Older builds can't reach anyone on WoW: Forever (they whisper names the server doesn't know), so both of you need v0.18.7. If a house turns you away for a "different build",
grab the latest zip.

## 2. Try it with pretend gold first

- `/gallywix practice` opens a table with a pretend 5000g bank. No real gold moves.
- Click **GAME** on the machine (or `/gallywix menu` > Games) to pick one of 27 machines: 22 slots and five table games (Roulette, Keno, Hi-Lo dice with Deathroll, Blackjack, and Plinko).
- `<` `>` set the bet, **SPIN** spins, **PAYTABLE** shows the rules. **AUTO** and **TURBO**
  are there too.
- New this build: **Gurubashi Brawl**. Horde and Alliance gauntlets rise into wild reels and
  punch the other side's champions for x2 to x200; three of Short John's chests pay 15,000x.

## 3. Play for real at a friend's house

1. Stand near the host (same realm). `/gallywix play HostName` (or Menu > My Table).
2. They click **Host** on their popup. You're seated.
3. **Deposit**: type an amount and click **Deposit**. A trade window opens with the gold
   filled in; you both accept.
4. Spin. Your balance lives on the house's books, and both clients check every spin.
5. **Cash Out** when you're done, by trade. If the host is away, it goes on the debt board until they pay.

Only gold moved with these buttons counts. Each one is agreed by both addons first, and the
trade has to move exactly that amount. A trade you start by hand, or with a different amount, is
a private trade and isn't on either book. Table gold never moves by mail: mail can't be
checked by both addons, so gold you mail to a host isn't booked (they can return it).

Your max bet is whatever the house's gold can cover for the top win of the game.

## 4. Want to run a house?

`/gallywix house open`. Players' deposits are kept separate from your bankroll, and max bets
are sized so you can always pay every seat's top win. The **My House** tab shows what you
owe and has pay-out buttons.

## Good to know

- Every spin is **provably fair**: the house commits to its seeds before you spin and your
  client checks every result. What the addon *can't* do is force anyone to pay out, so only
  play at houses you trust.
- Gold only moves when someone clicks Accept or Send. The **Is it safe?** page in the menu
  (or `/gallywix safe`) spells out what the addon can and can't do with your gold.
- Don't take our word for the fairness: **History > SPIN CHECKER** re-runs any spin on your
  own PC and shows every check, and **REPLAY** plays it again with the proof, your bet and your balance beside the machine. `/gallywix verify` does the
  last spin in chat.
- Next to every max bet you'll see the **most one spin can pay** at that house.
- Roulette takes up to 10 chips a spin; Deathroll has **ROLL: BY HAND** if you want to click
  every roll yourself.
- Moving gold for games of chance is at your own risk under Blizzard's rules. Keep it
  among friends; the addon never advertises.

## Gallywix Net: who's around

Menu > **Gallywix Net** (or `/gallywix net`) shows everyone with the addon who's online, a net
chat (one line every 10 seconds each, so nobody can flood it), and your communities.

- **Finding each other:** join a community whose name starts with **Gallywix** (the page
  offers an invite when one exists). The addon also finds addon users in your guild, group
  and friends list, and anyone you've played with. In a city, **Say hello** finds players
  standing near you.
- **First time?** A **Welcome to Gallywix Net** popup offers a community to join. Join it:
  that's how other addon players find you. The **Communities** list on the Gallywix Net page shows
  every Gallywix community on the net with its **join code** and a **JOIN** button; a new one shows
  up there (and in your chat) as soon as anyone hears of it. `/gallywix communities` lists them too.
- **Got a "Join Gallywix Net" popup?** A community member's addon invited you. Click
  **Join** and you're in; **No thanks** and you won't be asked again for a week.
- **Leading a community?** Your addon invites addon users who are in no community for you
  (`/gallywix autoinvite off` to stop it). When it's nearly full the addon asks you to make the next one
  (e.g. *Gallywix Net 2*). Give it an invite link that never expires (Communities window, Invite
  Members) and the addon puts its join code on everyone's list by itself; `/gallywix invite <code>` also works.
- **Several characters?** Tick **Link my characters** so the reputation you earn on one
  counts for all of them. Each character's own key signs the link, so nobody can fake it.
- `/gallywix chat <text>` talks on net chat; `/gallywix mute Name` hides someone (or
  right-click them in the list).

## Something broke?

Type `/gallywix bug what you saw`, e.g. `/gallywix bug reels froze on Onyxia after free spins`.
A box opens with the report already selected: **Ctrl+C**, then paste it to the host on
Discord or in a whisper. It includes your build, the table, your last spins and any Lua
errors from the addon. Nothing is sent automatically.

Useful commands (`/casino` works the same as `/gallywix`; the old `/kettle` still works too): `/gallywix` (machine), `/gallywix menu`, `/gallywix leave`, `/gallywix log`,
`/gallywix voices off`.
