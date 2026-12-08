-- House stats: what the house took in, paid out and won, counted from its own ledger
-- entries as they're written; the MY HOUSE tab of the Stats page.  node run.js test_housestats.lua
local T = dofile("harness.lua")
local check, pump = T.check, T.pump
local GOLD = 10000

local host = T.newClient("Grizzle", 1000 * GOLD)
local a = T.newClient("Pitboss", 300 * GOLD)
local b = T.newClient("Nib", 300 * GOLD)
for _, x in ipairs(T.list) do x.guild = true x.fire("PLAYER_LOGIN") end
local HN, H = host.ns, host.house()
H.autoSeat = true

print("1. a house from before these stats: started from the accounts on its books")
H.accounts["Old Timer"] = { name = "Old Timer", balance = 0, nonce = 4, levels = {}, spins = 4, wagered = 400, won = 300,
  deposited = 1000, withdrawn = 900, created = 500 }
H.stats = nil
local hs = HN.HouseStats()
check(hs.n == 4 and hs.wager == 400 and hs.paid == 300 and hs.cin == 1000 and hs.cout == 900, "seeded: 4 spins, 400 in bets, 300 paid, 1000 in, 900 out")
check(hs.unsplit == 4 and hs.since == 500 and hs.players["Old Timer"], "seeded spins aren't split by game; counting since the oldest account")
H.accounts["Old Timer"] = nil
HN.ResetHouseStats()
hs = HN.HouseStats()
check(hs.n == 0 and hs.cin == 0 and next(hs.players) == nil, "RESET starts at zero and seeds nothing")

print("2. agreed deposits and spins")
local function seatAndDeposit(p, gold)
  T.trade(p, host)
  p.env.SlashCmdList.BILGEWATERCASINO("play Grizzle")
  pump()
  p.ns.RequestDeposit(gold * GOLD)
  pump()
  T.completeTrade()
end
seatAndDeposit(a, 20) seatAndDeposit(b, 10)
check(hs.cin == 30 * GOLD, "cashed in 30g (" .. HN.Money(hs.cin) .. ")")
check(hs.players[a.name].cin == 20 * GOLD and hs.players[b.name].cin == 10 * GOLD, "per player: 20g and 10g")

local spins = 0
for i = 1, 30 do
  for _, p in ipairs({ a, b }) do
    local game = i % 2 == 0 and "kettles" or "wolves"
    local list = p.ns.AllowedBets(p.session(), game)
    if list and list[1] and p.session().balance >= list[1] then
      assert(p.ns.Spin(list[1], game), "spin refused")
      pump()
      spins = spins + 1
    end
  end
end
local wager, paid = 0, 0
for _, p in ipairs({ a, b }) do
  local acct = host.acct(p)
  wager, paid = wager + acct.wagered, paid + acct.won
end
check(spins > 20 and hs.n == spins, spins .. " spins counted once each")
check(hs.wager == wager and hs.paid == paid, "wagered and paid match the accounts exactly")
local gw, gp, gn = 0, 0, 0
for _, g in pairs(hs.games) do gw, gp, gn = gw + g.wager, gp + g.paid, gn + g.n end
check(gn == spins and gw == wager and gp == paid, "per game adds up to the totals")
check(hs.games.kettles and hs.games.wolves, "both games listed")
local today = HN.HouseStatDays(hs, 0)
check(today.n == spins and today.cin == 30 * GOLD, "today's totals hold today's spins and deposits")

print("3. an agreed payout; a private trade isn't counted")
local bal = host.acct(a).balance
T.trade(a, host)
HN.HousePayout(a.name, bal)
pump()
T.completeTrade()
check(hs.cout == bal and hs.players[a.name].cout == bal, "cashed out " .. HN.Money(bal))
a.env.InitiateTrade()
a.env.SetTradeMoney(1 * GOLD)
T.completeTrade()
check(hs.cin == 30 * GOLD, "a private 1g trade isn't cashed in")

print("4. the books balance: in - out - house net = what players hold")
local owed = HN.HouseOwed(H)
check(hs.cin - hs.cout - (hs.wager - hs.paid) == owed, "30g in - out - net = " .. HN.Money(owed) .. " owed")

print("5. a hand-booked deposit counts; the practice table doesn't")
HN.HouseRecordReceived(b.name, 5000)
T.pump()
b.ns.SettleAnswer(host.name, true)
T.pump()
check(hs.cin == 30 * GOLD + 5000, "hand-booked 50s counted")
local before = hs.n
local pr = T.newClient("Solo", 100 * GOLD)
pr.fire("PLAYER_LOGIN")
pr.env.SlashCmdList.BILGEWATERCASINO("practice")
T.run(1)
pr.ns.RequestDeposit(10 * GOLD)
T.run(6, true)
local UI = pr.ns.UI
UI:SetGame("kettles")
UI.awaiting, UI.playing = false, false
UI:OnSpinClicked()
T.run(30)
check(pr.ns.db.house.stats == nil or pr.ns.db.house.stats.n == 0, "practice spins never reach house stats")
check(hs.n == before, "and the real house's count is unchanged")

print("6. the MY HOUSE tab")
host.env.SlashCmdList.BILGEWATERCASINO("stats house")
local L = HN.Lobby
check(L.current == "hstats" and L.pages.hstats:IsShown(), "/bilgewater stats house opens it")
check(L.hsTiles[1].value:GetText():find(tostring(spins), 1, true), "SPINS HOSTED: " .. L.hsTiles[1].value:GetText())
check(L.hsTiles[2].value:GetText():find(HN.Money(hs.cin), 1, true), "CASHED IN: " .. L.hsTiles[2].value:GetText())
check(L.hsTiles[5].value:GetText():find("%%"), "PAID BACK is a percentage")
check(L.hsLine:GetText():find("Books balance", 1, true), "the books check passes on screen")
local shown = 0
for _, r in ipairs(L.hsRows) do if r:IsShown() then shown = shown + 1 end end
check(shown == 2, "BY GAME: one row per game (" .. shown .. ")")
L.hsByPlayer.scripts.OnClick(L.hsByPlayer)
shown = 0
for _, r in ipairs(L.hsRows) do if r:IsShown() then shown = shown + 1 end end
check(shown == 2 and L.hsHeads[5]:GetText():find("CASHED IN", 1, true), "BY PLAYER: one row per player")
L.hsReal.scripts.OnClick(L.hsReal)
check(L.current == "stats" and L.statSide == "real", "REAL GOLD goes back to your own totals")
L.statHouse.scripts.OnClick(L.statHouse)
check(L.current == "hstats", "MY HOUSE comes back")
print("HOUSE STATS TESTS PASSED")
