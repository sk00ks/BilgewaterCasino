-- A small house (90c at risk) still offers the games whose top win it can cover,
-- each game's max bet from its own top win, on the player's client and the house's.
-- node run.js test_smallhouse.lua
local T = dofile("harness.lua")
local check, pump = T.check, T.pump
local GOLD = 10000

local host = T.newClient("Jessie", 1000 * GOLD)
local player = T.newClient("Stan", 50 * GOLD)
host.fire("PLAYER_LOGIN") player.fire("PLAYER_LOGIN")
local H = host.house()
local HN, PN = host.ns, player.ns
H.autoSeat, H.seats, H.bankroll = true, 1, 90 -- 90c at risk, one seat

print("1. per-game max bets at 90c")
player.env.SlashCmdList.BILGEWATERCASINO("play Jessie")
pump()
local ps, ha = player.session(), host.acct(player)
check(ps and ps.seated, "seated")
T.trade(player, host)
PN.RequestDeposit(1 * GOLD)
T.completeTrade()
check(ps.balance == GOLD, "1g deposited")
check(HN.HouseSeatRisk(H, ha) == 90, "house risks 90c on the one seat")
check(ps.risk == 90, "player was told the 90c seat risk")
check(ps.maxBet == 0, "the old base figure (5000x game) still rounds to 0 for old clients")
for _, c in ipairs({ { "blackjack", 12 }, { "roulette", 2 }, { "dice", 2 }, { "kettles", 0 }, { "arena", 0 }, { "plinko", 0 } }) do
  local id, want = c[1], c[2]
  local mine, theirs = PN.SeatGameMax(ps, id), HN.HouseMaxBet(H, ha, id)
  check(mine == want and theirs == want, ("%s (%dx): max bet %dc on both sides"):format(id, PN.Game(id).MAX_WIN_X, want))
end
local bets = PN.AllowedBets(ps, "blackjack")
print("      blackjack bets: " .. table.concat(bets, ", "))
check(#bets == 4 and bets[4] == 10, "blackjack offers 1c, 2c, 5c and 10c")
check(#PN.AllowedBets(ps, "kettles") == 0, "a 5000x slot offers no bet")
local n, ids = PN.PlayableGames(ps.risk, ps.cap)
check(n == 3, "3 games playable: " .. table.concat(ids, ", "))

print("2. a blackjack hand at the 10c max")
local before = ha.nonce
assert(PN.Spin(10, "blackjack"), "hand wasn't sent")
pump()
for _ = 1, 8 do
  if not (ps.pending and ps.pending.table and ps.pending.table.at and not ps.pending.acting) then break end
  PN.DealtAct("S") pump()
end
check(ha.nonce == before + 1 and not ha.pending, "the house dealt and settled it")
check(ps.balance == ha.balance, "balances agree: " .. PN.Money(ps.balance, true))

print("3. the house still decides")
local ok = PN.Spin(5, "kettles")
check(not ok, "the player's client won't send a 5c bet on a 5000x slot")
ps.risk = 10 ^ 9 -- spoofed
before = ha.nonce
assert(PN.Spin(5, "kettles"), "spin wasn't sent")
pump()
check(ha.nonce == before and not ha.pending, "house refused it")
check(ps.risk <= 90, "and sent the real seat risk back")

print("4. an older house (base only) still works")
PN.SetSeatLimits(ps, 2, nil)
check(ps.risk == 2 * 4999 and PN.SeatGameMax(ps, "kettles") == 2, "base 2c = 2c on a 5000x game, as before")
PN.SetSeatLimits(ps, 0, "90")
check(ps.risk == 90, "a new house's risk wins")
ps.risk = nil
check(PN.SeatRisk(ps) == 0, "a saved session from an older build falls back to its base")

print("5. house page and lobby")
local line = PN.Lobby.PlayableLine
local txt = line(90, 0)
print("      " .. txt)
check(txt:find("3 of %d+ games playable") and txt:find("Next:"), "house page names the playable games and the next one")
print("      " .. line(0, 0))
check(line(0, 0):find("No games playable"), "an empty bankroll says no games")
check(line(10 ^ 9, 0):find("All %d+ games"), "a big bankroll says all games")
H.bankroll = 0
host.fire("PLAYER_MONEY") pump()
check(ps.risk > 90 and PN.SeatGameMax(ps, "arena") > 0, "a bigger bankroll reaches the player at once (LIM on risk)")
local top = HN.HouseTopPayout(HN.HouseSeatRisk(H, ha), 0)
check(top > 0, "biggest payout " .. HN.ShortGold(top))
print("PASSED test_smallhouse")
