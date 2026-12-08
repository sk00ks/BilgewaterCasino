-- The spin checker: every spin kept, re-run on the player's PC, tampering caught.
-- node run.js test_verify.lua
local T = dofile("harness.lua")
local check, run = T.check, T.run
local GOLD = 10000

local p = T.newClient("Nib", 1000 * GOLD)
p.fire("PLAYER_LOGIN")
p.env.SlashCmdList.BILGEWATERCASINO("practice")
T.run(1)
p.ns.RequestDeposit(500 * GOLD)
T.run(6, true)
local ns, UI = p.ns, p.ns.UI

print("1. spins on several machines are kept with their proof")
local function spinOn(game, setup)
  UI:SetGame(game)
  if setup then setup() end
  UI.awaiting, UI.playing = false, false
  UI:OnSpinClicked()
  for _ = 1, 60 do
    local s = p.session()
    if s.pending and s.pending.table and s.pending.table.at and not s.pending.acting then UI:BlackjackAct("S") end
    if UI.dice and UI.dice.waitRoll then UI.dice.waitRoll() end
    T.run(0.5)
  end
  T.run(30)
end
spinOn("kettles")
spinOn("roulette", function() UI:RouletteClear() UI:RoulettePick("black") UI:RoulettePick("n17") UI:RoulettePick("d2") end)
spinOn("dice", function() UI:DicePick({ kind = "death", start = 100 }) end)
spinOn("keno")
spinOn("blackjack")
spinOn("faire")
local list = ns.db.spins or {}
check(#list == 6, "6 spins kept (" .. #list .. ")")
local games = {}
for _, r in ipairs(list) do games[#games + 1] = r.game end
check(table.concat(games, ",") == "kettles,roulette,dice,keno,blackjack,faire", "in order: " .. table.concat(games, ","))
local r1 = list[1]
check(r1.seed and r1.secret and r1.commit and r1.n and r1.cost and r1.build == ns.BuildPrint(), "each has the seed, your secret, the commitment, the build")
check(list[2].opt == "black,d2,n17" and list[2].cost == 3 * list[2].bet, "the roulette record keeps its three chips (cost 3 bets)")

print("2. every one checks out when worked out again")
for _, r in ipairs(list) do
  local checks, res = ns.VerifySpin(r)
  local all, labels = true, {}
  for _, c in ipairs(checks) do
    if c.ok ~= true then all = false end
    labels[#labels + 1] = c.label
  end
  check(all and res and #checks >= 4, r.game .. ": " .. #checks .. " checks pass")
  local d = ns.DescribeSpin(r, res)
  check(#d >= 1 and d[1] ~= "", r.game .. " in words: " .. d[1])
end
do
  local checks = ns.VerifySpin(list[2])
  local chained
  for _, c in ipairs(checks) do if c.label:find("chain") then chained = c.ok end end
  check(chained == true, "spin 2's commitment is spin 1's seed: the chain check runs and passes")
end

print("3. tampering is caught")
local function fails(mutate, what)
  local r = ns.DeepCopy(list[#list])
  mutate(r)
  local checks = ns.VerifySpin(r)
  for _, c in ipairs(checks) do if c.ok == false and c.label:find(what) then return true end end
  return false
end
check(fails(function(r) r.seed = r.seed:sub(1, -2) .. (r.seed:sub(-1) == "a" and "b" or "a") end, "locked in"), "a different seed doesn't match the commitment")
check(fails(function(r) r.win = r.win + 1 r.to = r.to + 1 end, "DIFFERENT"), "a different payout doesn't match the re-run")
check(fails(function(r) r.to = r.to + 100 end, "balance"), "a balance that moved by the wrong amount")
do
  local r = ns.DeepCopy(list[#list])
  r.build = "00000000"
  r.win = r.win + 1 r.to = r.to + 1
  local skip
  for _, c in ipairs(ns.VerifySpin(r)) do if c.label:find("Worked out") then skip = c.ok end end
  check(skip == nil, "a spin from another build is skipped, not failed")
end

print("4. the History page's spin checker")
local L = ns.Lobby
L:Show("history", true)
L.histMode.scripts.OnClick(L.histMode)
check(L.histSpins and L.spinRows[1]:IsShown() and not L.histLines[1]:IsShown(), "SPIN CHECKER swaps the log for the spin list")
check(L.spinRows[1].rec == list[#list] and L.spinRows[1].t:GetText():find("Faire Sweets"), "newest first: " .. L.spinRows[1].t:GetText())
L.spinRows[2].check.scripts.OnClick(L.spinRows[2].check)
check(L.verifyPanel:IsShown() and L.verifyPanel.title:GetText():find("Checks out") and L.verifyPanel.body:GetText():find("PASS"), "CHECK opens the proof: every line PASS")
check(not L.verifyPanel.body:GetText():find("FAIL"), "and no FAIL")
check(L.verifyPanel.body:GetText():find("Hand 1:") and L.verifyPanel.body:GetText():find("Dealer:"), "blackjack's proof lists the cards")
L.spinRows[5].check.scripts.OnClick(L.spinRows[5].check)
check(L.verifyPanel.body:GetText():find("chip on Number 17"), "roulette's proof lists every chip")
local bal = p.session().balance
L.verifyPanel.replay.scripts.OnClick(L.verifyPanel.replay)
check(UI.playing and UI.game == "roulette", "REPLAY plays it again on the machine")
check(UI.subtitle:GetText():find("REPLAY"), "marked as a replay")
for _ = 1, 200 do if not UI.playing then break end T.run(1) end
check(not UI.playing and p.session().balance == bal and #ns.db.spins == 6, "and nothing is staked or recorded")

print("4b. the spin check beside the replay")
local rr = L.spinRows[5].rec
local SC = L.spinCheck
check(SC and SC:IsShown() and SC.rec == rr, "REPLAY docks the spin check beside the machine")
check(not L.frame:IsShown(), "the window steps aside so the machine shows")
local facts = SC.facts:GetText()
check(facts:find("Bet") and facts:find("Staked") and facts:find("3x the bet") and facts:find("Your balance"), "it shows the bet, the 3-chip stake and the balance: " .. facts:gsub("\n", " / "))
check(SC.body:GetText():find("PASS") and not SC.body:GetText():find("FAIL"), "and the proof, every line PASS")
check(UI.betLED.value:GetText() == ns.Money(rr.bet) and UI.betLED.cap:GetText():find("STAKED"), "the BET LED shows the record's bet and stake: " .. UI.betLED.cap:GetText())
check(UI.creditLED.cap:GetText():find("BALANCE THEN") and UI.creditLED.value:GetText() == ns.Money(rr.to), "the CREDIT LED shows the balance the spin left: " .. UI.creditLED.value:GetText())
check(UI.subtitle:GetText():find("REPLAY"), "still marked as a replay once it stops")
local page = L.histPage
SC.again.scripts.OnClick(SC.again)
check(UI.playing and UI.replay == rr, "REPLAY AGAIN plays it once more")
for _ = 1, 200 do if not UI.playing then break end T.run(1) end
SC.back.scripts.OnClick(SC.back)
check(not SC:IsShown() and L.frame:IsShown() and L.current == "history" and L.histSpins and L.histPage == page, "BACK TO HISTORY: the same page of the spin checker")
check(UI.replay == nil and UI.creditLED.cap:GetText() == "CREDIT" and UI.creditLED.value:GetText() == ns.Money(p.session().balance), "and the machine is back on your own balance")
-- closed mid-replay (Escape): the replay finishes, then the machine goes back to your table
L.spinRows[2].replay.scripts.OnClick(L.spinRows[2].replay)
check(UI.playing and SC:IsShown(), "a REPLAY from the list opens it too")
SC:Hide() SC.scripts.OnHide(SC)
for _ = 1, 200 do if not UI.playing then break end T.run(1) end
T.run(2)
check(UI.replay == nil and UI.creditLED.value:GetText() == ns.Money(p.session().balance), "closed mid-replay: back on your own balance once it stops")
L:Show("history", true)
L.spinRows[3].scripts.OnMouseUp(L.spinRows[3])
check(L.verifyPanel:IsShown() and L.verifyPanel.rec == L.spinRows[3].rec and L.verifyPanel.body:GetText():find("Your balance"), "clicking a line opens its proof, with the bet and balance")
L.verifyPanel:Hide()

print("4c. wins and losses read apart in History")
check(ns.PayColor(0, 100) == "|cffff5050" and ns.PayColor(40, 100) == "|cffffc040" and ns.PayColor(100, 100) == "|cffd0d0d0" and ns.PayColor(300, 100) == "|cff40e040",
  "nothing paid red, part back amber, stake back grey, a profit green")
local old = "2026-12-05 21:14:00  |cffff5050LOSS|r  Gallywix Kettles: bet 1s, paid 40c (0.40x). Balance 5g -> 4g 99s 40c.  Spin 3 at Bob, seed ab verified."
local t = ns.TintHistoryLine(old)
check(t:find("|cffffc040HIT|r ", 1, true) and t:find("paid |cffffc04040c|r (", 1, true), "an old LOSS that paid something reads HIT: " .. t)
local zero = old:gsub("paid 40c", "paid 0c")
t = ns.TintHistoryLine(zero)
check(t:find("|cffff5050LOSS|r", 1, true) and t:find("paid |cffff50500c|r", 1, true), "one that paid nothing stays a red LOSS")
local win = old:gsub("|cffff5050LOSS|r", "|cff40e040WIN|r "):gsub("paid 40c", "paid 3s")
check(ns.TintHistoryLine(win):find("paid |cff40e0403s|r", 1, true), "a win's payout is green")
check(ns.TintHistoryLine("2026-12-05 21:14:00  Deposited 5g.") == "2026-12-05 21:14:00  Deposited 5g.", "other lines are left alone")
local fresh
for i = #ns.db.history, 1, -1 do if ns.db.history[i]:find(": bet ", 1, true) then fresh = ns.db.history[i] break end end
check(fresh and fresh:find("paid |c", 1, true) and ns.TintHistoryLine(fresh) == fresh, "new lines are written coloured: " .. tostring(fresh))

print("4d. what a spin costs, on the BET LED")
UI:SetGame("roulette")
UI:RouletteClear() UI:RoulettePick("black") UI:RoulettePick("n17") UI:RoulettePick("d2")
UI:Refresh()
check(UI.betLED.cap:GetText():find("x3 = ") and UI.betLED.cap:GetText():find("A SPIN"), "three chips: " .. UI.betLED.cap:GetText())
UI:RouletteClear() UI:RoulettePick("black")
UI:Refresh()
check(UI.betLED.cap:GetText() == "BET", "one chip: just BET")
UI:SetGame("arena")
ns.db.arenaMode = "hunt"
UI:Refresh()
check(UI.betLED.cap:GetText():find("x3 = "), "Gurubashi Bonus Hunt: " .. UI.betLED.cap:GetText())
ns.db.arenaMode = "base"
UI:Refresh()
check(UI.betLED.cap:GetText() == "BET", "and a plain spin: just BET")
L.histMode.scripts.OnClick(L.histMode)
check(not L.histSpins and L.histLines[1]:IsShown(), "BACK TO LOG")

print("5. /bilgewater verify")
local before = #p.out
p.env.SlashCmdList.BILGEWATERCASINO("verify 2")
local said = table.concat(p.out, "\n", before + 1)
check(said:find("Undermine Blackjack") and said:find("PASS") and not said:find("FAIL"), "checks the 2nd latest spin in chat")

print("6. Is it safe?")
p.env.SlashCmdList.BILGEWATERCASINO("safe")
check(L.current == "trust" and L.pages.trust:IsShown(), "/bilgewater safe opens the Is it safe? page")
check(L.trustStats:GetText():find("Practice table") and L.trustStats:GetText():find("6 spins: ") and L.trustStats:GetText():find("all check out"),
  "it re-checks every kept spin: " .. L.trustStats:GetText())
check(L.trustVer:GetText():find(ns.BuildPrint()), "and shows this build's fingerprint")
-- opening the page reads each spin's last verdict; unchecked ones are counted, not run
for i = 4, 6 do ns.db.spins[i].chk = nil end
local ran = 0
local realVerify = ns.VerifySpin
ns.VerifySpin = function(...) ran = ran + 1 return realVerify(...) end
L:RefreshTrust()
check(ran == 0, "opening the page doesn't re-run any spin (" .. ran .. " run)")
check(L.trustStats:GetText():find("3 spins not checked yet", 1, true) and L.trustNew.text:GetText() == "CHECK NEW (3)",
  "it counts the 3 unchecked spins and prompts CHECK NEW: " .. L.trustStats:GetText())
L.trustNew.scripts.OnClick(L.trustNew)
T.run(1)
check(ran == 3, "CHECK NEW works out only those 3 (" .. ran .. ")")
check(L.trustStats:GetText():find("all check out") and not L.trustStats:GetText():find("not checked"), "then all check out: " .. L.trustStats:GetText())
ns.db.spins[3].win = ns.db.spins[3].win + 5
ns.db.spins[3].to = ns.db.spins[3].to + 5
ran = 0
L.trustAgain.scripts.OnClick(L.trustAgain)
T.run(1)
ns.VerifySpin = realVerify
check(ran == 6, "CHECK ALL AGAIN works out every spin (" .. ran .. ")")
check(L.trustStats:GetText():find("1 did NOT check out"), "a doctored record shows up as a failure")
ns.db.spins[3].win = ns.db.spins[3].win - 5
ns.db.spins[3].to = ns.db.spins[3].to - 5
ns.VerifySpin(ns.db.spins[3])

-- a second sitting at the same table starts again at spin 1: the seed chain check must
-- only look back within that sitting (it used to match spin 5 against another day's 4)
do
  local before = #ns.db.spins
  local copy = {}
  for i = 1, before do copy[i] = ns.DeepCopy(ns.db.spins[i]) copy[i].chk = nil end
  for i = 1, before do ns.db.spins[#ns.db.spins + 1] = copy[i] end
  local bad = 0
  for _, r in ipairs(ns.db.spins) do
    for _, c in ipairs((ns.VerifySpin(r))) do if c.ok == false then bad = bad + 1 end end
  end
  check(bad == 0, "two sittings at the same table both check out (" .. bad .. " failed checks)")
  local chained = 0
  for _, r in ipairs(ns.db.spins) do
    for _, c in ipairs((ns.VerifySpin(r))) do if c.label:find("chain") and c.ok then chained = chained + 1 end end
  end
  check(chained == 2 * (before - 1), "and the chain check still runs inside each sitting (" .. chained .. ")")
  for _ = 1, before do table.remove(ns.db.spins) end
end
check(L.tabs.trust and L.tabs.settings, "Is it safe? sits in the menu under Settings")
local bottom = 14 + 2 * 24 + #L.nav * 28
check(bottom <= 600 - 60 - 10, "and all " .. #L.nav .. " menu entries fit in the sidebar (" .. bottom .. " of 530 px)")

print("ALL VERIFY TESTS PASSED")
