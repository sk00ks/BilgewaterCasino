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
local G = player.ns.WorgenEngine
for i = 1, 16 do
  local list = player.ns.AllowedBets(ps, "worgen")
  local bet = list[(i % math.min(3, #list)) + 1]
  local buy = i == 5 and ps.balance >= bet * G.BUY_COST
  assert(player.ns.Spin(bet, "worgen", buy), "spin " .. i .. " refused")
  pump()
  assert(ps.balance == hs.balance and ps.nonce == hs.nonce, "ledger mismatch at " .. i)
  run(60)
end
check(ps.balance == hs.balance, "16 real Gilneas Moonrage spins kept both ledgers equal")

print("11. Gilneas Moonrage plays through the machine")
UIp:SetGame("worgen")
check(UIp.game == "worgen" and UIp.worgen.stage:IsShown() and not UIp.window:IsShown() and not UIp.wolf.stage:IsShown(), "cabinet switched to Gilneas Moonrage")
do
  local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
  local a1, a2 = G.Spin(stream(77)), G.Spin(stream(77))
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps, "Gilneas Moonrage is deterministic")
  check(#G.LINES == 50, "50 lines")
end
UIp:TogglePaytable()
check(UIp.worgen.paytable:IsShown(), "paytable opens")
UIp:TogglePaytable()
check(not UIp.worgen.paytable:IsShown(), "paytable closes")
local function fullWild(st)
  if st.type ~= "spin" and st.type ~= "fs_spin" then return end
  for r = 2, 5 do
    local all = true
    for row = 1, 4 do if st.grid[r][row] ~= G.WILD then all = false end end
    if all then return true end
  end
end
local function hasElem(e)
  return function(st) return st.type == "fs_start" and (function() for _, x in ipairs(st.elems) do if x == e then return true end end end)() end
end
local wwant = {
  { name = "line win", test = function(st) return st.type == "spin" and st.win > 0 end },
  { name = "a Moonrage Howl", test = function(st) return st.type == "spin" and st.howl end },
  { name = "a full wild reel", test = fullWild },
  { name = "big line win", test = function(st) return st.type == "spin" and st.win >= 10 end },
  { name = "free spins with Bloodfang", test = hasElem(1) },
  { name = "free spins with Greymane", test = hasElem(2) },
  { name = "a Greymane sticky reel", test = function(st) return st.type == "fs_spin" and #st.held > 0 end },
  { name = "free spins with Elune", test = hasElem(3) },
  { name = "free spins with Goldrinn", test = hasElem(4) },
  { name = "a retrigger", test = function(st) return st.type == "fs_spin" and st.retrigger > 0 end },
  { name = "a new blessing mid-round", test = function(st) return st.type == "fs_spin" and #st.newElems > 0 and st.retrigger == 0 end },
}
local wfound = {}
for _ = 1, 400000 do
  local res = G.Spin(lcg)
  for w = 1, #wwant do
    if not wfound[w] then
      for k = 1, #res.steps do
        if wwant[w].test(res.steps[k]) then wfound[w] = res break end
      end
    end
  end
  local all = true
  for w = 1, #wwant do if not wfound[w] then all = false end end
  if all then break end
end
wwant[#wwant + 1] = { name = "bought Moonrage" }
wfound[#wwant] = G.Spin(lcg, nil, true)
for w = 1, #wwant do
  local res = wfound[w]
  if res then
    res.game = "worgen"
    local loops = T.sounds.reel_loop or 0
    UIp:Play(res, 100, G.Payout(res.totalX, 100), 0)
    run(900)
    check(not UIp.playing, wwant[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ")")
    local fsSpins = 0
    for k = 1, #res.steps do if res.steps[k].type == "fs_spin" then fsSpins = fsSpins + 1 end end
    if fsSpins > 0 then
      check((T.sounds.reel_loop or 0) - loops >= fsSpins - 1, "  the free spins rolled the reels (" .. fsSpins .. ")")
      check(UIp.worgen.fs == nil, "  free spins cleaned up")
    end
  else
    check(false, "no spin found for " .. wwant[w].name)
  end
end
check(((T.sounds.howl or 0) + (T.sounds.fileid or 0)) > 0, "howl / worgen voice sounds played")
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.worgen.stage:IsShown(), "switched back to the kettles")

print("QUICK WORGEN TESTS PASSED")
