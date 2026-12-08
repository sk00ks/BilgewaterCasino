-- Cash-out receipts (owner, 2026-12-08): a request gets "the host received it" (the host
-- addon's signed receipt) or a warning that the host is offline with how many Bilgewater
-- Net members are online, and it's relayed when possible (to the host when its addon is
-- heard from, and along the net in the player's signed claim). The debt board says whether
-- the host has received each request, and a made-up receipt can't show "yes".
-- node run.js test_cashreceipt.lua
local T = dofile("harness.lua")
local check, run = T.check, T.run
local function pump() T.pump() T.run(0.5, true) end
local GOLD = 10000

local function said(c, pat)
  for i = #c.out, 1, -1 do if tostring(c.out[i]):find(pat) then return c.out[i] end end
end
-- a client's addon is off: nothing reaches it, but whispers don't bounce (still online)
local addonOff = {}
local deliver = T.deliverOne
T.deliverOne = function(x)
  if addonOff[x] and x.queue and x.queue[1] then table.remove(x.queue, 1) return true end
  return deliver(x)
end

local host = T.newClient("Grizzle", 100 * GOLD)
local player = T.newClient("Pitboss", 50 * GOLD)
local wit = T.newClient("Wit", 10 * GOLD)
player.house().open, wit.house().open = false, false
for _, x in ipairs(T.list) do x.fire("PLAYER_LOGIN") end
run(20)
for _, x in ipairs(T.list) do for _, y in ipairs(T.list) do if x ~= y then x.ns.Net.AddPeer(y.name, "test") end end end
host.ns.SetHouseOpen(true)
run(10)
T.trade(player, host)
player.env.SlashCmdList.BILGEWATERCASINO("play Grizzle")
pump()
host.ns.HouseSeat(player.name)
pump()
player.ns.RequestDeposit(10 * GOLD)
pump()
T.completeTrade()
run(3) pump()
local hs = host.acct(player)
check(hs.balance == 10 * GOLD, "deposited 10g")
player.ns.EndSession()
pump() run(3) pump()
local B = player.ns.Board
local c = player.ns.db.myClaims[host.name]
check(c and c.bal == 10 * GOLD and not c.req, "the player keeps a 10g balance there, nothing asked")

print("1. host online: the player is told the host received it")
player.out = {}
B.RequestCashout(host.name, 2 * GOLD)
pump()
check(c.req and c.req.ack, "signed receipt held")
check(said(player, "received your cash%-out request"), "told: " .. tostring(said(player, "received")))
run(10) pump()
check(not said(player, "hasn't received"), "no offline warning")
check(B.DeliveryLine(c.req, host.name):find("the host received it"), "My gold with hosts: " .. B.DeliveryLine(c.req, host.name))
run(10)
local wc = wit.db().board.claims[player.name .. "/" .. host.name]
check(wc and wc.acked and wit.ns.Board.Receipt(wc) == "yes", "Wit's board: host got it = yes")
B.CancelCashout(host.name)
pump() run(10)

print("2. host offline: warned at once (the whisper bounced), with the net count")
-- two more net members online (signed presence records)
local Cm = player.ns.Community
Cm.online["Fizzle Sprocket"] = { level = 60, class = "MAGE", house = false, clubs = {}, exp = os.time() + 600 }
Cm.online["Zappa Coilwhirl"] = { level = 60, class = "ROGUE", house = false, clubs = {}, exp = os.time() + 600 }
local online = B.NetOnline(host.name)
check(online >= 2, "net members online, not counting us or the host: " .. online)
host.offline = true
player.out = {}
B.RequestCashout(host.name, 3 * GOLD)
pump()
local warn = said(player, "hasn't received your cash%-out request")
check(warn and warn:find("they're offline") and warn:find(online .. " Bilgewater Net members are online") and warn:find("as soon as their addon is heard from"),
  "warned: " .. tostring(warn))
check(c.req.hostOff and not c.req.ack, "marked: host offline, no receipt")
check(B.DeliveryLine(c.req, host.name):find("host offline, not received yet") and B.DeliveryLine(c.req, host.name):find("relayed when possible"),
  "My gold with hosts: " .. B.DeliveryLine(c.req, host.name))
local n = 0
for _, line in ipairs(player.out) do if tostring(line):find("hasn't received") then n = n + 1 end end
run(15) pump()
for _, line in ipairs(player.out) do if tostring(line):find("hasn't received") then n = n - 1 end end
check(n == 0, "warned once, not again at the timeout")
run(10)
wc = wit.db().board.claims[player.name .. "/" .. host.name]
check(wc and wc.req == 3 * GOLD and wit.ns.Board.Receipt(wc) == "no", "Wit's board: host got it = not yet")

print("3. the host comes back: it confirms, and the player is told")
host.offline = false
player.out = {}
host.fire("PLAYER_LOGIN")
run(20) pump()
check(hs.cashRequest and hs.cashRequest.amount == 3 * GOLD and hs.cashRequest.id == c.req.id, "the host has the request")
local ok = said(player, "received your cash%-out request")
check(c.req.ack and ok and ok:find("now that it reached them"), "told: " .. tostring(ok))
check(not c.req.hostOff, "no longer shown as offline")
run(10) pump()
wc = wit.db().board.claims[player.name .. "/" .. host.name]
check(wc and wit.ns.Board.Receipt(wc) == "yes", "Wit's board: host got it = yes, after the player republished")
B.CancelCashout(host.name)
pump() run(10)

print("4. the host is online but its addon is off: warned after the wait")
addonOff[host] = true
player.out = {}
B.RequestCashout(host.name, 1 * GOLD)
pump()
check(not said(player, "hasn't received"), "not yet: still waiting")
run(player.ns.Board.ACK_WAIT + 1) pump()
warn = said(player, "hasn't received your cash%-out request")
check(warn and warn:find("no answer from their addon"), "warned: " .. tostring(warn))
addonOff[host] = nil
B.CancelCashout(host.name)
pump() run(40) pump()
B.Heard(host.name) pump()
check(hs.cashRequest == nil, "cancel reached the host")

print("5. relayed along the net: asked while the host was offline, the player gone before it's back")
host.offline = true
B.RequestCashout(host.name, 4 * GOLD)
pump() run(10)
local id = c.req.id
check(wit.db().board.claims[player.name .. "/" .. host.name].req == 4 * GOLD, "Wit holds the claim with the request")
player.offline = true
run(620) -- (the net skips a peer for ten minutes after a bounce)
host.offline = false
host.out = {}
-- the host's catch-up whisper to the player bounces; the net sync brings the claim
host.ns.Net.SyncFromPeers()
run(20) pump()
check(hs.cashRequest and hs.cashRequest.id == id and hs.cashRequest.amount == 4 * GOLD, "the host took the request from the player's signed claim")
check(said(host, "while you were offline"), "the host is told")
check(hs.netRcpt == id, "and posted its signed receipt on the net")
player.out = {}
player.offline = false
run(620)
player.ns.Net.SyncFromPeers()
run(20) pump()
ok = said(player, "received your cash%-out request")
check(c.req and c.req.id == id and c.req.ack and ok, "the player got the receipt from the net: " .. tostring(ok))
-- a replay of the same claim doesn't post the receipt again or make a new request
local feedN = #(host.house().feed or {})
host.ns.HouseNetCash(player.name, 4 * GOLD, id)
host.ns.HouseNetCash(player.name, 4 * GOLD, id - 1)
check(#(host.house().feed or {}) == feedN and hs.cashRequest.id == id, "a replayed or older request changes nothing")

print("6. a made-up receipt can't show \"received\"")
local WB = wit.ns.Board
local real = wit.db().board.claims[player.name .. "/" .. host.name]
check(WB.Receipt({ req = 5, acked = true, bal = 5, host = host.name, player = player.name }, "unconfirmed") == "unchecked", "a receipt under an unconfirmed key: unchecked")
check(WB.Receipt({ req = 5, acked = true, bal = 5 }, "other key") == "unchecked", "under a key we never had from the host: unchecked")
check(WB.Receipt({ req = 0, bal = 5 }, "unpaid") == nil and WB.Receipt({ bal = 5 }, "unpaid") == nil, "nothing asked (or an old client): no receipt column")
-- a claim whose receipt isn't the host's signature for exactly that request
local F = player.ns.Fair
local body = table.concat({ ("%.0f"):format(real.lc), real.lh, ("%.0f"):format(real.bal), real.sig, real.hostPk, ("%.0f"):format(real.asked or 0), "0",
  ("%.0f"):format(5 * GOLD), ("%.0f"):format(real.reqId), c.req.ack }, "~") -- the 4g receipt, the amount changed to 5g
wit.ns.Net.kinds["owed:" .. host.name]({ origin = player.name, kind = "owed:" .. host.name, body = body, exp = os.time() + 3600, direct = true, seq = 1 })
local fake = wit.db().board.claims[player.name .. "/" .. host.name]
check(fake.req == 5 * GOLD and not fake.acked and WB.Receipt(fake) == "no", "a receipt for a different amount doesn't count: not yet")

print("7. a receipt on the net counts only with the host's signature, and only for its player")
local rk = "rcpt:" .. player.name
local good
for _, r in pairs(wit.ns.Net.DB().records) do if r.kind == rk and r.origin == host.name then good = r end end
check(good, "Wit carries the host's receipt record")
local saved = c.req.ack
c.req.ack = nil
local wF = wit.ns.Fair
local forged = ("%d~%d~%s"):format(id, 4 * GOLD, wF.SignHex(wF.CashText(host.name, player.name, id, 4 * GOLD)))
player.ns.Net.kinds[rk]({ origin = host.name, kind = rk, body = forged, seq = 99, exp = os.time() + 3600 })
check(not c.req.ack, "signed by someone else (Wit): ignored")
local wc2 = (wit.db().myClaims or {})[host.name]
wit.ns.Net.kinds[rk]({ origin = host.name, kind = rk, body = good.body, seq = 99, exp = os.time() + 3600 })
check(not (wc2 and wc2.req and wc2.req.ack), "Wit (not the player) does nothing with it")
player.ns.Net.kinds[rk]({ origin = host.name, kind = rk, body = good.body, seq = 99, exp = os.time() + 3600 })
check(c.req.ack == saved, "the host's own receipt: accepted")

for _, x in ipairs(T.list) do
  for _, line in ipairs(x.out) do assert(not tostring(line):find("LUA ERROR"), line) end
end
print("test_cashreceipt PASSED")
