-- One house, one player, plus every feature through the machine.  node run.js test_session.lua
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run

local host = T.newClient("Gallywix", 1000 * 10000) -- 1000g
local player = T.newClient("Sassy", 300 * 10000)   -- 300g
host.fire("PLAYER_LOGIN") player.fire("PLAYER_LOGIN")
T.trade(player, host)

print("1. ask for a seat")
player.env.SlashCmdList.BILGEWATERCASINO("play Gallywix")
pump()
check(host.popups[1] and host.popups[1].which == "BILGEWATERCASINO_INVITE", "host is asked to seat a new player")
host.ns.HouseSeat(player.name)
pump()
local ps, hs = player.session(), host.acct(player)
check(ps and ps.seated and hs and hs.seated, "player is seated, house has an account")
check(ps.lastHash == hs.chain[0], "player holds the house's seed commitment")

print("2. deposit 50g through the trade window")
player.ns.RequestDeposit(50 * 10000)
pump() run(0.3, true) -- (the house accepts the offer, then the gold goes in)
check(T.tradeOpen() and player.tradeMoney == 500000, "trade opened with 50g filled in")
T.completeTrade()
check(ps.balance == 500000 and hs.balance == 500000, "both ledgers show 50g")
check(player.money == 250 * 10000 and host.money == 1050 * 10000, "gold actually moved")
local _, maxBet = player.ns.AllowedBets(ps)
print(("      max bet = %s"):format(player.ns.Money(ps.maxBet, true)))
check(ps.maxBet == math.floor((1050 * 10000 - 500000) / 4999), "max bet covers a 5000x win from the house's own gold")

local seedX = 12345.0
local function lcg() seedX = (seedX * 16807.0) % 2147483647.0 return seedX / 2147483647.0 end
local UIp = player.ns.UI
print("18. Ironforge Vault plays through the machine")
local V = player.ns.VaultEngine
UIp:SetGame("vault")
check(UIp.game == "vault" and UIp.vault.stage:IsShown() and not UIp.window:IsShown() and not UIp.azshara.stage:IsShown(), "cabinet switched to Ironforge Vault")
local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
do
  local a1, a2 = V.Spin(stream(55)), V.Spin(stream(55))
  check(a1.totalX == a2.totalX and a1.steps[1].stops[3] == a2.steps[1].stops[3], "Ironforge Vault is deterministic")
  local W, S7, B3, B2, B1, A, B = V.WILD, V.SEVEN, V.BAR3, V.BAR2, V.BAR1, V.APPLE, V.BLANK
  local function x(a, b, c) local r = V.EvalLine({ a, b, c }) return r and r.x or 0 end
  check(x(W, W, W) == 1000, "3 Diamonds pay 1000x")
  check(x(S7, S7, S7) == 80 and x(S7, W, S7) == 160 and x(W, S7, W) == 320, "Rubies 80, one Diamond x2, two x4")
  check(x(B3, B3, B3) == 40 and x(B2, B2, B2) == 25 and x(B1, B1, B1) == 10, "bar triples")
  check(x(B3, B1, B2) == 5 and x(B3, W, B1) == 10, "any 3 bars 5, doubled by a Diamond")
  check(x(A, B, B) == 2 and x(B, A, A) == 5 and x(A, A, A) == 10, "apples anywhere: 2 / 5 / 10")
  check(x(A, W, B) == 10, "a Diamond counts as an apple and doubles it")
  check(x(W, B, B) == 0 and x(W, W, B) == 0 and x(S7, S7, B) == 0 and x(B, B, B) == 0, "no pay without a full line or an apple")
  for r = 1, 3 do
    local s = V.Strips[r]
    local nb = 0
    for k = 1, #s do if s[k] == B then nb = nb + 1 end end
    check(nb >= #s / 2, "reel " .. r .. " is a classic stepper (half blanks or more)")
  end
end
local want = {
  { name = "a line win", test = function(st) return st.type == "spin" and st.best and st.best.kind == "three" end },
  { name = "an apple", test = function(st) return st.type == "spin" and st.best and st.best.kind == "apple" end },
  { name = "a Diamond multiplier", test = function(st) return st.type == "spin" and st.best and st.best.mult >= 2 end },
  { name = "a dead spin", test = function(st) return st.type == "spin" and not st.best end },
}
local found = {}
for k = 1, 60000 do
  local res = V.Spin(lcg)
  for w = 1, #want do
    if not found[w] and want[w].test(res.steps[1], res) then found[w] = res end
  end
  local all = true
  for w = 1, #want do if not found[w] then all = false end end
  if all then break end
end
-- and the top award, built by hand
local g = { { V.BLANK, V.WILD, V.BLANK }, { V.BLANK, V.WILD, V.BLANK }, { V.BLANK, V.WILD, V.BLANK } }
want[#want + 1] = { name = "three Diamonds" }
found[#want] = { steps = { { type = "spin", grid = g, stops = { 0, 0, 0 }, line = { 1, 1, 1 }, best = V.EvalLine({ 1, 1, 1 }), win = 1000 },
  { type = "done", total = 1000, capped = false } }, totalX = 1000, capped = false, levels = {} }
for w = 1, #want do
  local res = found[w]
  if res then
    res.game = "vault"
    UIp:Play(res, 100, V.Payout(res.totalX, 100), 0)
    for _ = 1, 4000 do if not UIp.playing then break end run(20) end
    check(not UIp.playing, want[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ")")
  else
    print("  --  no spin found for " .. want[w].name)
  end
end
UIp:ToggleVaultPaytable()
check(UIp.vault.paytable:IsShown(), "paytable opens")
UIp:ToggleVaultPaytable()
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.vault.stage:IsShown(), "switched back to the kettles")

print("QUICK VAULT TESTS PASSED")
