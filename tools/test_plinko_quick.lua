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
print("16. Darkmoon Drop plays through the machine")
local P = player.ns.PlinkoEngine
UIp:SetGame("plinko")
check(UIp.game == "plinko" and UIp.plinko.stage:IsShown() and not UIp.window:IsShown() and not UIp.dice.stage:IsShown(), "cabinet switched to Darkmoon Drop")
local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
do
  local a1, a2 = P.Spin(stream(55), nil, nil, "16H"), P.Spin(stream(55), nil, nil, "16H")
  check(a1.totalX == a2.totalX and a1.steps[1].pocket == a2.steps[1].pocket, "a drop is deterministic")
  -- the pocket is the number of rights, and pays the table's multiplier
  local ok = true
  local rs = stream(9090)
  for _ = 1, 500 do
    local res = P.Spin(rs, nil, nil, "13M")
    local st = res.steps[1]
    local rights = 0
    for _, b in ipairs(st.path) do rights = rights + b end
    if #st.path ~= 13 or rights ~= st.pocket or res.totalX ~= P.TABLE[13].M[st.pocket + 1] then ok = false end
  end
  check(ok, "the ball's path picks the pocket, and the pocket pays its multiplier")
  -- every table: rows + 1 pockets, mirrored, returns about 99%, edges highest
  local tablesOk = true
  for rows = P.ROWS_MIN, P.ROWS_MAX do
    for _, risk in ipairs(P.RISKS) do
      local t = P.TABLE[rows][risk]
      if #t ~= rows + 1 then tablesOk = false end
      for k = 1, #t do
        if t[k] ~= t[#t + 1 - k] or t[k] > t[1] then tablesOk = false end
      end
      if P.RETURN[rows][risk] < 0.985 or P.RETURN[rows][risk] > 0.993 then tablesOk = false end
    end
  end
  check(tablesOk, "all 27 tables are mirrored, edge-topped and return 98.5-99.3%")
  check(P.TABLE[16].H[1] == 1000 and P.TABLE[8].L[5] == 0.5 and P.TABLE[16].M[1] == 110, "Stake's printed values (16 High edge 1000x, 8 Low middle 0.5x, 16 Medium edge 110x)")
  check(P.CleanMode("16H") == "16H" and P.CleanMode("17H") == P.DEFAULT and P.CleanMode("7L") == P.DEFAULT and P.CleanMode("12X") == P.DEFAULT, "only 8-16 rows and L/M/H are accepted")
end
-- the picks
UIp:PlinkoPick({ rows = 16, risk = "H" })
check(UIp:SpinOpt() == "16H" and player.ns.db.plinkoMode == "16H", "rows and risk are picked and remembered")
UIp:PlinkoPick({ rows = 40 })
check(UIp.plinko.rows == 16, "rows stop at 16")
local shown = 0
for _, pk in ipairs(UIp.plinko.pockets) do if pk:IsShown() then shown = shown + 1 end end
check(shown == 17, "16 rows show 17 pockets")
UIp:PlinkoPick({ rows = 8, risk = "L" })
shown = 0
for _, pk in ipairs(UIp.plinko.pockets) do if pk:IsShown() then shown = shown + 1 end end
check(shown == 9 and UIp:SpinOpt() == "8L", "8 rows show 9 pockets")
-- playback: a middle pocket, a big edge on 16 High, a loss
local want = {
  { name = "a middle pocket (8 Low)", opt = "8L", test = function(st) return st.pocket == 4 end },
  { name = "a 10x+ drop (12 High)", opt = "12H", test = function(st) return st.win >= 10 end },
  { name = "a loss (16 High)", opt = "16H", test = function(st) return st.win < 1 end },
  { name = "a 100x+ edge pocket (16 High)", opt = "16H", test = function(st) return st.win >= 100 end },
}
local rs = stream(31337)
for _, w in ipairs(want) do
  local res
  for _ = 1, 400000 do
    local r = P.Spin(rs, nil, nil, w.opt)
    if w.test(r.steps[1]) then res = r break end
  end
  if res then
    res.game = "plinko"
    local before = UIp.plinko.history and #UIp.plinko.history or 0
    UIp:Play(res, 100, P.Payout(res.totalX, 100), 0)
    for _ = 1, 3000 do if not UIp.playing then break end run(20) end
    check(not UIp.playing, w.name .. " played to the end (" .. ("%sx"):format(res.totalX) .. ")")
    check(UIp.plinko.rows .. UIp.plinko.risk == res.steps[1].setting and not UIp.plinko.ball:IsShown(), "  the board showed the setting played, the ball is in its pocket")
  else
    print("  --  no drop found for " .. w.name)
  end
end
check(#UIp.plinko.history >= 3, "the last drops are listed")
do
  local o = UIp.plinko
  local last = o.history[#o.history]
  local top = o.histLines[1]:GetText()
  check(top:find(("%02x%02x%02x"):format(math.floor(last.color[1] * 255), math.floor(last.color[2] * 255), math.floor(last.color[3] * 255)), 1, true) ~= nil,
    "the newest drop sits on top, in its pocket's colour: " .. top)
  check(o.histLabel:IsShown() and o.histLines[#o.history + 1] and o.histLines[#o.history + 1]:GetText() == "" or #o.history >= #o.histLines,
    "LAST DROPS label shown, unused lines empty")
end
check((T.sounds.peg or 0) >= 16 and (T.sounds.pocket or 0) >= 3, "pegs and pockets sounded")
UIp:TogglePlinkoPaytable()
check(UIp.plinko.paytable:IsShown(), "paytable opens")
UIp:TogglePlinkoPaytable()
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.plinko.stage:IsShown(), "switched back to the kettles")

print("QUICK PLINKO TESTS PASSED")
