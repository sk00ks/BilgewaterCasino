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
print("17. Queen Azshara plays through the machine")
local A = player.ns.AzsharaEngine
UIp:SetGame("azshara")
check(UIp.game == "azshara" and UIp.azshara.stage:IsShown() and not UIp.window:IsShown() and not UIp.kodo.stage:IsShown(), "cabinet switched to Queen Azshara")
local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
do
  local a1, a2 = A.Spin(stream(55)), A.Spin(stream(55))
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps, "Queen Azshara is deterministic")
  check(#A.LINES == 20, "20 lines")
  local unit = A.Tune.payScale / A.LINE_COINS
  local function grid(top)
    local g = {}
    for r = 1, 5 do g[r] = { 9 + (r % 2), top[r], 11 + (r % 2) } end
    return g
  end
  -- line 1 is the middle row
  local mid
  for li, l in ipairs(A.LINES) do if l[1] == 2 and l[2] == 2 and l[3] == 2 and l[4] == 2 and l[5] == 2 then mid = li end end
  local function lineWin(g) for _, w in ipairs((A.EvalLines(g))) do if w.line == mid then return w end end end
  local w = lineWin(grid({ 3, 3, 3, 7, 8 }))
  check(w and w.n == 3 and math.abs(w.x - A.Pays[3][3] * unit) < 1e-9 and not w.doubled, "3 crowns pay")
  w = lineWin(grid({ 3, A.WILD, 3, 7, 8 }))
  check(w and w.n == 3 and math.abs(w.x - 2 * A.Pays[3][3] * unit) < 1e-9 and w.doubled, "Azshara in a win doubles it")
  w = lineWin(grid({ A.WILD, A.WILD, A.WILD, A.WILD, 8 }))
  check(w and w.sym == A.WILD and w.n == 4 and math.abs(w.x - A.Pays[A.WILD][4] * unit) < 1e-9, "4 Azsharas pay her own pay when it's bigger")
  local _, x3 = A.EvalLines(grid({ 3, 3, 3, 7, 8 }), 3)
  local _, x1 = A.EvalLines(grid({ 3, 3, 3, 7, 8 }))
  check(math.abs(x3 - 3 * x1) < 1e-9, "Eternal Night triples every win")
  local fsStrips = 0
  for r = 1, 5 do for _, s in ipairs(A.Strips.base[r]) do if s == A.SCAT then fsStrips = fsStrips + 1 end end end
  check(fsStrips == 5 * A.Tune.wells, "every reel carries Wells")
end
local want = {
  { name = "line win", test = function(st) return st.type == "spin" and st.win > 0 end },
  { name = "a doubled win", test = function(st) if st.type ~= "spin" then return false end for _, w in ipairs(st.wins) do if w.doubled then return true end end return false end },
  { name = "Eternal Night", test = function(st) return st.type == "fs_start" end },
  { name = "a retrigger", test = function(st) return st.type == "fs_spin" and st.retrigger > 0 end },
}
local found = {}
for k = 1, 60000 do
  local res = A.Spin(lcg)
  for w = 1, #want do
    if not found[w] then
      for j = 1, #res.steps do
        if want[w].test(res.steps[j], res) then found[w] = res break end
      end
    end
  end
  local all = true
  for w = 1, #want do if not found[w] then all = false end end
  if all then break end
end
for w = 1, #want do
  local res = found[w]
  if res then
    res.game = "azshara"
    UIp:Play(res, 100, A.Payout(res.totalX, 100), 0)
    for _ = 1, 4000 do if not UIp.playing then break end run(20) end
    check(not UIp.playing, want[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ")")
    check(UIp.azshara.fs == nil, "  the bonus cleaned up")
  else
    print("  --  no spin found for " .. want[w].name)
  end
end
UIp:ToggleAzsharaPaytable()
check(UIp.azshara.paytable:IsShown(), "paytable opens")
UIp:ToggleAzsharaPaytable()
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.azshara.stage:IsShown(), "switched back to the kettles")

print("QUICK AZSHARA TESTS PASSED")
