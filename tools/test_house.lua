-- A house with several players: limits, mail, reconnects, discovery, menus.
-- node run.js test_house.lua
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run
local GOLD = 10000

local house = T.newClient("Hobart", 2000 * GOLD)
local a = T.newClient("Sassy", 500 * GOLD)
local b = T.newClient("Rook", 500 * GOLD)
local c = T.newClient("Pip", 500 * GOLD)
for _, x in ipairs(T.list) do x.guild = true x.fire("PLAYER_LOGIN") end
local H = house.house()
local HN = house.ns
H.autoSeat = true
H.seats = 2

local function seat(p)
  p.env.SlashCmdList.BILGEWATERCASINO("play Hobart")
  pump()
end
local function deposit(p, gold)
  T.trade(p, house)
  p.ns.RequestDeposit(gold * GOLD)
  T.completeTrade()
end
-- The house can always pay: its gold covers every balance plus the top win of
-- every spin in flight.
local function solvent()
  local need = HN.HouseOwed(H)
  for _, acct in pairs(H.accounts) do
    if acct.pending then need = need + HN.Game(acct.pending.game).MAX_WIN_X * acct.pending.bet end
  end
  return house.money >= need, need
end

print("1. two players seated, a third turned away")
seat(a) seat(b)
check(a.session().seated and b.session().seated, "both seated without a popup (auto-seat on)")
check(#house.popups == 0, "no popups needed")
seat(c)
check(not c.session(), "third player refused: table full")
check(c.out[#c.out]:find("full"), "and told why")

print("2. deposits are the players' gold, not the house's")
deposit(a, 100) deposit(b, 100)
check(HN.HouseOwed(H) == 200 * GOLD, "house owes 200g")
check(HN.HouseRiskable(H) == 2000 * GOLD, "bankroll is still the house's own 2000g")
local share = math.floor(2000 * GOLD / (4999 * 2))
check(a.session().maxBet == share and b.session().maxBet == share, "each seat gets an equal share: max bet " .. HN.Money(share, true))

print("3. bankroll limit")
H.bankroll = 100 * GOLD
house.fire("PLAYER_MONEY") -- limits are re-sent when anything changes
pump()
local limited = math.floor(100 * GOLD / (4999 * 2))
check(a.session().maxBet == limited and b.session().maxBet == limited, "limit of 100g shrinks max bets to " .. HN.Money(limited, true))
H.bankroll = 0
house.fire("PLAYER_MONEY")
pump()

print("4. interleaved spins stay solvent and in sync")
-- the biggest stake this seat may place on a game right now
local function bestBet(p, game)
  local list = p.ns.AllowedBets(p.session(), game or "kettles")
  return list[#list]
end
for i = 1, 120 do
  for _, p in ipairs({ a, b }) do
    local game = (i % 3 == 0 and "wolves") or (i % 3 == 1 and "kettles") or "murlocs"
    local bet = bestBet(p, game)
    if bet then
      assert(p.ns.Spin(bet, game), "spin refused")
      -- deliver only the SPIN to the house so both spins are in flight together
      T.deliverOne(house)
    end
  end
  local ok, need = solvent()
  assert(ok, "house can't cover worst case: has " .. house.money .. " needs " .. need)
  pump()
  for _, p in ipairs({ a, b }) do
    local s, acct = p.session(), house.acct(p)
    assert(s.balance == acct.balance and s.nonce == acct.nonce, "ledger mismatch for " .. p.short .. " at round " .. i)
    assert(not s.mismatch, "mismatch flagged")
  end
end
check(true, "240 interleaved spins, worst case always covered, ledgers identical")
check(a.session().verified and b.session().verified, "every seed verified")

print("5. a big bettor can't lock the others out")
do
  local s = a.session()
  s.maxBet, s.risk = 10 ^ 9, 10 ^ 9
  local before = house.acct(a).nonce
  local top = HN.GameBets("kettles", 1)
  a.ns.Spin(top[#top], "kettles")
  pump()
  check(house.acct(a).nonce == before, "house refused a bet above the seat's share")
end

print("5b. the house's own max bet")
do
  local s = b.session()
  local _, autoMax = b.ns.AllowedBets(s, "wolves")
  check((s.cap or 0) == 0 and autoMax > 1000, "automatic to start: Spirit Wolves max " .. HN.Money(autoMax, true) .. " from the bankroll")
  H.maxBetCap = 1000
  HN.HouseLimitsChanged(H)
  pump()
  local _, capped = b.ns.AllowedBets(s, "wolves")
  check(s.cap == 1000 and capped == 1000, "a 10s max bet reaches the seated players")
  check(not b.ns.Spin(2000, "wolves"), "their client won't send 20s")
  local before = house.acct(b).nonce
  -- a spoofed client ignores the cap and the max bet the house told it; the house still refuses
  s.cap, s.maxBet, s.risk = 0, 10 ^ 9, 10 ^ 9
  check(b.ns.Spin(2000, "wolves"), "a spoofed client sends 20s anyway")
  pump()
  check(house.acct(b).nonce == before and s.cap == 1000, "house refuses it and repeats its max bet")
  check(b.ns.Spin(1000, "wolves"), "10s is fine") pump()
  check(house.acct(b).nonce == before + 1, "and the house takes it")
  H.maxBetCap = 0
  HN.HouseLimitsChanged(H)
  pump()
  check(s.cap == 0, "back to automatic")
end

print("6. leaving keeps the account; the other seat's limit grows")
local aBal = a.session().balance
local bMaxBefore = b.session().maxBet
a.ns.EndSession()
pump()
check(not a.session() and not house.acct(a).seated and house.acct(a).balance == aBal, "Sassy stood up with " .. HN.Money(aBal, true) .. " still on the books")
check(b.session().maxBet > bMaxBefore, "Rook's max bet grew with one seat free")
seat(c)
check(c.session() and c.session().seated, "Pip got the free seat")
c.ns.EndSession() pump()
seat(a)
local sa = a.session()
check(sa.seated and sa.balance == aBal and sa.nonce == house.acct(a).nonce, "Sassy came back to the same balance and spin count")

print("7. deposit and cash out by mail (the old mail path, switched back on for this test)")
a.ns.TABLE_MAIL, house.ns.TABLE_MAIL = true, true
local depMail = 25 * GOLD
house.mail[#house.mail + 1] = { sender = "Stranger", subject = "Happy birthday", money = 5 * GOLD } -- not ours, never touched
a.fire("MAIL_SHOW")
a.ns.MailDeposit(depMail)
pump()
check(#house.mail == 2 and house.acct(a).mailExpected == depMail, "deposit mailed; house knows it's coming")
check(sa.balance == aBal, "not credited until the house collects it")
house.fire("MAIL_SHOW")
run(3, true)
check(house.acct(a).balance == aBal + depMail and sa.balance == aBal + depMail, "house collected it automatically; both ledgers +25g")
check(#house.mail == 1 and house.mail[1].money == 5 * GOLD, "the birthday gold was left alone")
local owedA = sa.balance
a.ns.RequestCashout("mail")
pump()
check(house.acct(a).cashRequest and house.acct(a).cashRequest.mode == "mail", "house sees a mail cash-out request")
check(house.popups[#house.popups].which == "BILGEWATERCASINO_CASHOUT_MAIL", "with a popup")
local houseGold = house.money
HN.MailPayout(a.name)
pump()
check(house.money == houseGold - owedA - 30, "house mailed " .. HN.Money(owedA, true) .. " (+30c postage)")
check(sa.balance == 0 and house.acct(a).balance == 0 and not house.acct(a).cashRequest, "both ledgers zeroed")
check(a.mail[#a.mail].money == owedA and a.mail[#a.mail].subject == HN.MAIL_PAYOUT, "the gold is in Sassy's mailbox")
a.ns.TABLE_MAIL, house.ns.TABLE_MAIL = false, false
deposit(a, 50)
sa = a.session()

print("8. reconnects: reload mid-session, and a lost reveal")
-- a reload: the session survives in saved variables, seat is re-established
sa.seated, sa.pending = nil, nil
a.ns.Resume()
pump()
check(sa.seated and sa.balance == house.acct(a).balance, "rejoined after a reload with the same ledger")
-- the reveal is lost in transit: the house holds the spin open
local bet = bestBet(a)
a.ns.Spin(bet, "kettles")
T.deliverOne(house)            -- SPIN reaches the house
T.deliverOne(a)                -- SEED reaches the player, who computes and sends REV
house.queue = {}               -- ...which never arrives
check(house.acct(a).pending ~= nil and sa.nonce == house.acct(a).nonce + 1, "house is stuck waiting for the reveal")
sa.seated = nil
a.ns.Resume()                  -- reconnect hands the last reveal over
pump()
check(not house.acct(a).pending and sa.balance == house.acct(a).balance and sa.nonce == house.acct(a).nonce,
  "spin finished on reconnect, ledgers match")
-- the SEED is lost (the house can't tell that from a player hiding a loss, so no refund):
-- on reconnect the house sends the seed again and the spin plays out
a.ns.Spin(bet, "kettles")
T.deliverOne(house)
a.queue = {}                   -- SEED lost
sa.seated = nil
a.ns.Resume()
pump()
check(not house.acct(a).pending and not sa.pending and sa.balance == house.acct(a).balance and sa.nonce == house.acct(a).nonce,
  "a spin whose seed was lost is finished on reconnect, ledgers match")
-- the same, across a reload (the reload keeps the spin's reveal for the rejoin)
a.ns.Spin(bet, "kettles")
T.deliverOne(house)
a.queue = {}
sa.lastReveal = { n = sa.pending.n, e = sa.pending.secret } -- what ADDON_LOADED does
sa.pending, sa.seated = nil, nil
a.ns.Resume()
pump()
check(not house.acct(a).pending and sa.balance == house.acct(a).balance and sa.nonce == house.acct(a).nonce,
  "and after a reload, ledgers match")
local s2 = a.session()
assert(a.ns.Spin(bestBet(a), "kettles")) pump()
check(s2.verified and s2.balance == house.acct(a).balance, "seed chain still verifies afterwards")

print("9. a player who goes offline loses the seat, not the gold")
b.offline = true
house.ns.Send(b.name, "LIM", 1) -- any whisper bounces
run(1, true)
check(not house.acct(b).seated and house.acct(b).balance > 0, "Rook's seat freed, balance kept")
b.offline = false

print("10. finding houses in guild and group")
house.ns.SetHouseOpen(true)
c.ns.FindHosts()
pump()
check(c.ns.hostsFound[house.name] and c.ns.hostsFound[house.name].free >= 1, "Pip found Hobart's house with a free seat")
house.ns.SetHouseOpen(false)
check(not house.acct(a).seated, "closing the house stands everyone up")
check(house.acct(a).balance > 0, "balances stay on the books")
seat(c)
check(not c.session(), "a closed house seats nobody")

print("11. the casino menu")
local found = a.ns.MatchGames("wolf")
check(#found == 2 and found[1].id == "wolves" and found[2].id == "worgen", "search 'wolf' finds Spirit Wolves and Gilneas Moonrage")
local jp = a.ns.MatchGames("jackpot")
local jpIds = {}
for _, g in ipairs(jp) do jpIds[g.id] = true end
check(#jp == 4 and jpIds.kettles and jpIds.boars and jpIds.onyxia and jpIds.lunar, "search 'jackpot' finds the Kettles, Blood Hoard, Onyxia's Hoard and Lunar Fortunes")
check(#a.ns.MatchGames("quilboar") == 1 and a.ns.MatchGames("piggy")[1].id == "boars", "search 'quilboar' / 'piggy' finds Blood Hoard")
check(#a.ns.MatchGames("") == #a.ns.GAME_ORDER, "empty search lists every game")
local bb, allBuy = a.ns.MatchGames("bonus buy"), true
for _, g in ipairs(bb) do if not g.buy then allBuy = false end end
check(#bb >= 6 and allBuy, "multi-word search (games with a bonus buy)")
local storm = a.ns.MatchGames("lightning")
check(#storm == 1 and storm[1].id == "winds", "search 'lightning' finds Four Winds")
local candy = a.ns.MatchGames("pumpkin")
check(#candy == 1 and candy[1].id == "treats", "search 'pumpkin' finds Hallow's Treats")
local outlaw = a.ns.MatchGames("defias")
check(#outlaw == 1 and outlaw[1].id == "wanted", "search 'defias' finds Most Wanted")
local fish = a.ns.MatchGames("murloc")
check(#fish == 1 and fish[1].id == "murlocs", "search 'murloc' finds Rainbow Catch")
local fishing = {}
for _, g in ipairs(a.ns.MatchGames("fishing")) do fishing[g.id] = true end
check(fishing.murlocs and fishing.bass, "search 'fishing' finds Rainbow Catch and the bass game")
check(#a.ns.MatchGames("zeppelin") == 0, "no match, no cards")
for _, page in ipairs({ "games", "table", "house", "history", "settings" }) do
  house.ns.Lobby:Show(page, true)
  a.ns.Lobby:Show(page, true)
  c.ns.Lobby:Show(page, true)
end
check(true, "every menu page draws for a house, a seated player and a stranger")
run(120) -- let the spin animations finish (cards ignore clicks mid-spin)
a.ns.Lobby:Show("games", true)
a.ns.Lobby.cards[1].scripts.OnClick(a.ns.Lobby.cards[2])
check(a.ns.UI.game == "wolves", "clicking a game card puts it on the cabinet")
house.fire("MAIL_SHOW")
house.ns.Lobby:RefreshMail()
check(true, "mailbox panel draws")

print("12. the max payout is shown wherever the max bet is")
local function plain(s) return (s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
check(HN.ShortGold(123456 * GOLD + 55) == "123,456g" and HN.ShortGold(250) == "2s 50c", "short gold: 123,456g / 2s 50c")
local top, tg, tb = HN.HouseTopPayout(1000, 0)
check(tg and top == tb * HN.Game(tg).MAX_WIN_X, "top payout = that game's max bet x its top win")
local _, _, cb = HN.HouseTopPayout(1000, 50)
check(cb <= 50, "a house cap lowers the bet behind the top payout")
house.ns.Lobby:Show("settings", true)
local note = plain(house.ns.Lobby.capNote:GetText())
check(note:find("pays at most %d"), "settings: " .. note)
house.ns.Lobby:Show("house", true)
local money = plain(house.ns.Lobby.money:GetText())
check(money:find("Biggest payout"), "house page: " .. money:match("Biggest max bet.*"))
local playable = plain(house.ns.Lobby.moneyWarn:GetText())
check(playable:find("games playable"), "house page says which games are playable: " .. playable)
house.ns.SetHouseOpen(true)
c.ns.FindHosts()
pump()
c.ns.Lobby:Show("table", true)
local row
for _, r in ipairs(c.ns.Lobby.hostRows) do if r.host == house.name then row = r end end
check(row and plain(row.info:GetText()):find("pays up to"), "host list: " .. (row and plain(row.info:GetText()) or "no row"))
seat(a)
a.ns.UI:SetGame("faire")
a.ns.Lobby:Show("table", true)
local info = plain(a.ns.Lobby.atInfo:GetText())
check(info:find("top win 25000x, pays up to"), "seat panel names the machine's top win: " .. info:match("Max bet[^\n]*"))
a.ns.UI:Refresh()
check(plain(a.ns.UI.depositHint:GetText()):find("top win pays up to"), "the machine says it too: " .. plain(a.ns.UI.depositHint:GetText()))

print("ALL HOUSE TESTS PASSED")
