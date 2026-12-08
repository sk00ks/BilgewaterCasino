-- Undermine Blackjack: the engine, real dealt hands through the session (hit, stand,
-- double, split and their extra bets), a stalled hand, a forged deal, and the table UI.
-- node run.js test_blackjack_quick.lua
local T = dofile("harness.lua")
local check, run = T.check, T.run
local function pump() T.pump() T.run(0.5, true) end
local GOLD = 10000

local host = T.newClient("Gallywix", 5000 * GOLD)
local player = T.newClient("Sassy", 600 * GOLD)
host.fire("PLAYER_LOGIN") player.fire("PLAYER_LOGIN")
T.run(6, true) -- let the login rejoin timer pass before any hand is dealt
T.trade(player, host)
player.env.SlashCmdList.BILGEWATERCASINO("play Gallywix")
pump()
host.ns.HouseSeat(player.name)
pump()
local ps, hs = player.session(), host.acct(player)
check(ps and ps.seated and hs and hs.seated, "player seated")
player.ns.RequestDeposit(400 * GOLD)
pump() run(0.3, true) -- (the house accepts the offer, then the gold goes in)
T.completeTrade()
pump()
check(ps.balance == 400 * GOLD and hs.balance == ps.balance, "400g on both ledgers")

print("1. the engine")
local G = player.ns.BlackjackEngine
check(G.Total({ 1, 13 }) == 21 and G.IsBlackjack({ 1, 13 }), "ace + king is blackjack")
local t, soft = G.Total({ 1, 6 })
check(t == 17 and soft, "ace + six is soft 17")
check(G.Total({ 1, 1, 9 }) == 21 and G.Total({ 10, 10, 5 }) == 25, "aces drop to 1, busts add up")
check(G.CleanMode("hsdpx?h") == "HSDPH" and G.BuyCost("HPD") == 3 and G.BuyCost("") == 1, "actions cleaned, extra bets counted")
do
  -- every card of a fresh shoe comes out exactly DECKS times
  local draw, seen = G.Shoe(math.random), {}
  for _ = 1, 52 * G.DECKS do local c = draw() seen[c] = (seen[c] or 0) + 1 end
  local ok = true
  for c = 1, 52 do if seen[c] ~= G.DECKS then ok = false end end
  check(ok, "the shoe holds six full decks")
  local v = G.ParseVisible(G.Visible({ hands = { { cards = { 1, 22 }, bet = 2 }, { cards = { 14 }, bet = 1 } }, dealer = { cards = { 30, 5 } }, at = 2, legal = { H = true, S = true } }))
  check(v and #v.hands == 2 and v.hands[1].bet == 2 and v.hands[2].cards[1] == 14 and v.up == 30 and v.at == 2 and v.legal.H and not v.legal.D, "the table survives the wire")
  check(G.ParseVisible("1.2/99/1/HS") == nil and G.ParseVisible("1.2|3/4/1/HS") == nil, "bad tables are refused")
end
local function lcg(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
do
  -- the hole card never travels until the hand is over
  local leaks = 0
  for sd = 1, 400 do
    local st = G.Play(lcg(sd), "")
    if st.phase == "act" then
      -- the wire carries the player's cards and the up card, nothing else of the dealer's
      local v = G.ParseVisible(G.Visible(st))
      local n = 0
      for _, h in ipairs(v.hands) do n = n + #h.cards end
      local mine = 0
      for _, h in ipairs(st.hands) do mine = mine + #h.cards end
      if v.up ~= st.dealer.cards[1] or n ~= mine then leaks = leaks + 1 end
    end
  end
  check(leaks == 0, "the hole card stays off the wire")
  local a, b = G.Spin(lcg(77), nil, false, "HS"), G.Spin(lcg(77), nil, false, "HS")
  check(a.totalX == b.totalX and G.Visible(a.steps[1].state) == G.Visible(b.steps[1].state), "deterministic")
end

print("2. real hands at the table")
local bets = player.ns.AllowedBets(ps, "blackjack")
local bet = bets[1]
for _, b in ipairs(bets) do if b * 40 <= ps.balance then bet = b end end
check(bet and bet > 0, "a stake: " .. player.ns.Money(bet, true))
local seen = { split = 0, double = 0, hit = 0, blackjack = 0, win = 0, lose = 0, push = 0, bust = 0 }
local hands = 0
local function playHand(policy)
  local before = ps.balance
  local ok, why = player.ns.Spin(bet, "blackjack", false, "")
  assert(ok, "spin refused: " .. tostring(why))
  pump()
  for _ = 1, 30 do
    local p = ps.pending
    if not p or p.seed then break end
    assert(p.table, "no table dealt")
    local v = p.table
    if not v.at then break end
    local a = policy(v)
    assert(player.ns.DealtAct(a), "action " .. a .. " refused")
    pump()
  end
  pump()
  assert(not ps.pending, "hand never finished")
  assert(ps.balance == hs.balance, ("ledgers differ %d vs %d"):format(ps.balance, hs.balance))
  assert(ps.verified ~= false and not ps.mismatch, "player flagged the hand")
  hands = hands + 1
  return ps.balance - before
end
-- split anything, double anything, hit to 15
local function bold(v)
  local h = v.hands[v.at]
  if v.legal.P then seen.split = seen.split + 1 return "P" end
  local tot = G.Total(h.cards)
  if v.legal.D and tot >= 9 and tot <= 11 then seen.double = seen.double + 1 return "D" end
  if tot < 15 then seen.hit = seen.hit + 1 return "H" end
  return "S"
end
local net = 0
for _ = 1, 80 do net = net + playHand(bold) end
check(hands == 80, "80 hands dealt card by card, ledgers agree every time (net " .. player.ns.Money(net, true) .. ")")
check(seen.hit > 0 and seen.double > 0 and seen.split > 0, ("hit %d, doubled %d, split %d times"):format(seen.hit, seen.double, seen.split))
do
  -- a double costs exactly one more bet: play until one shows up and compare
  local found = false
  for _ = 1, 60 do
    local before = ps.balance
    player.ns.Spin(bet, "blackjack", false, "")
    pump()
    local p = ps.pending
    if p and p.table and p.table.at and p.table.legal.D then
      player.ns.DealtAct("D")
      check(ps.pending.cost == 2 * bet, "a double puts down a second bet")
      pump()
      pump()
      local res = player.db().history and player.db().history[1]
      local paid = ps.balance - before + 2 * bet
      check(paid == 0 or paid == 2 * bet or paid == 4 * bet, "a doubled hand pays 0, 1 or 2 times the doubled stake (" .. paid / bet .. "x)")
      found = true
      break
    elseif p then
      while ps.pending and ps.pending.table and ps.pending.table.at and not ps.pending.acting do player.ns.DealtAct("S") pump() end
      pump()
    end
  end
  check(found, "found a hand to double")
end

print("3. the table UI")
local UIp = player.ns.UI
UIp:SetGame("blackjack")
check(UIp.game == "blackjack" and UIp.blackjack.stage:IsShown(), "the blackjack table is up")
check(UIp:SpinOpt() == "", "a spin carries no pick")
UIp.auto = 0
UIp:CycleAuto()
check(UIp.auto == 0, "no autoplay at the blackjack table")
local function find(test, opt)
  for sd = 1, 20000 do
    local res = G.Spin(lcg(sd * 31 + 7), nil, false, opt)
    if test(res.steps[1].state) then return res end
  end
end
local cases = {
  { "a blackjack", find(function(st) return st.playerBJ and not st.dealerBJ end, "") },
  { "the dealer busts", find(function(st) return st.dealerTotal and st.dealerTotal > 21 and #st.dealer.cards >= 4 end, "S") },
  { "a split, both doubled", find(function(st) return #st.hands == 2 and st.hands[1].bet == 2 and st.hands[2].bet == 2 end, "PDD") },
  { "a player bust", find(function(st) return st.hands[1].result == "bust" end, "HHH") },
  { "dealer blackjack", find(function(st) return st.dealerBJ and st.peeked and not st.playerBJ end, "") },
}
for _, c in ipairs(cases) do
  local res = c[2]
  check(res ~= nil, "found " .. c[1])
  res.game = "blackjack"
  UIp:BlackjackStartReels()
  UIp:Play(res, 100, G.Payout(res.totalX, 100), 0)
  for _ = 1, 4000 do if not UIp.playing then break end run(20) end
  check(not UIp.playing, c[1] .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ")")
end
UIp:ToggleBlackjackPaytable() check(UIp.blackjack.paytable:IsShown(), "the rules open") UIp:ToggleBlackjackPaytable()

print("4. a stalled hand is not cancelled")
-- Deals come from clock-based seeds, so a natural blackjack (either side) can settle the
-- hand at once; deal again until a hand is left open for the player.
for _ = 1, 10 do
  UIp.awaiting, UIp.playing = false, false
  UIp:OnSpinClicked()
  pump()
  if ps.pending and ps.pending.table and ps.pending.table.at then break end
  run(3)
end
check(ps.pending and ps.pending.table and ps.pending.table.at, "cards are out, the hand waits on the player")
local n = ps.pending.n
run(20)
check(ps.pending and ps.pending.n == n, "20 seconds later the hand is still open (no timeout cancel)")
-- the action buttons follow the table
local btn = UIp.blackjack.btn
check(btn.S:IsEnabled() and btn.H:IsEnabled(), "stand and hit are lit")
UIp:BlackjackAct("S")
pump() pump()
for _ = 1, 4000 do if not UIp.playing then break end run(20) end
check(not ps.pending and ps.balance == hs.balance, "the hand settles from the buttons")

print("5. a refused double is taken back")
do
  local done = false
  for _ = 1, 60 do
    player.ns.Spin(bet, "blackjack", false, "")
    pump()
    local p = ps.pending
    if p and p.table and p.table.at and p.table.legal.D then
      local real = hs.balance
      hs.balance = 0                                 -- the house's ledger can't cover the double
      player.ns.DealtAct("D")
      pump()
      hs.balance = real
      check(ps.pending and not ps.pending.acting and ps.pending.opt == "" and ps.pending.cost == bet, "the player takes the double back")
      player.ns.DealtAct("S")
      pump() pump()
      check(not ps.pending and ps.balance == hs.balance, "and the hand still settles")
      done = true
      break
    elseif p then
      while ps.pending and ps.pending.table and ps.pending.table.at and not ps.pending.acting do player.ns.DealtAct("S") pump() end
      pump()
    end
  end
  check(done, "found a hand to try it on")
end

print("6. a reload in the middle of a hand")
-- Deals come from clock-based seeds: deal again until a hand is left open (no natural).
local function dealOpen()
  local ok
  for _ = 1, 10 do
    ok = player.ns.Spin(bet, "blackjack", false, "")
    pump()
    if ps.pending and ps.pending.table and ps.pending.table.at then return ok end
    run(3)
  end
  return ok
end
do
  dealOpen()
  check(ps.pending and ps.pending.table, "a hand is out")
  -- what a /reload does: the addon forgets the hand, then rejoins
  ps.pending, ps.seated = nil, nil
  player.ns.Resume()
  pump() pump()
  check(not hs.pending and ps.seated and ps.balance == hs.balance and ps.nonce == hs.nonce, "the house stands the hand, settles it and seats them again")
  local ok = dealOpen()
  check(ok and ps.pending and ps.pending.table, "the next hand deals")
  while ps.pending and ps.pending.table and ps.pending.table.at and not ps.pending.acting do player.ns.DealtAct("S") pump() end
  pump()
  check(not ps.pending and ps.balance == hs.balance, "and settles")
end

print("6b. every hand is in History, readable, and the page follows live")
do
  local L = player.ns.Lobby
  L:Show("history", true)
  local hist = player.ns.db.history
  local before, bal0 = #hist, ps.balance
  player.ns.Spin(bet, "blackjack", false, "")
  pump()
  while ps.pending and ps.pending.table and ps.pending.table.at and not ps.pending.acting do player.ns.DealtAct("S") pump() end
  pump() pump()
  local line
  for i = before + 1, #hist do if hist[i]:find("Undermine Blackjack", 1, true) then line = hist[i] end end
  check(line ~= nil, "the hand is in History under the game's name")
  local plain = line and line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") or ""
  check(plain:find("  WIN ") or plain:find("  HIT ") or plain:find("  LOSS") or plain:find("  PUSH"), "it starts with WIN, HIT, LOSS or PUSH")
  check(plain:find("Balance " .. player.ns.Money(bal0, true) .. " -> " .. player.ns.Money(ps.balance, true), 1, true),
    "it shows the balance before and after")
  local shown = L.histLines[1]:GetText() or ""
  check(shown == hist[#hist] and #hist > before, "the open History page shows it without switching pages")
end

print("7. a forged deal is caught")
do
  local HG = host.ns.BlackjackEngine
  local realVisible = HG.Visible
  local forged = false
  -- a crooked house shows the player a different up card than the shoe dealt
  HG.Visible = function(st)
    local s = realVisible(st)
    if not forged and st.phase == "act" then
      forged = true
      local up = st.dealer.cards[1]
      return (s:gsub("/" .. up .. "/", "/" .. (up % 52 + 1) .. "/", 1))
    end
    return s
  end
  local flagged = 0
  player.ns.On("FAIRNESS", function() flagged = flagged + 1 end)
  for _ = 1, 20 do
    if forged then break end
    player.ns.Spin(bet, "blackjack", false, "")
    pump()
    while ps.pending and ps.pending.table and ps.pending.table.at and not ps.pending.acting do player.ns.DealtAct("S") pump() end
    pump()
  end
  HG.Visible = realVisible
  check(forged, "the house forged a deal")
  check(ps.verified == false and flagged > 0, "the player's replay caught it when the seed came out")
end

print("QUICK BLACKJACK TESTS PASSED")
