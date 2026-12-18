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
pump() run(0.3, true) -- the gold goes in once the house's addon accepts
check(T.tradeOpen() and player.tradeMoney == 500000, "trade opened with 50g filled in")
T.completeTrade()
check(ps.balance == 500000 and hs.balance == 500000, "both ledgers show 50g")
check(player.money == 250 * 10000 and host.money == 1050 * 10000, "gold actually moved")
local _, maxBet = player.ns.AllowedBets(ps)
print(("      max bet = %s"):format(player.ns.Money(ps.maxBet, true)))
check(ps.maxBet == math.floor((1050 * 10000 - 500000) / 4999), "max bet covers a 5000x win from the house's own gold")

print("3. spins")
local spins = 160
local games = { "kettles", "boars", "wolves", "murlocs", "winds", "treats", "wanted" }
local WantG = player.ns.WantedEngine
local WANT_MODES = { "base", "heist", "base", "base", "duel", "base", "base", "dead" }
local wantModes = {}
local TreatG = player.ns.TreatsEngine
local treatBuys = 0
local FishG = player.ns.FishEngine
local WindG = player.ns.WindsEngine
local WIND_MODES = { "base", "ante", "base", "ante", "buy", "base" }
local windModes = {}
local FISH_MODES = { "base", "lure", "base", "pearl", "base", "shallows", "base", "epic", "lure", "tide" }
local bought, count, boarBought, fishModes = 0, {}, { lock = 0, free = 0 }, {}
for i = 1, spins do
  local game = games[(i % #games) + 1]
  local list, maxNow = player.ns.AllowedBets(ps, game)
  local all = player.ns.GameBets(game, ps.betx)
  assert(#list > 0, "no stake allowed on " .. game)
  -- cycle through the low stakes the house allows
  local bet = list[(i % math.min(4, #list)) + 1]
  assert(player.ns.IsBet(bet, game, ps.betx) and bet <= maxNow, "stake " .. bet .. " not offered on " .. game)
  local buy, opt = false, nil
  if game == "wolves" and i % 30 == 3 and ps.balance >= bet * player.ns.WolfEngine.BUY_COST then buy = true end
  if game == "boars" then
    opt = (i % 8 == 5) and "free" or "lock"
    if i % 12 == 1 and ps.balance >= bet * player.ns.BoarEngine.BuyCost(opt) then
      buy = true
      boarBought[opt] = boarBought[opt] + 1
    end
  end
  if game == "murlocs" then
    opt = FISH_MODES[(math.floor(i / 4) % #FISH_MODES) + 1]
    bet = all[1]
    if ps.balance < bet * FishG.BuyCost(opt) then opt = "base" end
    buy = FishG.MODES[opt].buy or false
    fishModes[opt] = (fishModes[opt] or 0) + 1
  end
  if game == "winds" then
    opt = WIND_MODES[(math.floor(i / 5) % #WIND_MODES) + 1]
    bet = all[1]
    if ps.balance < bet * WindG.BuyCost(opt) then opt = "base" end
    buy = WindG.MODES[opt].buy or false
    windModes[opt] = (windModes[opt] or 0) + 1
  end
  if game == "treats" then
    opt = (math.floor(i / 6) % 5 == 2) and "buy" or "base"
    bet = all[1]
    if ps.balance < bet * TreatG.BuyCost(opt) then opt = "base" end
    buy = opt == "buy"
    if buy then treatBuys = treatBuys + 1 end
  end
  if game == "wanted" then
    opt = WANT_MODES[(math.floor(i / 7) % #WANT_MODES) + 1]
    bet = all[1]
    if ps.balance < bet * WantG.BuyCost(opt) then opt = "base" end
    buy = WantG.MODES[opt].buy or false
    wantModes[opt] = (wantModes[opt] or 0) + 1
  end
  if buy then bought = bought + 1 end
  count[game] = (count[game] or 0) + 1
  local ok = player.ns.Spin(bet, game, buy, opt)
  assert(ok, "spin " .. i .. " refused (" .. game .. " " .. bet .. ", balance " .. ps.balance .. ")")
  if game == "boars" and buy then
    assert(ps.pending.cost == bet * player.ns.BoarEngine.BuyCost(opt), "Blood Hoard buy priced for the pick")
  end
  if game == "murlocs" then
    assert(ps.pending.opt == opt and ps.pending.cost == bet * FishG.BuyCost(opt), "Rainbow Catch " .. opt .. " priced at " .. FishG.BuyCost(opt) .. "x")
  end
  if game == "winds" then
    assert(ps.pending.opt == opt and ps.pending.cost == math.ceil(bet * WindG.BuyCost(opt) - 1e-9), "Four Winds " .. opt .. " priced at " .. WindG.BuyCost(opt) .. "x")
  end
  pump()
  assert(ps.nonce == i and hs.nonce == i, "nonce mismatch at spin " .. i)
  assert(ps.balance == hs.balance, ("ledger mismatch at spin %d: %d vs %d"):format(i, ps.balance, hs.balance))
  assert(not ps.mismatch, "player flagged mismatch")
  run(30)
end
check(true, ("%d spins (%d kettles, %d Spirit Wolves, %d Blood Hoard, %d Rainbow Catch, %d Four Winds, %d Hallow's Treats, %d Most Wanted, %d bought features), ledgers identical, final balance %s"):format(
  spins, count.kettles or 0, count.wolves or 0, count.boars or 0, count.murlocs or 0, count.winds or 0, count.treats or 0, count.wanted or 0, bought, player.ns.Money(ps.balance, true)))
check((windModes.base or 0) > 0 and (windModes.ante or 0) > 0 and (windModes.buy or 0) > 0,
  ("Four Winds played plain, with Double Chance and bought (%d / %d / %d)"):format(windModes.base or 0, windModes.ante or 0, windModes.buy or 0))
check(boarBought.lock > 0 and boarBought.free > 0, "Blood Hoard bought with both picks (" .. boarBought.lock .. " lock, " .. boarBought.free .. " free)")
do
  local seen = {}
  for _, m in ipairs(FishG.MODE_ORDER) do if fishModes[m] then seen[#seen + 1] = m .. " " .. fishModes[m] end end
  check(#seen == #FishG.MODE_ORDER, "Rainbow Catch played in every mode, each charged its own price (" .. table.concat(seen, ", ") .. ")")
end
check(bought > 0, "bonus buys went through both ledgers")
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
do
  local before2 = ps.nonce
  check(not player.ns.Spin(100, "kettles", true), "Gumbo Kettles has no bonus buy")
  check(not player.ns.Spin(3, "boars"), "a stake that isn't on the ladder is refused")
  check(ps.nonce == before2 and not ps.pending, "nothing was sent for them")
end
do
  check(#player.ns.GameBets("wolves") == #player.ns.BET_LADDER, "every game takes every stake on the ladder")
  check(player.ns.CleanOpt("murlocs", "nonsense") == "base" and player.ns.CleanOpt("kettles", "pearl") == "", "spin options are cleaned per game")
end
check(ps.verified, "every house seed verified")
check(hs.spins == spins, "house counted the spins")

print("4. house can't take a bet it can't cover")
local before = ps.nonce
local realMax = ps.maxBet
local tooBig
for _, v in ipairs(player.ns.GameBets("kettles", ps.betx)) do if not tooBig and v > realMax then tooBig = v end end
if ps.balance < tooBig then -- top up so only the house's limit stands in the way
  player.ns.RequestDeposit(tooBig) T.completeTrade()
end
ps.maxBet, ps.risk = 10 ^ 9, 10 ^ 9 -- player's view is spoofed high; the house must still refuse
assert(player.ns.Spin(tooBig), "spin wasn't sent")
pump()
check(hs.nonce == before and not hs.pending, "house rejected a " .. player.ns.Money(tooBig, true) .. " bet over its limit")
check(ps.maxBet < 10 ^ 9, "and told the player the real limit")

print("5. cash out by trade")
local owed = ps.balance
player.ns.RequestCashout("trade")
pump()
local pop = host.popups[#host.popups]
check(pop.which == "BILGEWATERCASINO_CASHOUT", "house sees the cash-out popup")
local playerGoldBefore = player.money
host.ns.HousePayout(player.name, owed)
pump() run(0.3, true) -- filled in once the player's addon accepts
check(host.tradeMoney == owed, "house's trade filled with the payout")
T.completeTrade()
check(ps.balance == 0 and hs.balance == 0, "ledgers zeroed")
check(player.money == playerGoldBefore + owed, "player received " .. player.ns.Money(owed, true))
player.ns.EndSession()
pump()
check(not player.session() and not hs.seated, "player left, seat freed")

print("6. a cheating house is caught")
player.env.SlashCmdList.BILGEWATERCASINO("play Gallywix")
pump()
host.ns.HouseSeat(player.name)
pump()
ps = player.session()
player.ns.RequestDeposit(10000)
T.completeTrade()
hs.chain[hs.chainPos + 1] = host.ns.Fair.NewSecret() -- house swaps the next seed after committing
player.ns.Spin(50)
pump()
check(ps.verified == false, "player detected the swapped seed")
check(not player.ns.Spin(50), "player can't keep spinning after a failed check")
player.ns.RequestCashout("trade")
pump()
host.ns.HousePayout(player.name)
T.completeTrade()
player.ns.EndSession()
pump()

print("7. solo practice table")
for _, c in ipairs(T.list) do c.queue = {} end
local realGold = player.money
player.env.SlashCmdList.BILGEWATERCASINO("practice")
run(1, true)
ps = player.session()
local house = player.ns.practiceHouse
check(ps and ps.practice and ps.seated and house, "practice table opened and seated")
player.ns.RequestDeposit(100 * 10000)
local pa = house.accounts[player.name]
check(ps.balance == 1000000 and pa.balance == 1000000, "pretend deposit credited")
local _, pmax = player.ns.AllowedBets(ps)
check(ps.maxBet == math.floor(5000 * 10000 / 4999), "max bet from the 5000g pretend bank")
for i = 1, 100 do
  local bet = math.min(500, ps.maxBet)
  assert(player.ns.Spin(bet), "practice spin " .. i .. " refused")
  run(30)
  assert(ps.nonce == i and pa.nonce == i, "practice nonce mismatch at " .. i)
  assert(ps.balance == pa.balance, "practice ledger mismatch at " .. i)
end
check(ps.verified, "100 practice spins, seeds verified, ledgers match: " .. player.ns.Money(ps.balance, true))
check(#(host.queue or {}) == 0, "nothing was whispered to anyone")
player.ns.RequestCashout()
check(ps.balance == 0, "pretend cash-out")
player.ns.EndSession()
check(not player.session() and not player.ns.practiceHouse, "practice table closed")
check(player.money == realGold, "real gold untouched")

print("8. machine animations ran")
local names = {}
for name, count in pairs(T.sounds) do names[#names + 1] = name .. "=" .. count end
table.sort(names)
print("      sounds: " .. table.concat(names, " "))
check(T.sounds.spin_start and T.sounds.reel_stop and T.sounds.reel_stop >= 5, "reels spun and stopped with sound")
check(not player.ns.UI.playing, "playback finished")

print("9. every feature plays through the machine")
local E = player.ns.Engine
local seedX = 12345.0
local function lcg() seedX = (seedX * 16807.0) % 2147483647.0 return seedX / 2147483647.0 end
local wanted = {
  { name = "Double Batch (2 grids)", test = function(st) return st.type == "snh_start" and st.grids == 2 end },
  { name = "Hot Sauce poured", test = function(st) if st.type ~= "snh_spin" then return end for g = 1, #st.grids do if #st.grids[g].sauce > 0 then return true end end end },
  { name = "full column collected", test = function(st) return st.type == "snh_collect" end },
  { name = "spins came round again", test = function(st) if st.type ~= "snh_spin" then return end for g = 1, #st.grids do if st.grids[g].extra then return true end end end },
  { name = "Trade Prince Wheel jackpot", test = function(st) return st.type == "wheel" and type(st.result) == "string" end },
  { name = "Trade Prince Wheel SUPER", test = function(st) return st.type == "trigger" and st.super end },
  { name = "Gallywix wild nudge", test = function(st) return st.type == "spin" and #st.expanded > 0 end },
  { name = "GRAND from G-R-A-N-D", test = function(st) return st.type == "snh_collect" and st.grand end },
}
local found = {}
for _ = 1, 400000 do
  local res = E.Spin(lcg)
  for w = 1, #wanted do
    if not found[w] then
      for k = 1, #res.steps do
        if wanted[w].test(res.steps[k]) then found[w] = res break end
      end
    end
  end
  local all = true
  for w = 1, #wanted do if not found[w] then all = false end end
  if all then break end
end
local UIp = player.ns.UI
for w = 1, #wanted do
  local res = found[w]
  if res then
    local stops, loops = T.sounds.reel_stop or 0, T.sounds.reel_loop or 0
    local bonusSpins = 0
    for k = 1, #res.steps do if res.steps[k].type == "snh_spin" then bonusSpins = bonusSpins + 1 end end
    UIp:Play(res, 100, E.Payout(res.totalX, 100), 0)
    run(300)
    check(not UIp.playing, wanted[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ")")
    if bonusSpins > 0 then
      check((T.sounds.reel_loop or 0) - loops >= bonusSpins, "  bonus spins run the reel sound (" .. bonusSpins .. " spins)")
      check((T.sounds.reel_stop or 0) + (T.sounds.slam or 0) > stops, "  bonus columns stop with a thunk")
      local still = 0
      for g = 1, 2 do
        for idx = 1, 15 do if UIp.boards[g].cells[idx].spinner:IsShown() then still = still + 1 end end
      end
      check(still == 0, "  no cell left spinning")
    end
  else
    print("  --  no spin found for " .. wanted[w].name)
  end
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
check(UIp.game == "kettles" and UIp.window:IsShown() and not UIp.wolf.stage:IsShown(), "switched back to the kettles")

print("11. Blood Hoard plays through the machine")
local B = player.ns.BoarEngine
UIp:SetGame("boars")
check(UIp.game == "boars" and UIp.boar.stage:IsShown() and not UIp.window:IsShown() and not UIp.wolf.stage:IsShown(), "cabinet switched to Blood Hoard")
do
  -- the same stream gives the same result; the pick changes the bonus, so it's part of the commitment
  local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
  local a1, a2 = B.Spin(stream(99), nil, true, "lock"), B.Spin(stream(99), nil, true, "lock")
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps, "Blood Hoard is deterministic")
  local f1 = B.Spin(stream(99), nil, true, "free")
  check(f1.steps[2].type == "fs_start" and a1.steps[2].type == "lock_start", "the pick decides the bonus")
end
UIp:SetBoarPick("free")
check(player.ns.db.boarPick == "free" and UIp:BoarPick() == "free", "pick is remembered")
UIp:SetBoarPick("lock")
do
  -- The original's rules: idols open the pick, 6+ gems lock, a picked lock starts with 6+
  local okLock, okPick, okStart, sawLock, sawPick = true, true, true, false, false
  for k = 1, 4000 do
    local res = B.Spin(lcg, nil, false, (k % 2 == 0) and "free" or "lock")
    local spin
    for j = 1, #res.steps do if res.steps[j].type == "spin" then spin = res.steps[j] break end end
    local hasLock, hasPick = false, false
    for j = 1, #res.steps do
      local st = res.steps[j]
      if st.type == "lock_start" and st.reason == "gems" then hasLock = true end
      if st.type == "pick" then hasPick = true end
      if st.type == "lock_start" and st.reason == "idols" and #st.locked < B.LOCK_START then okStart = false end
    end
    if hasLock ~= (#spin.gems >= B.GEM_TRIGGER) then okLock = false end
    if hasPick ~= (spin.idols >= 3) then okPick = false end
    sawLock, sawPick = sawLock or hasLock, sawPick or hasPick
  end
  check(okPick and sawPick, "3+ Razorfen Idols, and only they, open the picked bonus")
  check(okLock and sawLock, "6+ Blood Gems, and only they, start a Hoard Lock straight away")
  check(okStart, "a Hoard Lock picked from idols always starts with at least " .. B.LOCK_START .. " gems")
end
local bwant = {
  { name = "Hoard Lock from 3 idols", test = function(st) return st.type == "pick" and not st.bought and st.choice == "lock" end },
  { name = "Hoard Lock from 6+ Blood Gems", test = function(st) return st.type == "lock_start" and st.reason == "gems" and #st.locked >= 6 end },
  { name = "Hoard Lock inside free spins", test = function(st) return st.type == "lock_start" and st.reason == "fs" end },
  { name = "fused BIG gem", test = function(st) if st.type ~= "lock_end" then return end for k = 1, #st.shapes do if st.shapes[k].shape == 4 then return true end end end },
  { name = "fused GIANT gem", test = function(st) if st.type ~= "lock_end" then return end for k = 1, #st.shapes do if st.shapes[k].shape == 2 or st.shapes[k].shape == 3 then return true end end end },
  { name = "COLOSSAL gem", test = function(st) if st.type ~= "lock_end" then return end for k = 1, #st.shapes do if st.shapes[k].shape == 1 then return true end end end },
  { name = "Thornwheel", test = function(st) return st.type == "wheel" end },
  { name = "full hoard GRAND", test = function(st) return st.type == "lock_end" and st.full end },
  { name = "free spins from 3 idols", test = function(st) return st.type == "pick" and not st.bought and st.choice == "free" end },
  { name = "wild nudge", test = function(st) return st.type == "fs_spin" and #st.nudged > 0 and st.win > 0 end },
  { name = "free spins retrigger", test = function(st) return st.type == "fs_spin" and st.retrigger > 0 end },
  { name = "big line win", test = function(st) return st.type == "spin" and st.win >= 10 end },
}
local bfound = {}
for k = 1, 60000 do
  local buy = k % 3 ~= 0
  local res = B.Spin(lcg, nil, buy, (k % 2 == 0) and "free" or "lock")
  for w = 1, #bwant do
    if not bfound[w] then
      for j = 1, #res.steps do
        if bwant[w].test(res.steps[j]) then bfound[w] = res break end
      end
    end
  end
  local all = true
  for w = 1, #bwant do if not bfound[w] then all = false end end
  if all then break end
end
bwant[#bwant + 1] = { name = "bought Hoard Lock" }
bfound[#bwant] = B.Spin(lcg, nil, true, "lock")
bwant[#bwant + 1] = { name = "bought free spins" }
bfound[#bwant] = B.Spin(lcg, nil, true, "free")
for w = 1, #bwant do
  local res = bfound[w]
  if res then
    res.game = "boars"
    local loops, locks = T.sounds.reel_loop or 0, T.sounds.gem_lock or 0
    UIp:Play(res, 100, B.Payout(res.totalX, 100), 0)
    for _ = 1, 150 do if not UIp.playing then break end run(20) end
    check(not UIp.playing, bwant[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ")")
    local fsSpins, lockSpins = 0, 0
    for k = 1, #res.steps do
      if res.steps[k].type == "fs_spin" then fsSpins = fsSpins + 1 end
      if res.steps[k].type == "lock_spin" then lockSpins = lockSpins + 1 end
    end
    if fsSpins > 0 then
      check((T.sounds.reel_loop or 0) - loops >= fsSpins, "  every free spin rolled the reels (" .. fsSpins .. ")")
      check(UIp.boar.fs == nil, "  free spins cleaned up")
    end
    if lockSpins > 0 then
      check((T.sounds.reel_loop or 0) - loops >= lockSpins and (T.sounds.gem_lock or 0) > locks, "  every respin rolled and gems locked (" .. lockSpins .. " respins)")
      check(UIp.boar.lock == nil and not UIp.boar.board:IsShown() and not UIp.boar.wheel:IsShown(), "  hoard board cleaned up")
    end
  else
    print("  --  no spin found for " .. bwant[w].name)
  end
end
check((T.sounds.crack or 0) > 0 and (T.sounds.tick or 0) > 0, "gems cracked and the Thornwheel ticked")
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.boar.stage:IsShown(), "switched back to the kettles")

print("12. Rainbow Catch plays through the machine")
local Fh = player.ns.FishEngine
UIp:SetGame("murlocs")
check(UIp.game == "murlocs" and UIp.fish.stage:IsShown() and not UIp.window:IsShown() and not UIp.boar.stage:IsShown(), "cabinet switched to Rainbow Catch")
do
  local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
  local a1, a2 = Fh.Spin(stream(77), nil, nil, "pearl"), Fh.Spin(stream(77), nil, nil, "pearl")
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps, "Rainbow Catch is deterministic")
  local b1 = Fh.Spin(stream(77), nil, nil, "tide")
  check(b1.steps[2].type == "bonus_start" and b1.steps[2].kind == "tide" and b1.bought, "the mode decides the spin (a Sticky Tide buy)")
  check(player.ns.SpinCost("murlocs", 100, false, "epic") == 50000 and player.ns.SpinCost("murlocs", 100, true, "shallows") == 6000,
    "feature spins and buys cost their multiple of the bet")
end
UIp:SetFishMode("pearl")
check(player.ns.db.fishMode == "pearl" and UIp:SpinOpt() == "pearl", "spin mode is remembered")
UIp:SetFishMode("base")
local function anyLog(kind, extra)
  return function(st)
    if st.type ~= "reveal" then return end
    for _, e in ipairs(st.log) do if e.type == kind and (not extra or extra(e)) then return true end end
  end
end
local fwant = {
  { name = "cluster win", test = function(st) return st.type == "cascade" end },
  { name = "chain of super cascades", test = function(st) return st.type == "cascade" and #st.removed >= 12 end },
  { name = "Rainbow Pearl opens golden shoals", test = function(st) return st.type == "reveal" and not st.epic and st.total > 0 end },
  { name = "kelp charm multiplies", test = anyLog("kelp", function(e) return #e.hit > 0 end) },
  { name = "golden kelp multiplies everything", test = anyLog("gold", function(e) return #e.hit > 0 end) },
  { name = "murloc net collects", test = anyLog("net", function(e) return #e.got > 0 end) },
  { name = "Epic Pearl", test = function(st) return st.type == "reveal" and st.epic end },
  { name = "Murky Shallows from 3 Fin Tokens", test = function(st) return st.type == "bonus_start" and st.kind == "shallows" end },
  { name = "Sticky Tide from 4 Fin Tokens", test = function(st) return st.type == "bonus_start" and st.kind == "tide" end },
  { name = "Mrrgl Meter levels up", test = function(st) return st.type == "fs_after" and st.levelUp > 0 end },
}
local ffound = {}
local MODES = { "base", "lure", "base", "lure", "pearl" }
for k = 1, 12000 do
  local res = Fh.Spin(lcg, nil, nil, MODES[(k % #MODES) + 1])
  for w = 1, #fwant do
    if not ffound[w] then
      for j = 1, #res.steps do
        if fwant[w].test(res.steps[j]) then ffound[w] = res break end
      end
    end
  end
  local all = true
  for w = 1, #fwant do if not ffound[w] then all = false end end
  if all then break end
end
for _, m in ipairs({ "pearl", "epic", "shallows", "tide" }) do
  fwant[#fwant + 1] = { name = Fh.MODES[m].name }
  ffound[#fwant] = Fh.Spin(lcg, nil, nil, m)
end
for w = 1, #fwant do
  local res = ffound[w]
  if res then
    res.game = "murlocs"
    local opens, falls = T.sounds.shoal_open or 0, T.sounds.splash or 0
    UIp:Play(res, 100, Fh.Payout(res.totalX, 100), 0)
    for _ = 1, 125 do if not UIp.playing then break end run(20) end
    check(not UIp.playing, fwant[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ", " .. res.mode .. ")")
    local reveals, fsSpins = 0, 0
    for k = 1, #res.steps do
      if res.steps[k].type == "reveal" then reveals = reveals + 1 end
      if res.steps[k].type == "fs_spin" then fsSpins = fsSpins + 1 end
    end
    if reveals > 0 then check((T.sounds.shoal_open or 0) > opens, "  shoals opened with sound (" .. reveals .. " reveals)") end
    if fsSpins > 0 then
      check((T.sounds.splash or 0) - falls >= fsSpins, "  every free spin dropped a new grid (" .. fsSpins .. ")")
      check(UIp.fish.fs == nil and not UIp.fish.spinning, "  bonus cleaned up")
    end
  else
    print("  --  no spin found for " .. fwant[w].name)
  end
end
check((T.sounds.cascade or 0) > 0 and (T.sounds.bubble or 0) > 0, "cascades and bubbles sounded")
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.fish.stage:IsShown(), "switched back to the kettles")

print("13. Four Winds plays through the machine")
local Wn = player.ns.WindsEngine
UIp:SetGame("winds")
check(UIp.game == "winds" and UIp.winds.stage:IsShown() and not UIp.window:IsShown() and not UIp.fish.stage:IsShown(), "cabinet switched to Four Winds")
do
  local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
  local a1, a2 = Wn.Spin(stream(91)), Wn.Spin(stream(91))
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps, "Four Winds is deterministic")
  local b1 = Wn.Spin(stream(91), nil, nil, "buy")
  check(b1.bought and b1.steps[3].type == "fs_start" and b1.steps[3].spins == 15, "a buy starts 15 free spins")
  check(player.ns.SpinCost("winds", 100, false, "ante") == 125 and player.ns.SpinCost("winds", 1, false, "ante") == 2
    and player.ns.SpinCost("winds", 100, true, "buy") == 10000, "Double Chance costs 1.25x (rounded up to a whole copper), the buy 100x")
  -- pay anywhere: 8+ anywhere pays, 7 doesn't
  local g = {}
  for c = 1, 6 do g[c] = {} for r = 1, 5 do g[c][r] = ((c + r) % 4) + 6 end end
  for _, p in ipairs({ { 1, 1 }, { 3, 2 }, { 6, 5 }, { 2, 4 }, { 5, 1 }, { 4, 3 }, { 1, 5 } }) do g[p[1]][p[2]] = 1 end
  local w7 = Wn.Wins(g)
  local crown7 = false
  for _, w in ipairs(w7) do if w.sym == 1 then crown7 = true end end
  g[6][1] = 1
  local crown8 = false
  for _, w in ipairs(Wn.Wins(g)) do if w.sym == 1 and w.n == 8 then crown8 = w.x == Wn.Pays[1][1] * Wn.Tune.payScale end end
  check(not crown7 and crown8, "8 crowns anywhere pay (scattered, not touching), 7 don't")
end
UIp:SetWindsMode("ante")
check(player.ns.db.windsMode == "ante" and UIp:SpinOpt() == "ante", "Double Chance is remembered")
UIp:SetWindsMode("base")
local wwant2 = {
  { name = "tumble win", test = function(st) return st.type == "tumble" end },
  { name = "three tumbles in a row", test = function(st) return st.type == "tumble" and st.total > st.win * 2.5 end },
  { name = "Storm Orbs multiply a base win", test = function(st) return st.type == "orbs" and #st.orbs >= 2 end },
  { name = "free spins from 4 sigils", test = function(st) return st.type == "fs_start" end },
  { name = "free spins retrigger", test = function(st) return st.type == "spin_end" and st.fs and st.add > 0 end },
  { name = "total multiplier x20+", test = function(st) return st.type == "orbs" and st.mult >= 20 and st.mult > st.sum end },
}
local wfound2 = {}
for k = 1, 20000 do
  local res = Wn.Spin(lcg, nil, nil, (k % 3 == 0) and "ante" or "base")
  for w = 1, #wwant2 do
    if not wfound2[w] then
      for j = 1, #res.steps do
        if wwant2[w].test(res.steps[j]) then wfound2[w] = res break end
      end
    end
  end
  local all = true
  for w = 1, #wwant2 do if not wfound2[w] then all = false end end
  if all then break end
end
wwant2[#wwant2 + 1] = { name = "bought free spins" }
wfound2[#wwant2] = Wn.Spin(lcg, nil, nil, "buy")
for w = 1, #wwant2 do
  local res = wfound2[w]
  if res then
    res.game = "winds"
    local gusts, thunder = T.sounds.gust or 0, T.sounds.thunder or 0
    UIp:Play(res, 100, Wn.Payout(res.totalX, 100), 0)
    for _ = 1, 400 do if not UIp.playing then break end run(20) end
    check(not UIp.playing, wwant2[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ", " .. res.mode .. ")")
    local orbSteps, fsSpins = 0, 0
    for k = 1, #res.steps do
      if res.steps[k].type == "orbs" then orbSteps = orbSteps + 1 end
      if res.steps[k].type == "fs_spin" then fsSpins = fsSpins + 1 end
    end
    if orbSteps > 0 then check((T.sounds.thunder or 0) > thunder, "  the orbs struck with thunder (" .. orbSteps .. ")") end
    if fsSpins > 0 then
      check((T.sounds.gust or 0) - gusts >= fsSpins, "  every free spin blew in a new grid (" .. fsSpins .. ")")
      check(UIp.winds.fs == nil and not UIp.winds.spinning and not UIp.winds.big:IsShown(), "  free spins cleaned up")
    end
  else
    print("  --  no spin found for " .. wwant2[w].name)
  end
end
check((T.sounds.tumble or 0) > 0 and (T.sounds.orb_land or 0) > 0, "tumbles and orbs sounded")
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.winds.stage:IsShown(), "switched back to the kettles")
check((wantModes.base or 0) > 0 and (wantModes.heist or 0) > 0 and (wantModes.duel or 0) > 0 and (wantModes.dead or 0) > 0,
  ("Most Wanted played plain and with all three buys (%d / %d / %d / %d)"):format(wantModes.base or 0, wantModes.heist or 0, wantModes.duel or 0, wantModes.dead or 0))
check(treatBuys > 0, "Hallow's Treats free spins bought at the table (" .. treatBuys .. ")")

print("14. Hallow's Treats plays through the machine")
local Tr = player.ns.TreatsEngine
UIp:SetGame("treats")
check(UIp.game == "treats" and UIp.treats.stage:IsShown() and not UIp.window:IsShown() and not UIp.winds.stage:IsShown(), "cabinet switched to Hallow's Treats")
do
  local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
  local a1, a2 = Tr.Spin(stream(77)), Tr.Spin(stream(77))
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps, "Hallow's Treats is deterministic")
  local b1 = Tr.Spin(stream(77), nil, nil, "buy")
  check(b1.bought and b1.steps[3].type == "fs_start" and b1.steps[3].spins == 10, "a buy starts 10 free spins")
  check(player.ns.SpinCost("treats", 100, true, "buy") == 10000 and player.ns.SpinCost("treats", 100, false, "base") == 100, "the buy costs 100x")
  check(Tr.FreeSpinsFor(3) == 10 and Tr.FreeSpinsFor(5) == 15 and Tr.FreeSpinsFor(9) == 30, "3 / 5 / 7+ pumpkins give 10 / 15 / 30 spins")
  -- clusters touch up, down, left or right; diagonals don't count
  local g = {}
  for c = 1, 7 do g[c] = {} for r = 1, 7 do g[c][r] = ((c * 3 + r * 5) % 4) + 4 end end
  for _, p in ipairs({ { 1, 1 }, { 2, 2 }, { 3, 3 }, { 4, 4 }, { 5, 5 } }) do g[p[1]][p[2]] = 1 end
  local diag = false
  for _, cl in ipairs(Tr.Clusters(g, nil)) do if cl.sym == 1 then diag = true end end
  for _, p in ipairs({ { 1, 1 }, { 2, 1 }, { 3, 1 }, { 3, 2 }, { 3, 3 } }) do g[p[1]][p[2]] = 1 end
  local five, multed = false, false
  for _, cl in ipairs(Tr.Clusters(g, nil)) do if cl.sym == 1 and cl.n >= 5 and cl.mult == 0 then five = true end end
  -- candles under a cluster add up and multiply it
  local spots = {}
  for c = 1, 7 do spots[c] = {} end
  spots[1][1], spots[2][1] = 2, 8
  for _, cl in ipairs(Tr.Clusters(g, spots)) do
    if cl.sym == 1 then multed = cl.mult == 10 and math.abs(cl.x - cl.base * 10) < 1e-9 end
  end
  check(not diag and five, "5 touching treats pay, 5 on a diagonal don't")
  check(multed, "a x2 and a x8 candle under a cluster multiply it by x10")
end
local twant = {
  { name = "tumble win", test = function(st) return st.type == "tumble" end },
  { name = "three tumbles in a row", test = function(st) return st.type == "tumble" and st.total > st.win * 2.5 end },
  { name = "a candle multiplies a base win", test = function(st) if st.type ~= "tumble" then return false end for _, cl in ipairs(st.clusters) do if cl.mult > 0 then return true end end end },
  { name = "free spins from 3+ pumpkins", test = function(st) return st.type == "fs_start" end },
  { name = "free spins retrigger", test = function(st) return st.type == "spin_end" and st.fs and st.add > 0 end },
  { name = "candles x16+ in the free spins", test = function(st) if st.type ~= "tumble" then return false end for _, cl in ipairs(st.clusters) do if cl.mult >= 16 then return true end end end },
}
local tfound = {}
for k = 1, 20000 do
  local res = Tr.Spin(lcg)
  for w = 1, #twant do
    if not tfound[w] then
      for j = 1, #res.steps do
        if twant[w].test(res.steps[j]) then tfound[w] = res break end
      end
    end
  end
  local all = true
  for w = 1, #twant do if not tfound[w] then all = false end end
  if all then break end
end
twant[#twant + 1] = { name = "bought free spins" }
tfound[#twant] = Tr.Spin(lcg, nil, nil, "buy")
for w = 1, #twant do
  local res = tfound[w]
  if res then
    res.game = "treats"
    local chomps = T.sounds.chomp or 0
    UIp:Play(res, 100, Tr.Payout(res.totalX, 100), 0)
    for _ = 1, 600 do if not UIp.playing then break end run(20) end
    check(not UIp.playing, twant[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ", " .. res.mode .. ")")
    local tumbles, fsSpins = 0, 0
    for k = 1, #res.steps do
      if res.steps[k].type == "tumble" then tumbles = tumbles + 1 end
      if res.steps[k].type == "fs_spin" then fsSpins = fsSpins + 1 end
    end
    if tumbles > 0 then check((T.sounds.chomp or 0) - chomps >= tumbles, "  every win was eaten (" .. tumbles .. ")") end
    if fsSpins > 0 then
      local lit = 0
      for c = 1, 7 do for r = 1, 7 do if UIp.treats.spots[c][r].v ~= nil then lit = lit + 1 end end end
      check(UIp.treats.fs == nil and not UIp.treats.spinning and not UIp.treats.big:IsShown() and lit == 0, "  free spins cleaned up, the spots cleared")
    end
  else
    print("  --  no spin found for " .. twant[w].name)
  end
end
UIp:ToggleTreatsPaytable()
check(UIp.treats.paytable:IsShown(), "paytable opens")
UIp:ToggleTreatsPaytable()
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.treats.stage:IsShown(), "switched back to the kettles")

print("15. Most Wanted plays through the machine")
local Wa = player.ns.WantedEngine
UIp:SetGame("wanted")
check(UIp.game == "wanted" and UIp.wanted.stage:IsShown() and not UIp.window:IsShown() and not UIp.treats.stage:IsShown(), "cabinet switched to Most Wanted")
do
  local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
  local a1, a2 = Wa.Spin(stream(55)), Wa.Spin(stream(55))
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps, "Most Wanted is deterministic")
  for _, m in ipairs({ "heist", "duel", "dead" }) do
    local b = Wa.Spin(stream(55), nil, nil, m)
    check(b.bought and b.feature == m and b.steps[3].type == "fs_start" and b.steps[3].feature == m, "buying the " .. m .. " starts it")
  end
  check(player.ns.SpinCost("wanted", 100, true, "heist") == 8000 and player.ns.SpinCost("wanted", 100, true, "duel") == 20000
    and player.ns.SpinCost("wanted", 100, true, "dead") == 40000, "the buys cost 80x / 200x / 400x")
  -- a line pays from the left; a wild stands in
  local Bl = 7
  local g = {}
  for c = 1, 5 do g[c] = {} for r = 1, 5 do g[c][r] = ((c * 2 + r * 3) % 4) + 6 end end
  g[1][1], g[2][1], g[3][1], g[4][1], g[5][1] = 1, Wa.WILD, 1, 2, 2
  local wins = Wa.Evaluate(g)
  local three = false
  for _, w in ipairs(wins) do if w.line == 1 and w.sym == 1 and w.n == 3 then three = math.abs(w.x - Wa.Pays[1][1] * Wa.Tune.payScale) < 1e-9 end end
  check(three, "3 blunderbusses (one of them wild) pay on the top line")
  -- a duel symbol in a win fills its reel and multiplies the line
  g[2][1] = Wa.VS
  local w2, _, ex = Wa.Evaluate(g, stream(9))
  local top
  for _, w in ipairs(w2) do if w.line == 1 then top = w end end
  check(#ex >= 1 and ex[1].c == 2 and top and top.mult == ex[1].mult and math.abs(top.x - top.base * ex[1].mult) < 1e-9, "a duel in a win turns its reel wild and multiplies the line (x" .. (ex[1] and ex[1].mult or 0) .. ")")
  -- two duel reels on a line add up
  g[3][1] = Wa.VS
  local w3, _, ex3 = Wa.Evaluate(g, stream(9))
  local top3
  for _, w in ipairs(w3) do if w.line == 1 then top3 = w end end
  check(#ex3 == 2 and top3 and top3.mult == ex3[1].mult + ex3[2].mult, "two duel reels on one line add their multipliers")
end
local wawant = {
  { name = "line win", test = function(st) return st.type == "wins" end },
  { name = "duel reel", test = function(st) return st.type == "expand" end },
  { name = "two duel reels", test = function(st, res) local n = 0 for _, x in ipairs(res.steps) do if x.type == "expand" and not x.fs then n = n + 1 end end return n >= 2 and st.type == "expand" end },
  { name = "a bonus from 3 symbols", test = function(st) return st.type == "spin_end" and st.trigger ~= nil end },
}
local wafound = {}
for k = 1, 20000 do
  local res = Wa.Spin(lcg)
  for w = 1, #wawant do
    if not wafound[w] then
      for j = 1, #res.steps do
        if wawant[w].test(res.steps[j], res) then wafound[w] = res break end
      end
    end
  end
  local all = true
  for w = 1, #wawant do if not wafound[w] then all = false end end
  if all then break end
end
for _, m in ipairs({ "heist", "duel", "dead" }) do
  wawant[#wawant + 1] = { name = "bought " .. m }
  wafound[#wawant] = Wa.Spin(lcg, nil, nil, m)
end
for w = 1, #wawant do
  local res = wafound[w]
  if res then
    res.game = "wanted"
    local shots, cards = T.sounds.whistle or 0, T.sounds.card or 0
    UIp:Play(res, 100, Wa.Payout(res.totalX, 100), 0)
    for _ = 1, 800 do if not UIp.playing then break end run(20) end
    check(not UIp.playing, wawant[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ", " .. res.mode .. (res.feature and (", " .. res.feature) or "") .. ")")
    local duels, collects = 0, 0
    for k = 1, #res.steps do
      if res.steps[k].type == "expand" then duels = duels + 1 end
      if res.steps[k].type == "collect" and #res.steps[k].got > 0 then collects = collects + 1 end
    end
    if duels > 0 then check((T.sounds.whistle or 0) > shots, "  the duels were called out (" .. duels .. ")") end
    if collects > 0 then check((T.sounds.card or 0) > cards, "  the Dead Man's Hand dealt its cards (" .. collects .. " respins)") end
    if res.feature then
      local anyReel = false
      for c = 1, 5 do if UIp.wanted.reelFx[c]:IsShown() then anyReel = true end end
      check(UIp.wanted.fs == nil and UIp.wanted.sticky == nil and not anyReel and not UIp.wanted.spinning, "  the bonus cleaned up")
    end
  else
    print("  --  no spin found for " .. wawant[w].name)
  end
end
UIp:ToggleWantedPaytable()
check(UIp.wanted.paytable:IsShown(), "paytable opens")
UIp:ToggleWantedPaytable()
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.wanted.stage:IsShown(), "switched back to the kettles")

print("ALL TESTS PASSED")
