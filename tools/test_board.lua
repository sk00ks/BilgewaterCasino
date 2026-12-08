-- The debt board: a cash-out goes public at once, backed by the host's own
-- signature; forged claims are rejected; paying clears it; and a player who
-- replays an old claim after being paid is answered with their own signature.
-- node run.js test_board.lua
local T = dofile("harness.lua")
local check, run = T.check, T.run
-- signature checks wait out the UI's busy moments (F.WhenQuiet), so let timers run too
local function pump() T.pump() T.run(0.5, true) end
local GOLD = 10000

local house = T.newClient("Hobart", 3000 * GOLD)
local a = T.newClient("Sassy", 500 * GOLD)
local w = T.newClient("Wit", 10 * GOLD)
a.house().open, w.house().open = false, false
house.house().autoSeat = true
for _, x in ipairs(T.list) do x.fire("PLAYER_LOGIN") end
run(10)
local function meet(list)
  for _, x in ipairs(list) do for _, y in ipairs(list) do if x ~= y then x.ns.Net.AddPeer(y.name, "test") end end end
end
meet(T.list)
local HOST, ME = house.name, a.name
local function said(c, pat) return table.concat(c.out, "\n"):find(pat) ~= nil end

print("0. Wit has seen the host's own open-house record (so holds the host's key)")
house.ns.SetHouseOpen(true)
run(10)
check(w.db().pins[HOST] and not w.db().pins[HOST].relayed, "Wit holds the host's key, from the host itself")

print("1. a cash-out goes unpaid")
a.env.SlashCmdList.BILGEWATERCASINO("play Hobart")
pump()
T.trade(a, house)
a.ns.RequestDeposit(100 * GOLD)
T.completeTrade()
pump()
for _ = 1, 3 do
  local list = a.ns.AllowedBets(a.session(), "kettles")
  assert(a.ns.Spin(list[1], "kettles"), "spin refused")
  pump()
end
a.ns.RequestCashout("trade")
pump()
local c = a.db().myClaims[HOST]
check(c and c.bal == a.session().balance and c.bal > 0 and c.asked, "the player keeps the host's signed balance and when they asked")
run(10)
local wc0 = w.db().board.claims[ME .. "/" .. HOST]
check(wc0 and w.ns.Board.Status(wc0) == "unpaid", "the cash-out is on Wit's board at once, unpaid")
check(w.ns.Board.Describe(wc0):find("^unpaid %d+ min$") ~= nil, "it says how long: " .. w.ns.Board.Describe(wc0))
c.asked = os.time() - 4 * 86400 -- (as if asked four days ago)
a.ns.Board.CheckMyClaims()
check(c.pubAt and true, "republished")
c.pubAt = 0
a.ns.Board.CheckMyClaims()
run(10)
wc0 = w.db().board.claims[ME .. "/" .. HOST]
check(w.ns.Board.Describe(wc0) == "unpaid 4 days", "four days on: " .. w.ns.Board.Describe(wc0))
local sum = w.ns.Board.ForHost(HOST)
check(sum.owed == c.bal and sum.players == 1 and sum.days >= 4, "Wit sees it: owed " .. sum.owed .. " to " .. sum.players .. " player, " .. sum.days .. " days")
check(said(house, "says you owe them"), "the host is told what to do")
local before = {}
for k, v in pairs(c) do before[k] = v end
if c.req then before.req = { id = c.req.id, amount = c.req.amount, t = c.req.t, ack = c.req.ack } end -- (a snapshot: the live one is paid down later)

print("2. a doctored claim is rejected")
do
  local fake = { lc = c.lc, lh = c.lh, bal = c.bal * 10, sig = c.sig, hostPk = c.hostPk, asked = c.asked }
  a.ns.Board.PublishClaim(HOST, fake)
  run(10)
  check(w.ns.Board.stats.invalid >= 1, "Wit rejects a claim the host's signature doesn't cover")
  check(w.ns.Board.ForHost(HOST).owed == c.bal, "and keeps the real amount")
  local own = { lc = c.lc, lh = c.lh, bal = c.bal, sig = w.ns.Fair.SignHex("anything"), hostPk = select(2, a.ns.Fair.MyKey()), asked = c.asked }
  a.ns.Board.PublishClaim(HOST, own) -- signed with a key the player made up
  run(10)
  check(w.ns.Board.stats.invalid >= 2 and w.ns.Board.ForHost(HOST).owed == c.bal, "a claim carrying a made-up host key is rejected too")
end

print("3. the host pays: the claim clears everywhere")
T.trade(house, a)
house.ns.HousePayout(ME, house.acct(a).balance)
T.completeTrade()
pump()
run(10)
check(a.db().myClaims[HOST].bal == 0, "the player's copy shows a balance of 0")
local wc = w.db().board.claims[ME .. "/" .. HOST]
check(w.ns.Board.Status(wc) == "settled" and w.ns.Board.ForHost(HOST).owed == 0, "Wit shows it settled")

