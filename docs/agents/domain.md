# Domain: what Bilgewater Casino is

A WoW: Forever addon where players gamble **in-game gold** (never real money) against each other.
One player runs a **house** that banks the games with their own gold; others with the addon sit
down at its **table**, deposit gold by trade, and play. 22 slots, 5 table games (Roulette, Keno,
Hi-Lo/Deathroll dice, Blackjack, Plinko) and one player-vs-player game (Gadgetzan Deathroll).
Player guide: [BilgewaterCasino/README.md](../../BilgewaterCasino/README.md); decisions and
history: [ROADMAP.md](../../ROADMAP.md).

## Key ideas

- **Provably fair.** Both clients compute every result from secrets committed in advance
  (a hash chain of server seeds plus the player's seed). Neither side can change an outcome
  after the bet. Any spin can be re-checked with the **spin checker**.
- **Ledger.** Every balance change is an entry in a hash-chained, Ed25519-signed ledger that
  both clients keep and countersign. Gold is booked only when both clients agreed to that exact
  transfer first.
- **Bilgewater Net.** A player network over addon messages and community channels that spreads
  open houses, signed host records and unpaid debts. No relay characters, no guild needed.
- **Practice table.** 5000g of pretend gold against a local bot house. Nothing is signed or booked.

## Terms

| Term | Meaning |
|---|---|
| House / host | The player banking a table with their own gold |
| Seat / player | A player sitting at a house's table |
| Deposit / cash-out / PAY OUT | Gold moving player-to-house, or house-to-player, by trade |
| Balance | What the house's ledger says a seated player holds there |
| Seat risk / max bet | What the house can cover per seat; each game's max = risk / (top win - 1) |
| Debt board | Signed list of unpaid cash-outs shown across Bilgewater Net, with their age |
| Dispute resolver | `/bilgewater dispute`: lines up both books and proposes or applies a correction |
| Freeze | A pair's books are held when the two clients disagree, until settled |
| Settlement | A hand correction; the player must accept it |
| Trade watch | Signed warning flag when an addon goes silent mid-trade |
| Protocol | `ns.PROTOCOL`: wire format version. Everyone at a table needs the same |
| Fingerprint | Hash of the engines' game tables (minus cosmetic fields). Same build needed at a table |
| RTP | Return to player; each slot is tuned to its original's published RTP (~96%) |
| Bonus buy / mode | Paid entry into a bonus or a different math mode, copied from the original slot |
| Rake | Deathroll only: house cut 0-3%, default 0, signed into the round |
| Harness | Fengari (Lua in node) test runner in `tools/`; not the real client |

## Things that are true on Forever specifically

- The client reports no realm: names are "First Surname".
- Addons can read community invite links but can't create them.
- The client's Lua uses doubles; the harness uses 32-bit integers.
