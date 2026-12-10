-- Money above 214,748g (2^31 copper) in signed texts, wire numbers and displays (#58).
-- What this proves, honestly: the harness (Fengari) has 32-bit integers but 64-bit floats,
-- and the numbers here go through the float path the game uses. It shows that every signed
-- text formats big sums with %.0f (never %d, which is 32 bits in Windows WoW), that the
-- text for amounts under 2^31 is unchanged, and that a statement or receipt over a big
-- amount checks out after a trip over the wire. It can't show what Lua 5.1's own %d does.
--   node run.js test_bigsums.lua
local T = dofile("harness.lua")
local check = T.check

local c = T.newClient("Grizzle", 1000)
c.fire("PLAYER_LOGIN")
local ns, F = c.ns, c.ns.Fair
local BIG = 3000000000.0           -- 300,000g in copper: past 2^31
local HUGE = 123456789012345.0     -- far past it, still exact in a double
local function wire(x) return ns.WireNumber(("%.0f"):format(x)) end

print("1. the numbers survive the wire")
check(wire(BIG) == BIG and wire(HUGE) == HUGE, "300,000g and 12,345,678,901g read back exactly")
check(ns.Money(BIG, true) == "300000g", "shown as 300000g: " .. ns.Money(BIG, true))
-- (Fengari is Lua 5.3: a float above 2^31 prints as "67.0"; Lua 5.1 in game prints "67")
local shown = ns.Money(BIG + 1234567, true):gsub("%.0([gsc])", "%1")
check(shown == "300123g 45s 67c", "with silver and copper: " .. shown)

print("2. signed texts use %.0f")
check(F.Statement("H", "P", 7, ("a"):rep(64), BIG):find("|3000000000$"), "a ledger statement")
check(F.CashText("H", "P", 3, BIG) == "BWCASH|H|P|3|3000000000", "a cash-out receipt: " .. F.CashText("H", "P", 3, BIG))
-- under 2^31 the receipt text is what %d gave, so receipts from older builds still check out
for _, v in ipairs({ 0, 1, 99, 10000, 2147483647, 1234.0 }) do
  assert(F.CashText("H", "P", 12, v) == ("BWCASH|H|P|12|%d"):format(math.floor(v)), "same text as %d for " .. v)
end
check(F.CashText("H", "P", 12, 77.9) == "BWCASH|H|P|12|77", "a fraction is cut toward 0, as %d did")
check(true, "receipts for amounts under 2^31 read exactly as before")
local G = ns.PitEngine
check(G.ResultText("H", "1-x", "h", { BIG, 0 }, 0, {}, 0):find("|3000000000,0|"), "a Deathroll result")
local lt = G.LockText("H", "1-x", "last", 100, BIG, 0, { { name = "A", commit = "c" } }, { { name = "B", seat = 1, amount = BIG } })
check(lt:find("|3000000000|") and lt:find("R:B:1:3000000000"), "a Deathroll lock")
check(ns.TradeWatch.ProofText("A", "B", "TRI", "dep", BIG, 5):find("|3000000000|5$"), "a trade proof")

print("3. signatures over big amounts check out after the wire")
local _, pk = F.MyKey()
local text = F.Statement(c.name, "P", 9, ("b"):rep(64), BIG)
local sig = F.SignHex(text)
check(F.VerifyHex(pk, F.Statement(c.name, "P", wire(9), ("b"):rep(64), wire(BIG)), sig), "statement for 300,000g")
local rsig = F.SignHex(F.CashText(c.name, "P", 4, BIG))
check(F.VerifyHex(pk, F.CashText(c.name, "P", "4", "3000000000"), rsig), "receipt for 300,000g")

print("4. sums: the leaderboard and Deathroll settle in floats")
local L = { n = 0, wager = 0, won = 0, best = 0 }
for _ = 1, 3 do ns.Leaderboard.Add(L, "spin", BIG, BIG / 2) end
check(L.wager == 3 * BIG and L.won == 1.5 * BIG, "three 300,000g bets add up to 900,000g")
local pays = G.Settle(BIG, 2, { winners = { [1] = true } }, 0)
check(pays[1] == 2 * BIG and pays[2] == 0, "a heads-up pot of 600,000g pays the winner all of it")
local rp, rc = G.SettleRail({ { name = "a", seat = 1, amount = BIG }, { name = "b", seat = 2, amount = BIG } }, { winners = { [1] = true } }, 3)
check(rc == math.floor(2 * BIG * 3 / 100) and rp[1] == 2 * BIG - rc and rp[2] == 0, "a 600,000g rail pool, 3% rake")

print("test_bigsums PASSED")
