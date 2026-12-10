-- Debt board security (2026-12-08 audit): a host can't erase debts by resetting its
-- key; debts don't vanish when the player stops logging in; an old, higher statement
-- can't be brought back over a newer one; a key passed on by a third player can't push
-- a first-hand record out; made-up characters can't crowd out real peers.
-- node run.js test_boardsec.lua
local T = dofile("harness.lua")
local check, run = T.check, T.run
local function pump() T.pump() T.run(0.5, true) end
local GOLD = 10000

local house = T.newClient("Hobart", 3000 * GOLD)
local a = T.newClient("Sassy", 500 * GOLD)
local w = T.newClient("Wit", 10 * GOLD)
a.house().open, w.house().open = false, false
house.house().autoSeat = true
for _, x in ipairs(T.list) do x.fire("PLAYER_LOGIN") end
run(10)
for _, x in ipairs(T.list) do for _, y in ipairs(T.list) do if x ~= y then x.ns.Net.AddPeer(y.name, "test") end end end
local HOST, ME = house.name, a.name
house.ns.SetHouseOpen(true)
run(10)

a.env.SlashCmdList.BILGEWATERCASINO("play Hobart")
pump()
T.trade(a, house)
a.ns.RequestDeposit(100 * GOLD)
pump()
T.completeTrade()
pump()
a.ns.RequestCashout("trade", 40 * GOLD)
pump() run(10)
local id = ME .. "/" .. HOST
local wc = w.db().board.claims[id]
local st, owed = w.ns.Board.Status(wc)
check(st == "unpaid" and owed == 40 * GOLD, "Wit sees 40g asked, unpaid (" .. st .. ")")

print("0. the delivery tracker: members who hold the request tell the player once")
run(5)
local rq = a.db().myClaims[HOST].req
check(rq and (rq.seenN or 0) >= 1 and rq.seen[w.name], "Wit told Sassy it has the request (" .. tostring(rq and rq.seenN) .. " so far)")
local line = a.ns.Board.DeliveryLine(rq)
check(line:find("seen by %d+ Bilgewater Net member") and line:find("the host received it"), "the line reads: " .. line)
local n0 = rq.seenN
a.db().myClaims[HOST].pubAt = 0
a.ns.Board.CheckMyClaims()
run(10)
check(rq.seenN == n0, "a renewal isn't counted twice")
a.ns.Lobby:Show("debts", true)
check(true, "the debt board page draws with it")

print("1. the host resets its key (reinstall): the debt still counts")
local newPk = select(2, w.ns.Fair.MyKey()) -- any other valid key will do as "the host's new key"
check(w.ns.Fair.PinKey(HOST, newPk, false) == "changed", "Wit hears the host's new key first-hand")
st, owed = w.ns.Board.Status(wc)
check(st == "unpaid" and owed == 40 * GOLD, "still unpaid, 40g (" .. st .. ")")
check(w.ns.Board.Describe(wc):find("host changed key"), "and says the host changed key: " .. w.ns.Board.Describe(wc))
-- the player renews the same claim: still accepted under the old key
local c = a.db().myClaims[HOST]
c.pubAt = 0
a.ns.Board.CheckMyClaims()
run(10)
st, owed = w.ns.Board.Status(w.db().board.claims[id])
check(owed == 40 * GOLD, "a renewal signed under the old key is still taken")
w.db().pins[HOST].pk = house.ns.Fair.PinnedKey(HOST) or w.db().pins[HOST].changes[1].old -- (back to the real key for the rest)
w.db().pins[HOST].changes = nil

print("2. the player stops logging in: the claim outlives its expiry while something is owed")
wc = w.db().board.claims[id]
wc.exp = w.ns.Board.Now() - 1
w.ns.Board.Tidy()
check(w.db().board.claims[id], "kept on Wit's board")

