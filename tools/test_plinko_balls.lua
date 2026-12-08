-- Multi-ball Darkmoon Drop: up to 100 balls in one committed spin, cost = bet x balls,
-- pay = every ball added up, checked like any spin.  node run.js test_plinko_balls.lua
local T = dofile("harness.lua")
local check, run = T.check, T.run
local GOLD = 10000

local p = T.newClient("Nib", 1000 * GOLD)
p.fire("PLAYER_LOGIN")
local ns, UI = p.ns, p.ns.UI
local P = ns.PlinkoEngine
local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end

print("1. the engine")
check(P.CleanMode("12M") == "12M" and P.CleanMode("12Mx1") == "12M", "one ball reads as before")
check(P.CleanMode("16Hx25") == "16Hx25" and P.CleanMode("16Hx500") == "16Hx100" and P.CleanMode("16Hx0") == "16H", "balls kept between 1 and 100")
check(P.BuyCost("16Hx25") == 25 and P.BuyCost("16H") == 1, "each ball costs the bet")
check(P.MaxWinX("16H") == 1000 and P.MaxWinX("8Lx10") == 56 and P.MaxWinX("16Hx2") == 2000, "top win: every ball on an edge")
do
  local one = P.Spin(stream(77), nil, nil, "12M")
  local again = P.Spin(stream(77), nil, nil, "12M")
  check(one.steps[1].type == "drop" and one.totalX == again.totalX, "a single ball plays exactly as before")
  local m = P.Spin(stream(77), nil, nil, "12Mx25")
  check(m.steps[1].type == "drops" and #m.steps[1].drops == 25, "25 balls drop")
  check(m.steps[1].drops[1].pocket == one.steps[1].pocket, "the first ball is the single ball's drop (same stream)")
  local sum, n = 0, 0
  for _, d in ipairs(m.steps[1].drops) do sum = sum + d.win end
  for _, c in pairs(m.steps[1].counts) do n = n + c end
  check(math.abs(sum - m.totalX) < 0.006 and n == 25, ("pay is every ball added up (%.2f)"):format(m.totalX))
  -- the return per ball is the table's, over many drops
  local tot, balls = 0, 0
  local rs = stream(4242)
  for _ = 1, 400 do local r = P.Spin(rs, nil, nil, "12Mx100") tot = tot + r.totalX balls = balls + 100 end
  check(math.abs(tot / balls - P.RETURN[12].M) < 0.03, ("40,000 balls return %.3f (table %.3f)"):format(tot / balls, P.RETURN[12].M))
end

print("2. through the machine at the practice table")
p.env.SlashCmdList.BILGEWATERCASINO("practice")
run(1)
ns.RequestDeposit(500 * GOLD)
run(6, true)
UI:SetGame("plinko")
UI:PlinkoPick({ rows = 12, risk = "M", balls = 1 })
for _ = 1, 3 do UI.plinko.header.balls.scripts.OnClick(UI.plinko.header.balls, "LeftButton") end
check(UI.plinko.balls == 25 and UI:PlinkoMode() == "12Mx25", "BALLS steps 1 > 5 > 10 > 25")
UI.plinko.header.balls.scripts.OnClick(UI.plinko.header.balls, "RightButton")
UI.plinko.header.balls.scripts.OnClick(UI.plinko.header.balls, "LeftButton")
check(UI.plinko.balls == 25 and ns.db.plinkoMode == "12Mx25", "right-click steps back; the pick is saved")
check(UI.plinko.info:GetText():find("only the first 10 are drawn", 1, true), "above 10 balls the board says only 10 are drawn")
local s = p.session()
local before = s.balance
local bet = UI:CurrentBet()
UI.awaiting, UI.playing = false, false
UI:OnSpinClicked()
for _ = 1, 400 do if not UI.playing and not UI.awaiting and not s.pending then break end run(0.5) end
run(5)
local rec = ns.db.spins[#ns.db.spins]
check(rec and rec.game == "plinko" and rec.opt == "12Mx25", "the spin was recorded with its 25 balls")
check(rec.cost == 25 * rec.bet, ("it cost 25 bets (%d)"):format(rec.cost or -1))
check(s.balance == before - rec.cost + rec.win, "balance moved by exactly cost and pay")
local checks = ns.VerifySpin(rec)
local all = true
for _, c in ipairs(checks) do if c.ok ~= true then all = false print("   " .. c.label) end end
check(all, "the spin checker proves all 25 balls")
local said = ns.DescribeSpin(rec, select(2, ns.VerifySpin(rec)))
check(said[1]:find("25 balls", 1, true), "described: " .. said[1])
local tallied = 0
for _, pk in ipairs(UI.plinko.pockets) do
  local n = tonumber((pk.count:GetText() or ""):match("x(%d+)"))
  if n and pk:IsShown() then tallied = tallied + n end
end
check(tallied == 25, "the pockets tally every ball (" .. tallied .. ")")
check(UI.plinko.histLines[1]:GetText():find("25 balls", 1, true), "the last drops list shows the 25-ball drop")
local drawn = 0
for _, b in ipairs(UI.plinko.extraBalls) do drawn = drawn + 1 end
check(drawn == 10, "10 balls drawn (" .. drawn .. ")")

print("3. a tampered multi-ball record fails")
rec.win = rec.win + 1
rec.to = rec.to + 1
local bad = false
for _, c in ipairs((ns.VerifySpin(rec))) do if c.ok == false then bad = true end end
check(bad, "changing the pay is caught")
rec.win, rec.to = rec.win - 1, rec.to - 1

print("4. the house sizes the bet for many balls on the edges")
local gm = ns.GameMaxBet("plinko", 1000, nil)
check(ns.MaxBetFor("plinko", "16Hx10", gm) == math.floor(gm / 10), "10 balls at 16 rows High: a tenth of the max bet per ball")
check(ns.MaxBetFor("plinko", "8Lx100", gm) == gm, "100 balls at 8 rows Low (560x top) keep the full max bet")
UI:PlinkoPick({ balls = 1 })
print("PLINKO MULTI-BALL TESTS PASSED")
