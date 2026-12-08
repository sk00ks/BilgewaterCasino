-- The player's own protections: deposit warnings, auto cash-out, and
-- character IDs that catch a host who deleted and remade their character.
-- node run.js test_protect.lua
local T = dofile("harness.lua")
local check, pump = T.check, T.pump
local GOLD = 10000

local house = T.newClient("Hobart", 3000 * GOLD)
local a = T.newClient("Sassy", 1000 * GOLD)
for _, x in ipairs(T.list) do x.guild = true x.fire("PLAYER_LOGIN") end
local H = house.house()
H.autoSeat = true
local HOST = house.ns.Me()
local function said(c, pat) return table.concat(c.out, "\n"):find(pat) ~= nil end
local function count(c, pat)
  local n = 0
  for _, line in ipairs(c.out) do if line:find(pat) then n = n + 1 end end
  return n
end

print("1. sitting down: the host's character ID is read from the game")
a.env.SlashCmdList.GALLYWIXKETTLES("play Hobart")
pump()
a.target = house
a.fire("PLAYER_TARGET_CHANGED")
check(a.db().pins[HOST].guid == "Player-1-Hobart", "host's character ID pinned when targeted")
check(a.db().hostStats[HOST] and a.db().hostStats[HOST].first, "host record started on sitting down")

print("2. deposit warnings (a warning, never a block)")
check(a.ns.DepositWarning(50 * GOLD) == nil, "50g at a new host: under the 100g new-host level, no warning")
local w = a.ns.DepositWarning(150 * GOLD)
check(w and w:find("hasn't paid you out"), "150g at a host who hasn't paid out yet: warned")
local got
a.ns.ConfirmDeposit(150 * GOLD, function(c) got = c end)
check(got == nil and a.popups[#a.popups].which == "GALLYWIXKETTLES_DEPOSIT_WARN", "the deposit buttons ask first")
a.env.StaticPopupDialogs.GALLYWIXKETTLES_DEPOSIT_WARN.OnAccept(nil, { copper = 150 * GOLD, fn = function(c) got = c end })
check(got == 150 * GOLD, "and Deposit goes ahead")
got = nil
a.ns.ConfirmDeposit(20 * GOLD, function(c) got = c end)
check(got == 20 * GOLD, "nothing to warn about: straight through")

T.trade(a, house)
a.ns.RequestDeposit(80 * GOLD)
T.completeTrade()
pump()
a.ns.RequestCashout("trade")
pump()
T.trade(house, a)
house.ns.HousePayout(a.ns.Me(), house.acct(a).balance)
T.completeTrade()
pump()
local st = a.db().hostStats[HOST]
check(st.deposited == 80 * GOLD and st.payouts == 1 and st.paid == 80 * GOLD, "the host record counts the deposit and the payout")
check((a.ns.DepositWarning(150 * GOLD) or ""):find("only met recently"), "paid out once but met today: still the new-host level")
st.first = os.time() - 4 * 86400
check(a.ns.DepositWarning(150 * GOLD) == nil, "a host who has paid out, known 4 days: 150g is fine")
check((a.ns.DepositWarning(600 * GOLD) or ""):find("You'd have"), "600g passes the 500g level")
a.db().protect.warnAt = 0
check(a.ns.DepositWarning(600 * GOLD) == nil, "a level of 0 turns that warning off")
a.session().hostShort = true
check((a.ns.DepositWarning(10 * GOLD) or ""):find("less gold than they owe"), "a host that's short always warns")
a.session().hostShort = nil

print("3. auto cash-out")
T.trade(a, house)
a.ns.RequestDeposit(100 * GOLD)
T.completeTrade()
pump()
a.db().protect.autoCashout = 1 -- 1 copper: any balance reaches it
for _ = 1, 3 do
  local list = a.ns.AllowedBets(a.session(), "kettles")
  assert(a.ns.Spin(list[1], "kettles"), "spin refused")
  pump()
end
check(a.session().autoCashed and said(a, "Auto cash%-out"), "balance reached: auto cash-out")
check(house.acct(a).cashRequest and house.acct(a).cashRequest.mode == "trade", "the host got a payout request (by trade: table mail is off)")
check(count(a, "Auto cash%-out") == 1, "asked once, not on every spin")

print("4. the host deletes and remakes their character")
house.guid = "Player-1-HobartRemade"
a.fire("PLAYER_TARGET_CHANGED")
local pin = a.db().pins[HOST]
check(pin.guid == "Player-1-HobartRemade" and pin.guidChanges[1].old == "Player-1-Hobart", "new character ID noticed, old one on record")
check(said(a, "different character"), "player told in chat")
check(a.db().hostStats[HOST .. "#Player-1-Hobart"] and a.db().hostStats[HOST].payouts == 0, "old history set aside; the new character starts with none")
check((a.ns.DepositWarning(10 * GOLD) or ""):find("remade character"), "deposits warn about it")

print("5. strangers' IDs aren't collected")
local r = T.newClient("Rando", 10 * GOLD)
r.fire("PLAYER_LOGIN")
a.target = r
a.fire("PLAYER_TARGET_CHANGED")
check(not a.db().pins["Rando-Realm"], "only people you've dealt with are tracked")

print("ALL PROTECTION TESTS PASSED")
