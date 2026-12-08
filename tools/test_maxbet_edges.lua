-- A small house never takes on more than it holds: blackjack doubles and splits after
-- the table filled up, roulette chip spreads, multi-ball Plinko, bonus buys at tiny
-- limits, seats sitting down mid-spin, and a reveal held back to sit on a win.
-- Invariant checked after every message: the house's gold covers what it owes plus
-- the top win of every spin it could still have to pay.
-- node run.js test_maxbet_edges.lua [rounds] [seed]
local T = dofile("harness.lua")
local check, pump = T.check, T.pump
local GOLD = 10000
local ROUNDS = tonumber(ARGS[1]) or 400
math.randomseed(tonumber(ARGS[2]) or 7)

local host = T.newClient("Jessie", 40 * GOLD)
host.fire("PLAYER_LOGIN")
local H, HN = host.house(), host.ns
H.autoSeat, H.seats, H.bankroll = true, 3, 5 * GOLD -- 5g at risk over three seats
-- this test sends many refused bets with the clock stopped; answer every one (the flood
-- limit leaves an unanswered spin pending, which the UI's own timeout clears in game)
HN.REJ_MAX = 10 ^ 6

-- what the house could have to pay right now, worst case
local function exposure()
  local t = HN.HouseOwed(H)
  for _, a in pairs(H.accounts) do
    local p = a.pending
    if p then t = t + HN.SpinTopX(p.game, p.opt) * p.bet end
    if a.seated and a.unrevealed then
      for _, u in pairs(a.unrevealed) do t = t + HN.SpinTopX(u.game, u.opt) * u.bet end
    end
  end
  return t
end
-- the house's gold: owed + bankroll is all it ever put on the table
local function covered() return math.min(host.money, HN.HouseOwed(H) + H.bankroll) end
local worst = 0
local function invariant(where)
  local over = exposure() - covered()
  if over > worst then worst = over end
  assert(over <= 0, ("%s: the house could owe %s more than it holds"):format(where, HN.Money(over, true)))
end
-- deliver one message at a time in a random order, checking after each
local function stir()
  while true do
    local ready = {}
    for _, c in ipairs(T.list) do if c.queue and c.queue[1] then ready[#ready + 1] = c end end
    if #ready == 0 then return end
    T.deliverOne(ready[math.random(#ready)])
    invariant("mid-delivery")
  end
end

local players = {}
local function sit(name, gold)
  local c = T.newClient(name, 200 * GOLD)
  c.fire("PLAYER_LOGIN")
  c.env.SlashCmdList.BILGEWATERCASINO("play Jessie")
  pump()
  T.trade(c, host)
  c.ns.RequestDeposit(gold * GOLD)
  pump()
  T.completeTrade()
  players[#players + 1] = c
  return c
end

print("1. a reveal held back after a win: its top win stays held while the player sits")
local stan = sit("Stan", 20)
local ps, ha = stan.session(), host.acct(stan)
check(ps.seated and ps.balance == 20 * GOLD, "Stan seated with 20g")
local riskBefore = HN.HouseSeatRisk(H, ha)
local bet = 0
for _, b in ipairs(HN.AllowedBets(ps, "kettles")) do bet = b end
check(bet > 0, "Stan may bet " .. HN.Money(bet, true) .. " on a 5000x slot")
assert(stan.ns.Spin(bet, "kettles"))
-- the SPIN reaches the house, the SEED reaches Stan, Stan's REV is dropped
T.deliverOne(host) T.deliverOne(stan)
host.queue = {}
check(ha.pending and not ha.pending.dealt, "the house holds the spin, waiting on the reveal")
ha.pending.at = T.now - HN.GIVEUP_SECONDS - 1
HN.HousePendingCheck(H)
check(not ha.pending and ha.unrevealed and next(ha.unrevealed), "ten minutes on, the house counted it as lost")
local held = HN.HouseSeatRisk(H, ha)
print(("      seat risk %s before, %s with the unrevealed spin"):format(HN.Money(riskBefore, true), HN.Money(held, true)))
local R = HN.HouseRiskable(H)
check(held < riskBefore and held <= math.max(0, R - 5000 * bet), "its 5000x top win is held back from Stan's seat")
check(HN.HouseSeatRisk(H, { seated = false }) <= math.max(0, R - 5000 * bet), "and from a seat sitting down now")
invariant("withheld reveal")
pump() -- the "lost" SYNC reaches Stan, whose client sends the reveal again
check(not next(ha.unrevealed), "the late reveal settled it")
check(HN.HouseSeatRisk(H, ha) > held, "and the seat's risk came back")
sit("Bob", 5)

print("2. everything at once: " .. ROUNDS .. " random rounds over three seats")
sit("Kim", 10)
local G = function(id) return HN.Game(id) end
local function chips()
  local spots = { "red", "black", "odd", "even", "low", "high", "d1", "d2", "d3", "c1", "c2", "c3" }
  local pick, n = {}, math.random(1, 6)
  for _ = 1, n do pick[#pick + 1] = spots[math.random(#spots)] end
  for _ = 1, math.random(0, 3) do pick[#pick + 1] = "n" .. math.random(0, 36) end
  return table.concat(pick, ",")
end
local function plinko()
  local rows = ({ 8, 12, 16 })[math.random(3)]
  local risk = ({ "L", "M", "H" })[math.random(3)]
  local balls = ({ 1, 2, 10, 25, 100 })[math.random(5)]
  return rows .. risk .. (balls > 1 and ("x" .. balls) or "")
end
local menu = {
  function() return "blackjack", "" end,
  function() return "roulette", chips() end,
  function() return "plinko", plinko() end,
  function() return "dice", ({ "o50", "o97", "u4", "d100", "d10000" })[math.random(5)] end,
  function() return "keno", "1.2.3.4.5.6.7.8.9.10" end,
  function() return "kettles", nil end,
  function() local m = {} for k in pairs(G("treats").MODES) do m[#m + 1] = k end table.sort(m) return "treats", m[math.random(#m)] end,
  function() return "worgen", nil, math.random() < 0.5 end,
}
local spins, refused, spoofed, doubles = 0, 0, 0, 0
for round = 1, ROUNDS do
  local c = players[math.random(#players)]
  local s = c.session()
  if s and s.seated and not s.pending then
    local game, opt, buy = menu[math.random(#menu)]()
    opt = HN.CleanOpt(game, opt)
    local bets, maxBet = c.ns.AllowedBets(s, game, opt)
    local b = bets[#bets]
    if math.random() < 0.15 then
      -- a modified client: bet past the limit it was told (and claim a bigger risk)
      for _, x in ipairs(HN.BET_LADDER) do if x > (maxBet or 0) then b = x break end end
      s.risk = 10 ^ 9
      spoofed = spoofed + 1
    elseif b and math.random() < 0.5 then
      b = bets[math.random(#bets)]
    end
    if b and HN.SpinCost(game, b, buy, opt, c.ns.LevelsFor(s, b, game)) and s.balance >= HN.SpinCost(game, b, buy, opt, c.ns.LevelsFor(s, b, game)) then
      local nonce = host.acct(c).nonce
      if c.ns.Spin(b, game, buy, opt) then
        stir()
        -- play out a blackjack hand: double and split whenever the table offers it
        for _ = 1, 10 do
          local p = s.pending
          if not (p and p.dealt and p.table and p.table.at and not p.acting) then break end
          local legal, act = p.table.legal, "S"
          if legal.P and math.random() < 0.7 then act = "P"
          elseif legal.D and math.random() < 0.7 then act = "D"
          elseif legal.H and math.random() < 0.3 then act = "H" end
          if act == "D" or act == "P" then doubles = doubles + 1 end
          if not c.ns.DealtAct(act) then c.ns.DealtAct("S") end
          stir()
        end
        if host.acct(c).nonce > nonce then spins = spins + 1 else refused = refused + 1 end
      end
      s.risk = nil
      c.ns.SetSeatLimits(s, host.acct(c).toldMax or 0, host.acct(c).toldRisk)
    end
  end
  -- now and then someone stands up, sits back down, or the house's gold moves
  local r = math.random()
  if r < 0.03 then
    local who = players[math.random(#players)]
    if not (who.session() and who.session().pending) then HN.HouseUnseat(who.name, "test", H) pump() end
  elseif r < 0.06 then
    local who = players[math.random(#players)]
    local ws = who.session()
    if ws and not ws.seated then who.env.SlashCmdList.BILGEWATERCASINO("play Jessie") stir() end
  elseif r < 0.08 then
    -- the host moves the bankroll setting (only between spins: lowering it can't
    -- take back a bet already covered, and the invariant measures against it)
    local busy = false
    for _, a in pairs(H.accounts) do if a.pending then busy = true end end
    if not busy then H.bankroll = math.random(1, 8) * GOLD end
    HN.HouseLimitsChanged(H)
    stir()
  end
  invariant("round " .. round)
end
print(("      %d spins settled, %d refused, %d spoofed bets tried, %d doubles/splits"):format(spins, refused, spoofed, doubles))
check(spins > ROUNDS / 6, "most rounds played")
check(worst <= 0, "the house never had more out than it holds")
T.run(120) -- two quiet minutes: resumes and the regular balance check run
for _, c in ipairs(players) do
  local s, a = c.session(), host.acct(c)
  if s and a and not a.pending then
    check(s.balance == a.balance, ("%s's balance agrees: %s"):format(c.short, HN.Money(a.balance, true)))
  end
end
print("PASSED test_maxbet_edges")
