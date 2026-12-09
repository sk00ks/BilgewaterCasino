-- The Stats page: running totals per game, real gold and practice apart, started from
-- the spins already kept.  node run.js test_stats.lua
local T = dofile("harness.lua")
local check = T.check
local GOLD = 10000

local p = T.newClient("Nib", 1000 * GOLD)
p.fire("PLAYER_LOGIN")
local ns, UI = p.ns, p.ns.UI

-- an older save: spins kept, no stats yet
ns.db.spins = {
  { practice = true, game = "heist", cost = 100, win = 0, t = 1000 },
  { practice = true, game = "heist", cost = 100, win = 250, t = 1001 },
  { practice = true, game = "roulette", cost = 300, win = 100, t = 1002 },
  { game = "kettles", host = "Gally", cost = 500, win = 0, t = 1003 },
}
ns.db.stats = nil
local st = ns.Stats()
check(st.practice.heist.n == 2 and st.practice.heist.win == 250 and st.practice.heist.wins == 1, "stats start from the kept spins")
check(st.practice.roulette.hits == 1 and st.real.kettles.n == 1, "a part payback is a hit; real gold kept apart")
check(st.since == 1000, "counting since the oldest kept spin")
local t = ns.StatTotals(st.practice)
check(t.n == 3 and t.cost == 500 and t.win == 350 and t.bestGame == "heist", "practice totals: 3 spins, 500 in, 350 back")

-- new spins are counted as they're recorded, once each
p.env.SlashCmdList.BILGEWATERCASINO("practice")
T.run(1)
ns.RequestDeposit(100 * GOLD)
T.run(6, true)
for i = 1, 3 do
  UI:SetGame(i == 2 and "faire" or "kettles")
  UI.awaiting, UI.playing = false, false
  UI:OnSpinClicked()
  T.run(30)
end
local kept = 0
for _, r in ipairs(ns.db.spins) do if r.practice and (r.game == "kettles" or r.game == "faire") then kept = kept + 1 end end
local counted = (st.practice.kettles and st.practice.kettles.n or 0) + (st.practice.faire and st.practice.faire.n or 0)
check(kept == 3 and counted == 3, "3 new spins counted once each (" .. counted .. ")")
local cost, win = 0, 0
for _, r in ipairs(ns.db.spins) do if r.practice then cost, win = cost + r.cost, win + r.win end end
t = ns.StatTotals(ns.Stats().practice)
check(t.cost == cost and t.win == win, "totals match the records exactly")

-- the page
p.env.SlashCmdList.BILGEWATERCASINO("stats")
local L = ns.Lobby
check(L.current == "stats" and L.pages.stats:IsShown(), "/bilgewater stats opens the Stats page")
check(L.statSide == "practice" or L.statSide == "real", "a side is chosen")
L.statPractice.scripts.OnClick(L.statPractice)
check(L.statTiles[1].value:GetText():find(tostring(t.n), 1, true), "SPINS tile shows " .. t.n .. ": " .. L.statTiles[1].value:GetText())
check(L.statTiles[5].value:GetText():find("%%"), "RETURN tile is a percentage: " .. L.statTiles[5].value:GetText())
check(L.statLine:GetText():find("Won ", 1, true) and L.statLine:GetText():find("Win/loss", 1, true), "the win/loss line: " .. L.statLine:GetText())
local shown = 0
for _, r in ipairs(L.statRows) do if r:IsShown() then shown = shown + 1 end end
check(shown == 4, "one row per game played in practice (" .. shown .. ")")
check(L.statRows[1].cells[1]:GetText():find(ns.GAMES[select(1, (function() local b, bn for g, x in pairs(ns.Stats().practice) do if not bn or x.n > bn then b, bn = g, x.n end end return b end)())].name, 1, true),
  "most played first: " .. L.statRows[1].cells[1]:GetText())
L.statReal.scripts.OnClick(L.statReal)
shown = 0
for _, r in ipairs(L.statRows) do if r:IsShown() then shown = shown + 1 end end
check(shown == 1 and L.statRows[1].cells[1]:GetText():find(ns.GAMES.kettles.name, 1, true), "REAL GOLD shows only real spins")
check(L.statRows[1].cells[5]:GetText():find("-", 1, true), "a losing game shows a minus net")
ns.ResetStats()
L:RefreshStats()
check(not L.statRows[1]:IsShown() and L.statEmpty:IsShown(), "RESET empties the totals")
check(#ns.db.spins > 0, "and keeps the spin records")
local bottom = 14 + 2 * 24 + #L.nav * 28
check(bottom <= 600 - 60 - 10, "all " .. #L.nav .. " menu entries still fit (" .. bottom .. " px)")
-- the equity curve: running net per spin, green above even, red below; replaces the table
do
  local saved = ns.db.spins
  ns.db.spins = {
    { practice = true, cost = 100, win = 0 }, { practice = true, cost = 100, win = 500 },
    { cost = 999, win = 0 }, { practice = true, cost = 100, win = 0 },
  }
  local pts = L.EquityPoints(true)
  check(#pts == 3 and pts[1] == -100 and pts[2] == 300 and pts[3] == 200, "practice curve: -100, +300, +200 (real spins left out)")
  check(#L.EquityPoints(false) == 1 and L.EquityPoints(false)[1] == -999, "the real-gold curve is its own")
  L.statSide = "practice"
  L.statCurve = true
  L:RefreshStats()
  check(L.curve:IsShown() and not L.statRows[1]:IsShown(), "CURVE shows the chart in place of the per-game table")
  local cols, hi, lo = L.DrawCurve(L.curve, pts)
  check(cols == 3 and hi == 300 and lo == -100, "one column per spin, from the worst to the best")
  local col = {}
  for i = 1, 3 do local t = L.curve.cols[i] t.SetVertexColor = function(self, r, g) self.c = { r, g } end end
  L.DrawCurve(L.curve, pts)
  check(L.curve.cols[1].c[1] > L.curve.cols[1].c[2] and L.curve.cols[2].c[2] > L.curve.cols[2].c[1], "below even red, above green")
  local many = {}
  for i = 1, 500 do many[i] = i % 7 - 3 end
  check(L.DrawCurve(L.curve, many) == 120, "500 spins fit in 120 columns")
  check(L.DrawCurve(L.curve, {}) == 0 and L.curve.caption:GetText():find("No spins"), "no spins: says so")
  L.statCurve = false
  L:RefreshStats()
  check(not L.curve:IsShown(), "CURVE again: back to the table")
  ns.db.spins = saved
end
print("STATS TESTS PASSED")
