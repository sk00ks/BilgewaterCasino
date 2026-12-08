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

-- a few real spins through both ledgers, so the meters are stored
for i = 1, 24 do
  local list = player.ns.AllowedBets(ps, "wolves")
  local bet = list[(i % math.min(3, #list)) + 1]
  local buy = i == 7 and ps.balance >= bet * player.ns.WolfEngine.BUY_COST
  assert(player.ns.Spin(bet, "wolves", buy), "spin " .. i .. " refused")
  pump()
  assert(ps.balance == hs.balance and ps.nonce == hs.nonce, "ledger mismatch at " .. i)
  run(30)
end
do
  local n, same = 0, true
  for k, v in pairs(ps.levels) do
    if k:match("^wolves:") then
      n = n + 1
      local h = hs.levels[k]
      for _, m in ipairs(player.ns.WolfEngine.METERS) do if not h or h[m.key] ~= v[m.key] then same = false end end
    end
  end
  check(n > 0 and same, "Spirit Wolves meters are kept per bet, the same on both sides (" .. n .. " bets)")
end
print("10. Spirit Wolves plays through the machine")
local G = player.ns.WolfEngine
UIp:SetGame("wolves")
check(UIp.game == "wolves" and UIp.wolf.stage:IsShown() and not UIp.window:IsShown(), "cabinet switched to Spirit Wolves")
do
  local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
  local lv = G.NewLevels()
  check(lv.mini == 5 and lv.minor == 6 and lv.major == 7 and lv.mega == 100, "meters start at Mini 5 / Minor 6 / Major 7 / Mega 100")
  local a1, a2 = G.Spin(stream(77), lv), G.Spin(stream(77), lv)
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps and a1.levels.mini == a2.levels.mini, "Spirit Wolves is deterministic")
  check(lv.mini == 5, "a spin doesn't change the meters it was given")
  local hi = { mini = 999, minor = 3, major = "x", mega = 120 }
  local c = G.Spin(stream(5), hi).levels
  check(c.mini <= G.METER_MAX and c.minor >= 6 and c.major >= 7 and c.mega >= 120, "bad meter values are clamped")
end
local function fullWild(st)
  if st.type ~= "spin" and st.type ~= "fs_spin" then return end
  for r = 1, 5 do
    local all = true
    for row = 1, 4 do if st.grid[r][row] ~= G.WILD then all = false end end
    if all then return true end
  end
end
local wwant = {
  { name = "line win", test = function(st) return st.type == "spin" and st.win > 0 end },
  { name = "a moon fills its meter", test = function(st) return st.type == "spin" and st.moon and G.METER_OF[st.moon.sym] and not st.trigger end },
  { name = "a meter plays its free spins", test = function(st) return st.type == "fs_start" and st.meter ~= nil end },
  { name = "the Spirit Wheel", test = function(st) return st.type == "wheel" end },
  { name = "guaranteed wild stacks", test = function(st) return st.type == "fs_spin" and #st.stacks >= 2 end },
  { name = "10-spin retrigger", test = function(st) return st.type == "fs_spin" and st.retrigger == G.RETRIGGER end },
  { name = "a full reel of Howling Wolves", test = fullWild },
  { name = "big line win", test = function(st) return st.type == "spin" and st.win >= 10 end },
}
local wfound = {}
local lvls = G.NewLevels()
for _ = 1, 300000 do
  local res = G.Spin(lcg, lvls)
  lvls = res.levels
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
wwant[#wwant + 1] = { name = "bought wheel" }
wfound[#wwant] = G.Spin(lcg, nil, true)
for w = 1, #wwant do
  local res = wfound[w]
  if res then
    res.game = "wolves"
    local loops = T.sounds.reel_loop or 0
    UIp:Play(res, 100, G.Payout(res.totalX, 100), 0)
    run(900)
    check(not UIp.playing, wwant[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ")")
    local fsSpins = 0
    for k = 1, #res.steps do if res.steps[k].type == "fs_spin" then fsSpins = fsSpins + 1 end end
    if fsSpins > 0 then
      check((T.sounds.reel_loop or 0) - loops >= fsSpins, "  every free spin rolled the reels (" .. fsSpins .. ")")
      check(UIp.wolf.fs == nil and not UIp.wolf.wheel:IsShown(), "  hunt cleaned up")
    end
    local fin = res.levels
    local ok = true
    for _, m in ipairs(G.METERS) do if UIp.wolf.shown[m.key] ~= fin[m.key] then ok = false end end
    check(ok, "  the meters show the result's levels")
  else
    print("  --  no spin found for " .. wwant[w].name)
  end
end
check(((T.sounds.howl or 0) + (T.sounds.fileid or 0)) > 0 and (T.sounds.drum or 0) > 0, "howl (game file) and drum sounds played")
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.wolf.stage:IsShown(), "switched back to the kettles")

print("QUICK WOLVES TESTS PASSED")