print("4. a paid player replays the old claim: the host answers with the player's own signature")
do
  local late = T.newClient("Late", 10 * GOLD)
  late.house().open = false
  late.fire("PLAYER_LOGIN")
  run(10)
  meet(T.list)
  a.ns.Board.PublishClaim(HOST, before)
  run(20)
  local lc = late.db().board and late.db().board.claims[ME .. "/" .. HOST]
  check(lc and lc.bal == before.bal, "a newcomer receives the replayed claim")
  check(late.ns.Board.Status(lc) == "answered" and late.ns.Board.ForHost(HOST).owed == 0,
    "and the host's answer: the player countersigned a later balance of 0")
  check(w.ns.Board.ForHost(HOST).owed == 0, "Wit, who saw the payment, isn't fooled either")
end

print("5. /bilgewater debts")
w.env.SlashCmdList.BILGEWATERCASINO("debts")
check(said(w, "debt board is clear"), "prints the board")

print("6. paid by mail while the player was offline: the host's own answer shows as disputed")
do
  local mo = T.newClient("Mo", 300 * GOLD)
  mo.house().open = false
  mo.fire("PLAYER_LOGIN")
  run(10)
  meet(T.list)
  mo.env.SlashCmdList.BILGEWATERCASINO("play Hobart")
  pump()
  T.trade(mo, house)
  mo.ns.RequestDeposit(50 * GOLD)
  T.completeTrade()
  pump()
  local list = mo.ns.AllowedBets(mo.session(), "kettles")
  assert(mo.ns.Spin(list[1], "kettles"), "spin refused")
  pump()
  mo.ns.RequestCashout("mail")
  pump()
  local mc = mo.db().myClaims[HOST]
  assert(mc and mc.bal > 0, "Mo holds a signed balance")
  mo.offline = true
  house.ns.HouseMailPaid(mo.name, house.acct(mo).balance) -- the payout message never reaches Mo
  run(5)
  mo.offline = false
  check(mc.bal > 0, "Mo's client never heard about the payment")
  mc.asked, mc.pubAt = os.time() - 4 * 86400, 0 -- (a day on, the daily renewal goes out)
  mo.ns.Board.CheckMyClaims()
  run(20)
  -- records spread to a few random peers at a time: renew until Wit has it (the daily renewal does this in game)
  for _ = 1, 4 do
    if w.db().board.claims[mo.name .. "/" .. HOST] then break end
    mc.pubAt = 0
    mo.ns.Board.CheckMyClaims()
    run(40)
  end
  local wcl = w.db().board.claims[mo.name .. "/" .. HOST]
  wcl.first = os.time() - 2 * 86400
  check(wcl and w.ns.Board.Status(wcl) == "disputed", "Wit shows Mo's claim as disputed (" .. tostring(wcl and w.ns.Board.Status(wcl)) .. ")")
  local fh = w.ns.Board.ForHost(HOST)
  check(fh.disputed == 1 and fh.owed == 0, "counted as disputed, not as unpaid")
  check(said(house, "shows as"), "the host is told their answer is posted")
  check(said(mo, "/bilgewater paid"), "Mo is told how to confirm")
  mo.env.SlashCmdList.BILGEWATERCASINO("paid Hobart")
  run(20)
  check(mc.bal == 0, "Mo accepts the host's statement")
  check(w.ns.Board.Status(w.db().board.claims[mo.name .. "/" .. HOST]) == "settled", "and Wit now shows it settled")
  local L = w.ns.Board.List()
  check(#L >= 1 and L[1].status, "the board lists every claim, worst first")
end

print("7. a cleared house account still answers an old claim")
do
  house.db().house.accounts[ME].seated = nil -- Sassy has left the table
  house.ns.HouseTidy()
  check(not house.db().house.accounts[ME] and house.db().house.proofs[ME], "Sassy's settled account is cleared, its proof kept")
  local late2 = T.newClient("Later", 10 * GOLD)
  late2.house().open = false
  late2.fire("PLAYER_LOGIN")
  run(10)
  meet(T.list)
  before.asked = os.time() - 9 * 86400
  a.ns.Board.PublishClaim(HOST, before)
  run(20)
  local lc2 = late2.db().board and late2.db().board.claims[ME .. "/" .. HOST]
  check(lc2 and late2.ns.Board.Status(lc2) == "answered", "answered from the kept proof (" .. tostring(lc2 and late2.ns.Board.Status(lc2)) .. ")")
end

print("ALL BOARD TESTS PASSED")
