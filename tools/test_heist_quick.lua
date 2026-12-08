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
local G = player.ns.HeistEngine
for i = 1, 14 do
  local list = player.ns.AllowedBets(ps, "heist")
  local bet = list[(i % math.min(3, #list)) + 1]
  local mode = (i == 4 and "hunt") or (i == 6 and ps.balance >= bet * 100 and "buy") or "base"
  assert(player.ns.Spin(bet, "heist", mode == "buy", mode), "spin " .. i .. " refused")
  pump()
  assert(ps.balance == hs.balance and ps.nonce == hs.nonce, "ledger mismatch at " .. i)
  run(90)
end
check(ps.balance == hs.balance, "14 real Golden Heist spins (with bonus hunt and a buy) kept both ledgers equal")
check(player.ns.SpinCost("heist", 100, false, "hunt") == 300 and player.ns.SpinCost("heist", 100, false, "prism") == 5000
  and player.ns.SpinCost("heist", 100, true, "buy2") == 25000, "hunt 3x, prismatic 50x, glitter buy 250x")

print("12. Golden Heist plays through the machine")
UIp:SetGame("heist")
check(UIp.game == "heist" and UIp.heist.stage:IsShown() and not UIp.window:IsShown(), "cabinet switched to Golden Heist")
do
  local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
  local a1, a2 = G.Spin(stream(77), nil, nil, "buy2"), G.Spin(stream(77), nil, nil, "buy2")
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps, "Golden Heist is deterministic")
  -- clusters: an L of five touching lockpicks with a wild pays, a diagonal does not
  local g = {}
  for c = 1, G.COLS do g[c] = {} for r = 1, G.ROWS do g[c][r] = ((c + r) % 4) + 1 end end
  g[1][1], g[1][2], g[1][3], g[2][3], g[3][3] = 6, 6, G.WILD, 6, 6
  local cl = G.Clusters(g)
  local found = false
  for _, w in ipairs(cl) do if w.sym == 6 and w.n == 5 then found = true end end
  check(found, "five touching (with a wild) make a cluster")
  -- prismatic spins always carry a shard
  local all = true
  for k = 1, 20 do
    local r = G.Spin(stream(100 + k), nil, nil, "prism")
    for _, st in ipairs(r.steps) do
      if st.type == "drop" then
        local n = 0
        for c = 1, G.COLS do for rr = 1, G.ROWS do if st.grid[c][rr] == G.RAIN then n = n + 1 end end end
        if n == 0 then all = false end
      end
    end
  end
  check(all, "prismatic spins: a shard on every drop")
  -- the vault reveals no copper
  local copper = false
  for k = 1, 40 do
    local pay, rounds = G.Cash(stream(300 + k), { { 1, 1 }, { 2, 1 }, { 3, 1 }, { 1, 2 }, { 2, 2 } }, true)
    for _, rd in ipairs(rounds) do for _, e in ipairs(rd.cells) do if e[3] == "copper" then copper = true end end end
  end
  check(not copper, "the Prismatic Vault reveals no copper")
end
UIp:TogglePaytable()
check(UIp.heist.paytable:IsShown(), "paytable opens")
UIp:TogglePaytable()
local function has(t) return function(res) for _, st in ipairs(res.steps) do if t(st) then return true end end end end
local wwant = {
  { name = "a super cascade chain", test = function(res) local n = 0 for _, st in ipairs(res.steps) do if st.type == "cascade" then n = n + 1 end end return n >= 2 end },
  { name = "a shard cashes golden squares", test = has(function(st) return st.type == "shard" end) },
  { name = "a strongbox collects", test = has(function(st) if st.type == "shard" then for _, rd in ipairs(st.rounds) do if rd.collect then return true end end end end) },
  { name = "lucky charms multiply", test = has(function(st) if st.type == "shard" then for _, rd in ipairs(st.rounds) do for _, e in ipairs(rd.cells) do if e[3] ~= "charm" and e[5] and e[4] ~= e[5] then return true end end end end end) },
  { name = "maps start a heist", test = has(function(st) return st.type == "spin_end" and st.trigger end) },
  { name = "a heist retrigger", test = has(function(st) return st.type == "spin_end" and (st.add or 0) > 0 end) },
}
local wfound = {}
for _ = 1, 150000 do
  local res = G.Spin(lcg, nil, nil, "hunt")
  for w = 1, #wwant do if not wfound[w] and wwant[w].test(res) then wfound[w] = res end end
  local all = true
  for w = 1, #wwant do if not wfound[w] then all = false end end
  if all then break end
end
for _, m in ipairs({ "prism", "buy", "buy2" }) do
  wwant[#wwant + 1] = { name = G.MODES[m].name }
  wfound[#wwant] = G.Spin(lcg, nil, nil, m)
end
for w = 1, #wwant do
  local res = wfound[w]
  if res then
    res.game = "heist"
    UIp:Play(res, 100, G.Payout(res.totalX, 100), 0)
    run(2500)
    check(not UIp.playing, wwant[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ")")
    check(UIp.heist.fs == nil, "  heist cleaned up")
  else
    check(false, "no spin found for " .. wwant[w].name)
  end
end
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.heist.stage:IsShown(), "switched back to the kettles")
print("QUICK HEIST TESTS PASSED")