print("3. an old, higher statement published again can't replace the newer one")
local before = {}
for k, v in pairs(c) do before[k] = v end
before.req = { id = c.req.id, amount = c.req.amount, ack = c.req.ack }
T.trade(house, a)
house.ns.HousePayout(ME, 40 * GOLD)
pump()
T.completeTrade()
pump() run(10)
wc = w.db().board.claims[id]
st, owed = w.ns.Board.Status(wc)
check(owed == 0 and st == "settled", "paid: Wit shows nothing owed (" .. st .. ")")
local lcPaid = wc.lc
a.ns.Board.PublishClaim(HOST, before) -- the old statement, with a fresh seq
run(10)
wc = w.db().board.claims[id]
check(wc.lc == lcPaid, "Wit keeps the newer statement")
local latest = w.db().net.latest[ME .. "/owed:" .. HOST]
local rec = latest and w.db().net.records[latest]
check(rec and tonumber((rec.body:match("^(%d+)"))) == lcPaid, "and its net copy (what it passes on) is still the newer one")

print("4. a key passed on by a third player can't push a first-hand record out")
local N = w.ns.Net
local recNow = w.db().net.records[latest]
check(recNow.direct, "Wit's copy was checked under Sassy's own key")
local p = w.db().pins[ME]
local realPk = p.pk
p.pk, p.relayed = newPk, true -- a relayer convinced Wit of a fake key for Sassy
-- the relayer's fake record, signed with that fake key (Wit's own here), newer seq
local fake = { origin = ME, kind = "owed:" .. HOST, seq = recNow.seq + 100, exp = recNow.seq + 86400, body = before and recNow.body:gsub("^%d+", "1") }
local text = table.concat({ "BILGEWATER-NET", fake.origin, fake.kind, ("%.0f"):format(fake.seq), ("%.0f"):format(fake.exp), fake.body }, "|")
fake.sig = w.ns.Fair.SignHex(text)
N.NR = N.NR or w.ns.NetHandlers.NR
w.ns.NetHandlers.NR("Mallory", 1, fake.origin, fake.kind, fake.seq, fake.exp, fake.body, fake.sig)
check(w.db().net.latest[ME .. "/owed:" .. HOST] == latest, "the first-hand record stays")
p.pk, p.relayed = realPk, nil

print("5. a crowd of made-up characters can't push real peers out")
w.ns.Net.AddPeer(HOST, "house")
w.ns.Net.AddPeer(ME, "pin")
for i = 1, 400 do w.ns.Net.AddPeer("Fake" .. i, "net") end
w.ns.Net.Bootstrap()
check(w.db().net.peers[HOST] and w.db().net.peers[ME], "the host and the player are still peers")
local hits = 0
for _ = 1, 20 do
  for _, name in ipairs(w.ns.Net.PickPeers(6)) do if name == HOST or name == ME then hits = hits + 1 break end end
end
check(hits == 20, "every pick of 6 includes a first-hand peer")

print("6. a claim against the host under a key that was never the host's (#57)")
local hc = house.db().board.claims[id]
check(hc and not hc.notMine, "Sassy's real claim, under the host's own key, isn't marked as made up on the host")
-- Wit makes up a statement that the host owes Wit 77g and signs it with Wit's own key,
-- carrying that key in the claim as if it were the host's
local wF = w.ns.Fair
local wPk = select(2, wF.MyKey())
local lh = ("ab"):rep(32)
local fsig = wF.SignHex(wF.Statement(HOST, w.name, 5, lh, 77 * GOLD))
local body = table.concat({ 5, lh, 77 * GOLD, fsig, wPk, w.ns.Board.Now() - 86400, 0, 77 * GOLD, 1, "" }, "~")
local n0 = #house.out
house.ns.Net.kinds["owed:" .. HOST]({ origin = w.name, kind = "owed:" .. HOST, body = body, exp = w.ns.Board.Now() + 86400, direct = true })
local warned, told = false, false
for i = n0 + 1, #house.out do
  if house.out[i]:find("isn't signed with any key of yours") then warned = true end
  if house.out[i]:find("Pay them out") then told = true end
end
check(warned and not told, "the host is warned it's not its signature, and not told to pay it")
local fc = house.db().board.claims[w.name .. "/" .. HOST]
check(fc and fc.notMine and house.ns.Board.Status(fc) == "other key", "the host's own board shows it as another key, owing nothing")

print("ALL BOARD SECURITY TESTS PASSED")
