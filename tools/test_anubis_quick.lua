-- Hand of the Anubisath: real spins through a session, then every feature through the machine.
-- node run.js test_anubis_quick.lua
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run

local host = T.newClient("Gallywix", 1000 * 10000) -- 1000g
local player = T.newClient("Sassy", 300 * 10000)   -- 300g
host.fire("PLAYER_LOGIN") player.fire("PLAYER_LOGIN")
T.trade(player, host)

player.env.SlashCmdList.BILGEWATERCASINO("play Gallywix")
pump()
host.ns.HouseSeat(player.name)
pump()
local ps, hs = player.session(), host.acct(player)
check(ps and ps.seated and hs and hs.seated, "player is seated")
player.ns.RequestDeposit(50 * 10000)
pump() run(0.3, true) -- (the house accepts the offer, then the gold goes in)
T.completeTrade()
check(ps.balance == 500000 and hs.balance == 500000, "both ledgers show 50g")

local seedX = 4242.0
local function lcg() seedX = (seedX * 16807.0) % 2147483647.0 return seedX / 2147483647.0 end
local UIp = player.ns.UI
local G = player.ns.AnubisEngine
for i = 1, 14 do
  local list = player.ns.AllowedBets(ps, "anubis")
  local bet = list[(i % math.min(3, #list)) + 1]
  local mode = (i == 6 and ps.balance >= bet * 129 and "buy") or "base"
  assert(player.ns.Spin(bet, "anubis", mode == "buy", mode), "spin " .. i .. " refused")
  pump()
  assert(ps.balance == hs.balance and ps.nonce == hs.nonce, "ledger mismatch at " .. i)
  run(90)
end
check(ps.balance == hs.balance, "14 real Anubisath spins (with a buy) kept both ledgers equal")
check(player.ns.SpinCost("anubis", 100, true, "buy") == 12900 and player.ns.SpinCost("anubis", 100, true, "buy2") == 20000,
  "underworld buy 129x, judgment buy 200x")

print("Hand of the Anubisath plays through the machine")
UIp:SetGame("anubis")
check(UIp.game == "anubis" and UIp.anubis.stage:IsShown() and not UIp.window:IsShown(), "cabinet switched to the Anubisath")
do
  local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
  local a1, a2 = G.Spin(stream(77), nil, nil, "buy2"), G.Spin(stream(77), nil, nil, "buy2")
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps, "the Anubisath is deterministic")
  -- an orb joins a cluster and its multiplier applies; two orbs add
  local g, om = {}, {}
  for c = 1, G.COLS do g[c], om[c] = {}, {} for r = 1, G.ROWS do g[c][r] = ((c * 3 + r) % 4) + 1 end end
  g[1][1], g[1][2], g[1][3], g[2][3], g[3][3] = 6, 6, G.RED, 6, G.BLUE
  om[1][3], om[3][3] = 3, 4
  local found
  for _, w in ipairs(G.Clusters(g, om)) do if w.sym == 6 and w.n == 5 then found = w end end
  check(found and found.mult == 12, "two orbs in one cluster multiply (x3 * x4 = x12)")
end
UIp:TogglePaytable()
check(UIp.anubis.paytable:IsShown(), "paytable opens")
UIp:TogglePaytable()
local function has(t) return function(res) for _, st in ipairs(res.steps) do if t(st) then return true end end end end
local wwant = {
  { name = "a cascade chain", test = function(res) local n = 0 for _, st in ipairs(res.steps) do if st.type == "cascade" then n = n + 1 end end return n >= 2 end },
  { name = "a soul orb grows", test = has(function(st) return st.type == "cascade" and #st.orbs > 0 end) },
  { name = "idols open the Underworld", test = has(function(st) return st.type == "fs_start" end) },
  { name = "a fourth idol brings Judgment", test = has(function(st) return st.type == "judgment" end) },
}
local wfound = {}
for _ = 1, 200000 do
  local res = G.Spin(lcg, nil, nil, "base")
  for w = 1, #wwant do if not wfound[w] and wwant[w].test(res) then wfound[w] = res end end
  local all = true
  for w = 1, #wwant do if not wfound[w] then all = false end end
  if all then break end
end
-- the buys, and the rarer feature moments from them
local extra = {
  { name = "green orbs wake a column", mode = "buy", test = has(function(st) return st.type == "under" and #st.greens > 0 end) },
  { name = "anubisath skulls multiply a column", mode = "buy", test = has(function(st) return st.type == "under" and #st.skulls > 0 end) },
  { name = "an ice block and a crusher", mode = "buy2", test = has(function(st)
    if st.type ~= "judgment" then return end
    local ice, cr = false, false
    for _, sp in ipairs(st.spins) do for _, e in ipairs(sp.cells) do if e[3] == "ice" then ice = true end if e[3] == "crusher" then cr = true end end end
    return ice and cr end) },
}
for _, e in ipairs(extra) do
  wwant[#wwant + 1] = { name = e.name }
  for _ = 1, 3000 do
    local res = G.Spin(lcg, nil, nil, e.mode)
    if e.test(res) then wfound[#wwant] = res break end
  end
end
for _, m in ipairs({ "buy", "buy2" }) do
  wwant[#wwant + 1] = { name = G.MODES[m].name }
  wfound[#wwant] = G.Spin(lcg, nil, nil, m)
end
for w = 1, #wwant do
  local res = wfound[w]
  if res then
    res.game = "anubis"
    UIp:Play(res, 100, G.Payout(res.totalX, 100), 0)
    run(4000)
    check(not UIp.playing, wwant[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ")")
    check(UIp.anubis.fs == nil, "  feature cleaned up")
  else
    check(false, "no spin found for " .. wwant[w].name)
  end
end
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.anubis.stage:IsShown(), "switched back to the kettles")
print("QUICK ANUBIS TESTS PASSED")
