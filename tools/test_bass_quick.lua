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
local G = player.ns.BassEngine
for i = 1, 16 do
  local list = player.ns.AllowedBets(ps, "bass")
  local bet = list[(i % math.min(3, #list)) + 1]
  local buy = i == 5 and ps.balance >= bet * G.BUY_COST
  assert(player.ns.Spin(bet, "bass", buy), "spin " .. i .. " refused")
  pump()
  assert(ps.balance == hs.balance and ps.nonce == hs.nonce, "ledger mismatch at " .. i)
  run(60)
end
check(ps.balance == hs.balance, "16 real Big Splash spins kept both ledgers equal")

print("13. Big Splash plays through the machine")
UIp:SetGame("bass")
check(UIp.game == "bass" and UIp.bass.stage:IsShown() and not UIp.window:IsShown(), "cabinet switched to Big Splash")
do
  local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
  local a1, a2 = G.Spin(stream(77), nil, true), G.Spin(stream(77), nil, true)
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps, "Big Splash is deterministic")
  local g = { { 1, 1, 1 }, { 1, 1, 1 }, { 1, 1, 1 }, { 1, 1, 1 }, { 1, 1, 1 } }
  local _, x = G.EvalLines(g)
  check(math.abs(x - 10 * G.Pays(G.WILD, 5)) < 1e-9, "a screen of Nat Pagles pays the wild line on all 10 lines")
end
UIp:TogglePaytable()
check(UIp.bass.paytable:IsShown(), "paytable opens")
UIp:TogglePaytable()
local function has(t) return function(res) for _, st in ipairs(res.steps) do if t(st) then return true end end end end
local wwant = {
  { name = "line win", test = has(function(st) return st.type == "spin" and st.win > 0 end) },
  { name = "the hook pulls in a box", test = has(function(st) return st.type == "spin" and st.hook end) },
  { name = "modifiers before the free spins", test = has(function(st) return st.type == "mods" and #st.mods.list >= 2 end) },
  { name = "Nat Pagle collects fish", test = has(function(st) return st.type == "fs_spin" and st.collect > 0 end) },
  { name = "dynamite", test = has(function(st) return st.type == "fs_spin" and st.event and st.event.kind == "dynamite" end) },
  { name = "bazooka", test = has(function(st) return st.type == "fs_spin" and st.event and st.event.kind == "bazooka" end) },
  { name = "level up retrigger", test = has(function(st) return st.type == "fs_spin" and st.levelUp end) },
}
local wfound = {}
for _ = 1, 300000 do
  local res = G.Spin(lcg)
  for w = 1, #wwant do if not wfound[w] and wwant[w].test(res) then wfound[w] = res end end
  local all = true
  for w = 1, #wwant do if not wfound[w] then all = false end end
  if all then break end
end
wwant[#wwant + 1] = { name = "bought free spins" }
wfound[#wwant] = G.Spin(lcg, nil, true)
for w = 1, #wwant do
  local res = wfound[w]
  if res then
    res.game = "bass"
    UIp:Play(res, 100, G.Payout(res.totalX, 100), 0)
    run(1500)
    check(not UIp.playing, wwant[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ")")
    check(UIp.bass.fs == nil, "  free spins cleaned up")
  else
    check(false, "no spin found for " .. wwant[w].name)
  end
end
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.bass.stage:IsShown(), "switched back to the kettles")
print("QUICK BASS TESTS PASSED")
