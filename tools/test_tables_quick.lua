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
local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
local function playAll(id, cases)
  for _, c in ipairs(cases) do
    local res = c.res
    res.game = id
    UIp:Play(res, 100, player.ns.Game(id).Payout(res.totalX, 100), 0)
    for _ = 1, 4000 do if not UIp.playing then break end run(20) end
    check(not UIp.playing, id .. ": " .. c.name .. " played to the end (" .. ("%.2fx"):format(res.totalX) .. ")")
  end
end
local function find(G, opt, test, tries)
  for k = 1, tries or 20000 do
    local res = G.Spin(lcg, nil, false, opt)
    if test(res) then return res end
  end
end

print("19. Steamwheedle Roulette")
local R = player.ns.RouletteEngine
UIp:SetGame("roulette")
check(UIp.game == "roulette" and UIp.roulette.stage:IsShown(), "table switched to roulette")
check(R.CleanMode("n17") == "n17" and R.CleanMode("n37") == "red" and R.CleanMode("blue") == "red" and R.CleanMode("c2") == "c2", "bets are cleaned")
check(R.CleanMode("n17,blue,red,n17,d2") == "red,d2,n17", "several chips: junk and repeats dropped, fixed order")
check(R.BuyCost("red,n17,d2") == 3 and R.BuyCost("red") == 1, "each chip costs one bet")
check(#R.Spots("n0,n1,n2,n3,n4,n5,n6,n7,n8,n9,n10,n11") == R.MAX_CHIPS, "no more than " .. R.MAX_CHIPS .. " chips")
check(R.MaxWinX("red") == 2 and R.MaxWinX("black,n17,d2") == 41 and R.MaxWinX("n1,n2,n3") == 36, "top win of a set of chips")
check(player.ns.MaxBetFor("roulette", "black,n17,d2", 4100) == 3600 and player.ns.MaxBetFor("roulette", "red,odd", 4100) == 4100,
  "chips that could pay more than 36x share the max bet")
do
  local r = R.Spin(function() return (9 - 1 + 0.5) / 37 end, nil, false, "black,n17,d2,red") -- pocket 9 holds 17
  check(r.steps[1].n == 17 and r.totalX == 41 and #r.steps[1].wins == 3, "17 pays black, the straight and the dozen: 41x the chip")
  local e = 0
  for _, x in ipairs(R.WHEEL) do local t = 0 for _, k in ipairs(R.Spots("black,n17,d2,red")) do t = t + R.Pays(k, x) end e = e + t end
  check(math.abs(e / 37 / 4 - 36 / 37) < 1e-9, "several chips still return 36/37 each")
end
check(R.Pays("red", 1) == 2 and R.Pays("red", 2) == 0 and R.Pays("red", 0) == 0 and R.Pays("n0", 0) == 36, "red and zero")
check(R.Pays("d3", 36) == 3 and R.Pays("c1", 34) == 3 and R.Pays("c1", 36) == 0 and R.Pays("high", 19) == 2, "dozens, columns, high")
do
  local n, sum = 0, 0
  for _, bet in ipairs({ "red", "odd", "d2", "c3", "n5" }) do
    local e = 0
    for _, x in ipairs(R.WHEEL) do e = e + R.Pays(bet, x) end
    sum, n = sum + e / 37, n + 1
  end
  check(math.abs(sum / n - 36 / 37) < 1e-9, "every bet returns 36/37")
  local a, b = R.Spin(stream(9), nil, false, "n7"), R.Spin(stream(9), nil, false, "n7")
  check(a.steps[1].n == b.steps[1].n, "deterministic")
end
UIp:RoulettePick("n17")
check(UIp:SpinOpt() == "red,n17", "clicking a number adds a chip to the one on red")
UIp:RoulettePick("red")
check(UIp:SpinOpt() == "n17", "clicking a chip takes it off")
UIp:RouletteClear()
check(UIp:RouletteEmpty(), "CLEAR takes every chip off")
UIp:OnSpinClicked()
check(not UIp.awaiting and UIp.status:GetText():find("Place a chip"), "no spin with nothing on the layout")
for n = 1, 11 do UIp:RoulettePick("n" .. n) end
check(#R.Spots(UIp:SpinOpt()) == R.MAX_CHIPS and UIp.status:GetText():find("most a spin takes"), "the 11th chip is refused")
UIp:RouletteClear()
UIp:RoulettePick("black") UIp:RoulettePick("n17") UIp:RoulettePick("d2")
playAll("roulette", {
  { name = "three chips, all three paid", res = find(R, "black,n17,d2", function(r) return r.totalX == 41 end) },
  { name = "three chips, one paid", res = find(R, "black,n17,d2", function(r) return r.totalX == 2 end) },
  { name = "an even-money win", res = find(R, "red", function(r) return r.totalX == 2 end) },
  { name = "a straight-up hit", res = find(R, "n17", function(r) return r.totalX == 36 end) },
  { name = "zero", res = find(R, "red", function(r) return r.steps[1].n == 0 end) },
})
UIp:ToggleRoulettePaytable() check(UIp.roulette.paytable:IsShown(), "paytable opens") UIp:ToggleRoulettePaytable()

print("20. Tinker Town Keno")
local K = player.ns.KenoEngine
UIp:SetGame("keno")
check(UIp.game == "keno" and UIp.keno.stage:IsShown(), "table switched to keno")
check(K.CleanMode("5.3.3.99.0.12") == "3.5.12", "marks: sorted, deduped, 1-80 only")
check(K.CleanMode("") == K.CleanMode(K.DEFAULT) and #K.ParseMarks("1.2.3.4.5.6.7.8.9.10.11.12") == 10, "empty gets the house pick, 10 marks at most")
do
  local res = K.Spin(stream(3), nil, false, "1.2.3")
  local seen, ok = {}, #res.steps[1].drawn == 20
  for _, n in ipairs(res.steps[1].drawn) do if seen[n] or n < 1 or n > 80 then ok = false end seen[n] = true end
  check(ok, "20 different balls from 1-80")
end
UIp:KenoSet({ 4, 8, 15, 16, 23, 42 })
check(UIp:SpinOpt() == "4.8.15.16.23.42", "the marks go out as the bet")
UIp:KenoToggle(4)
check(UIp:SpinOpt() == "8.15.16.23.42", "clicking a mark removes it")
UIp:KenoQuick()
check(#K.ParseMarks(UIp:SpinOpt()) == 5, "quick pick keeps the spot count")
playAll("keno", {
  { name = "a miss", res = find(K, "1.2.3.4.5", function(r) return r.totalX == 0 end) },
  { name = "a 4-catch on 5 spots", res = find(K, "1.2.3.4.5", function(r) return r.steps[1].hits == 4 end, 60000) },
  { name = "1 spot caught", res = find(K, "7", function(r) return r.totalX > 0 end) },
})
UIp:ToggleKenoPaytable() check(UIp.keno.paytable:IsShown(), "paytable opens") UIp:ToggleKenoPaytable()

print("21. Grim Guzzler Dice")
local D = player.ns.DiceEngine
UIp:SetGame("dice")
check(UIp.game == "dice" and UIp.dice.stage:IsShown(), "table switched to dice")
check(D.CleanMode("o50") == "o50" and D.CleanMode("o99") == D.DEFAULT and D.CleanMode("d500") == D.DEFAULT and D.CleanMode("d1000") == "d1000", "calls are cleaned")
local c, x = D.Odds("o50")
check(math.abs(c - 0.5) < 1e-12 and x == 1.92, "over 50: 50% for 1.92x")
c, x = D.Odds("u4")
check(math.abs(c - 0.03) < 1e-12 and x == 32, "under 4: 3% for 32x")
for _, n in ipairs(D.STARTS) do
  local w, p = D.Odds("d" .. n)
  check(w > 0.49 and w < 0.51 and math.abs(w * p - 0.96) < 0.001, ("deathroll from %d: %.4f to win, pays %.3fx"):format(n, w, p))
end
do
  -- deathroll by hand: brute-force the small case and compare
  local Ls = { [1] = 1 }
  for nn = 2, 12 do local s = 0 for r = 2, nn - 1 do s = s + 1 - Ls[r] end Ls[nn] = (2 + s) / (nn + 1) end
  local trials, lost = 200000, 0
  local rr = stream(5)
  for _ = 1, trials do
    local cur, me = 12, true
    while true do
      local r = math.floor(rr() * cur) + 1
      if r == 1 then if me then lost = lost + 1 end break end
      cur, me = r, not me
    end
  end
  check(math.abs(lost / trials - Ls[12]) < 0.005, ("deathroll odds match a brute-force run (%.4f vs %.4f)"):format(lost / trials, Ls[12]))
  local res = D.Spin(stream(11), nil, false, "d1000")
  local okSeq = res.steps[1].max == 1000
  for i = 2, #res.steps - 2 do if res.steps[i].max ~= res.steps[i - 1].roll then okSeq = false end end
  check(okSeq and res.steps[#res.steps - 1].type == "deathroll_end", "each roll is 1 to the last roll")
end
UIp:DicePick({ kind = "hilo", over = false, line = 30 })
check(UIp:SpinOpt() == "u30", "Hi-Lo controls make the call")
UIp:DicePick({ line = 200 })
check(UIp:SpinOpt() == "u97", "the line stops at 97")
UIp:DicePick({ kind = "death", start = 10000 })
check(UIp:SpinOpt() == "d10000", "deathroll start picks the call")
playAll("dice", {
  { name = "a Hi-Lo win", res = find(D, "o50", function(r) return r.totalX > 0 end) },
  { name = "a Hi-Lo loss", res = find(D, "o90", function(r) return r.totalX == 0 end) },
  { name = "a deathroll win", res = find(D, "d1000", function(r) return r.totalX > 0 end) },
  { name = "a deathroll loss", res = find(D, "d100", function(r) return r.totalX == 0 end) },
})
UIp:ToggleDicePaytable() check(UIp.dice.paytable:IsShown(), "paytable opens") UIp:ToggleDicePaytable()
do -- deathroll by hand: each of your rolls waits for ROLL (or SPIN); the house rolls itself
  UIp.dice.handBtn.scripts.OnClick(UIp.dice.handBtn)
  check(player.ns.db.diceByHand and UIp.dice.handBtn.text:GetText() == "ROLL: BY HAND", "the ROLL toggle switches to by hand")
  local res = find(D, "d1000", function(r) return #r.steps >= 6 end)
  res.game = "dice"
  local mine = 0
  for _, st in ipairs(res.steps) do if st.type == "roll" and st.who == "player" then mine = mine + 1 end end
  UIp:Play(res, 100, D.Payout(res.totalX, 100), 0)
  run(5)
  check(UIp.playing and UIp.dice.rollBtn:IsShown() and UIp.dice.waitRoll, "it stops at your first roll with a ROLL button")
  run(60)
  check(UIp.playing and UIp.dice.waitRoll, "and waits as long as you like")
  local clicks = 0
  for _ = 1, 400 do
    if not UIp.playing then break end
    if UIp.dice.waitRoll then
      clicks = clicks + 1
      if clicks % 2 == 1 then UIp.dice.rollBtn.scripts.OnClick(UIp.dice.rollBtn) else UIp:OnSpinClicked() end
    end
    run(2)
  end
  check(not UIp.playing and clicks == mine, ("every one of your %d rolls took a click (ROLL or SPIN), then the hand finished"):format(mine))
  UIp.dice.handBtn.scripts.OnClick(UIp.dice.handBtn)
  check(not player.ns.db.diceByHand, "and back to auto")
end

print("22. a real roulette spin through the session")
UIp:SetGame("roulette")
UIp:RouletteClear()
UIp:RoulettePick("n17")
local ps, hs = player.session(), host.acct(player)
local before = ps.balance
assert(player.ns.Spin(100, "roulette", false, "n17"))
pump() run(30)
check(ps.balance == hs.balance and ps.nonce == hs.nonce, "both ledgers agree after a roulette spin")
check(ps.balance == before - 100 or ps.balance == before + 3500, "it cost the bet or paid 35 to 1")
before = ps.balance
assert(player.ns.Spin(100, "roulette", false, "black,n17,d2"))
pump() run(30)
local paid = ps.balance - before + 300
check(ps.balance == hs.balance and ps.nonce == hs.nonce, "three chips: both ledgers agree")
check(paid == 0 or paid == 200 or paid == 300 or paid == 500 or paid == 3900 or paid == 4100,
  "three chips cost 3 bets and paid a sum of their wins (" .. paid .. "c)")
UIp:SetGame("kettles")

print("QUICK TABLES TESTS PASSED")
