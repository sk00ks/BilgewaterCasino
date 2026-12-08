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
print("15. Onyxia's Hoard plays through the machine")
local On = player.ns.OnyxiaEngine
UIp:SetGame("onyxia")
check(UIp.game == "onyxia" and UIp.onyxia.stage:IsShown() and not UIp.window:IsShown() and not UIp.booty.stage:IsShown(), "cabinet switched to Onyxia's Hoard")
local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
do
  local a1, a2 = On.Spin(stream(55)), On.Spin(stream(55))
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps, "Onyxia's Hoard is deterministic")
  check(#On.LINES == 25, "25 lines")
  -- a line pays from the left; Onyxia stands in
  local g = { {}, {}, {}, {}, {} }
  for c = 1, 5 do for r = 1, 3 do g[c][r] = 8 + ((c + r) % 5) end end
  g[1][2], g[2][2], g[3][2], g[4][2], g[5][2] = 4, On.WILD, 4, 9, 10
  local wins = On.EvalLines(g)
  local three = false
  for _, w in ipairs(wins) do if On.LINES[w.line][1] == 2 and w.sym == 4 and w.n == 3 then three = true end end
  check(three, "3 Quel'Serrars (one of them Onyxia) pay")
  -- the free-game reels have no low symbols
  local lows = 0
  for r = 1, 5 do for _, sy in ipairs(On.Strips.fs[r]) do if sy >= 8 then lows = lows + 1 end end end
  check(lows == 0, "More Whelps! reels have the low symbols taken off")
end
-- Deep Breath: respins reset on every new fireball and run out after 3 blank ones
do
  local found
  for k = 1, 4000 do
    local res = On.Spin(stream(1000 + k))
    for _, st in ipairs(res.steps) do if st.type == "lock_start" then found = res break end end
    if found then break end
  end
  check(found ~= nil, "found a Deep Breath")
  local left, ok, blanks, lastEnd = 3, true, 0, nil
  for _, st in ipairs(found.steps) do
    if st.type == "lock_spin" then
      if #st.new > 0 then ok = ok and (st.left == 3 or st.full) blanks = 0 else blanks = blanks + 1 ok = ok and st.left == 3 - blanks end
    elseif st.type == "lock_end" then lastEnd = st end
  end
  check(ok and lastEnd and (lastEnd.full or blanks == 3), "respins reset on a new fireball and end after 3 blank ones")
  local sum = 0
  for _, e in ipairs(lastEnd.list) do sum = sum + e.x end
  check(math.abs(sum + lastEnd.grand - lastEnd.total) < 1e-9 and #lastEnd.list == lastEnd.count, "every locked fireball pays its prize")
end
local want = {
  { name = "line win", test = function(st) return st.type == "spin" and st.win > 0 end },
  { name = "Deep Breath", test = function(st) return st.type == "lock_start" and st.reason == "fires" end },
  { name = "a jackpot fireball", test = function(st) if st.type ~= "lock_end" then return false end for _, e in ipairs(st.list) do if e.jp then return true end end return false end },
  { name = "More Whelps!", test = function(st) return st.type == "fs_start" end },
}
local found = {}
for k = 1, 60000 do
  local res = On.Spin(lcg)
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
    res.game = "onyxia"
    local jp = T.sounds.jackpot or 0
    UIp:Play(res, 100, On.Payout(res.totalX, 100), 0)
    for _ = 1, 1500 do if not UIp.playing then break end run(20) end
    check(not UIp.playing, want[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ")")
    if want[w].name == "a jackpot fireball" then check((T.sounds.jackpot or 0) > jp, "  the jackpot rang") end
    check(UIp.onyxia.fs == nil and UIp.onyxia.lock == nil and not UIp.onyxia.board:IsShown(), "  the bonus cleaned up")
  else
    print("  --  no spin found for " .. want[w].name)
  end
end
UIp:ToggleOnyxiaPaytable()
check(UIp.onyxia.paytable:IsShown(), "paytable opens")
UIp:ToggleOnyxiaPaytable()
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.onyxia.stage:IsShown(), "switched back to the kettles")

print("QUICK ONYXIA TESTS PASSED")
