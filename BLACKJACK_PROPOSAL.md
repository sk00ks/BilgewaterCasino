# Blackjack: how to keep it provably fair

Two decisions for the owner are at the bottom.

## The problem

Every game today works like this:
1. The player commits to a secret.
2. The house reveals its seed.
3. The player reveals the secret.
4. The whole spin follows from the two, and both clients compute it.

That's fine for slots, roulette, keno and dice, because the player makes no choices after the bet.

Blackjack has choices in the middle of the hand (hit, stand, double, split). Under the current order, the player's client knows both the seed and the secret before the first card is shown. So it knows the whole deck, including the dealer's hidden card and every card still to come. A modified client could play perfectly and win steadily.

## Recommended fix: the player reveals first, the house deals card by card

1. **Bet.** The player sends the bet **and its secret in the open** (no hash this time).
   - The house's seed for this hand is already locked: it sits in the house's committed hash chain, so the house can't change it.
2. **Deal.** The house works out the shuffled deck from `F.Stream(seed, secret, nonce)`. It sends the cards one at a time: two to the player and the dealer's up card.
   - The house knows the order, but that gives it nothing: the dealer has no choices (fixed rules).
3. **Play.** The player sends HIT / STAND / DOUBLE / SPLIT, and the house sends the next card each time. The dealer then plays out by the fixed rules.
4. **Settle.** The house reveals the seed. The player's client rebuilds the deck from seed + secret and checks every card that was dealt.
   - Any card that doesn't match is a provable cheat, flagged the same way a bad spin is today.
5. **Ledger and signatures:** same as now. One ledger entry per hand, signed by the house and countersigned by the player.

Why it's safe:
- **The house can't pick the cards.** It locked its seed before it saw the secret.
- **The player can't see ahead.** The house's seed stays hidden until the hand is over.
- **A stalled hand still comes out.** If the house stalls mid-hand, the next seed it reveals also gives away this hand's seed (each seed in the chain is the hash of the next one). A house that wants to hide a bad hand has to leave the table for good, and the player's signed balance still stands on the debt board.

What it costs:
- **New messages:** CARD, ACT and a hand-end message. That bumps PROTOCOL to 7.
- **A new kind of round:** a hand that stays open across several messages.
- **Size:** about the work of one big slot, plus tests (perfect-play cheater blocked, bad card caught, stalled hand).

The same design also enables **Video Poker** (hold/draw), which has the same problem.

## Decisions for the owner

**1. Which rules?** House games match the real thing, and in Blackjack the house edge is in the printed rules. Nothing hidden can be tuned.

| Rules (6 decks, dealer peeks, double any two, split once) | Return with perfect play |
|---|---|
| Blackjack pays 3:2, dealer stands on soft 17 | about 99.5% |
| Blackjack pays 3:2, dealer hits soft 17 | about 99.3% |
| Blackjack pays 6:5, dealer hits soft 17 (common in Vegas today) | about 97.9% |

Our slots sit around 96%. Real players don't play perfectly, so a 3:2 table really returns a bit less than these figures. Recommendation: **6:5, dealer hits soft 17**. It's the closest real-world table to the rest of the floor, and it's honest: the rules are on the felt.

**2. When?** Recommendation: **after the weekend soft launch.** It's a protocol change, and everyone would need to update at once.
