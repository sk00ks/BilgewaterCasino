-- A key change disputes, it never erases (owner, 2026-12-09, issue #44).
-- A paid-out player who revokes their key (even with a backdated handover) can't
-- bring a paid debt back; denying an old-key record shows it as disputed, never
-- unpaid; nobody can deny what their current key signed; a host denies a debt a
-- thief forged with its leaked key; and old keys never fall off the list.
-- node run.js test_denials.lua
local T = dofile("harness.lua")
local check, run = T.check, T.run
local function pump() T.pump() T.run(0.5, true) end
local GOLD = 10000

local house = T.newClient("Hobart", 3000 * GOLD)
local a = T.newClient("Sassy", 500 * GOLD)
local w = T.newClient("Wit", 10 * GOLD)
local thief = T.newClient("Nix", 10 * GOLD)
a.house().open, w.house().open, thief.house().open = false, false, false
house.house().autoSeat = true
for _, x in ipairs(T.list) do x.fire("PLAYER_LOGIN") end
run(10)
local function meet()
  for _, x in ipairs(T.list) do for _, y in ipairs(T.list) do if x ~= y then x.ns.Net.AddPeer(y.name, "test") end end end
end
meet()
local HOST, ME = house.name, a.name
local id = ME .. "/" .. HOST
local function said(c, pat) for _, l in ipairs(c.out) do if l:find(pat) then return true end end return false end
house.ns.SetHouseOpen(true)
run(10)

print("1. Sassy plays, cashes out and is paid; the host holds her countersignature")
a.env.SlashCmdList.BILGEWATERCASINO("play Hobart")
pump()
T.trade(a, house)
a.ns.RequestDeposit(100 * GOLD)
T.completeTrade()
pump()
a.ns.RequestCashout("trade")
pump() run(10)
local c = a.db().myClaims[HOST]
local before = {}
for k, v in pairs(c) do before[k] = v end
if c.req then before.req = { id = c.req.id, amount = c.req.amount, t = c.req.t, ack = c.req.ack } end
check(w.ns.Board.Status(w.db().board.claims[id]) == "unpaid", "Wit sees the cash-out unpaid")
T.trade(house, a)
house.ns.HousePayout(ME, house.acct(a).balance)
T.completeTrade()
pump() run(10)
check(a.db().myClaims[HOST].bal == 0, "paid: Sassy's copy shows 0")
local _, pk0 = a.ns.Fair.MyKey()
check(house.acct(a).psig and house.ns.Fair.VerifyHex(pk0, house.acct(a).psig.text, house.acct(a).psig.sig), "the host holds her countersignature")

print("2. she replays the old claim: the host's answer (her own signature) clears it")
local function newcomer(name)
  local x = T.newClient(name, 10 * GOLD)
  x.house().open = false
  x.fire("PLAYER_LOGIN")
  run(10)
  meet()
  return x
end
local L1 = newcomer("Lou")
a.ns.Board.PublishClaim(HOST, before)
run(20)
local lc = L1.db().board and L1.db().board.claims[id]
check(lc and lc.bal == before.bal and L1.ns.Board.Status(lc) == "answered", "Lou: answered (" .. tostring(lc and L1.ns.Board.Status(lc)) .. ")")
local rb = L1.db().board.rebuttals[id]
check(rb and rb.pk == pk0, "the answer carries her first key")
check(w.ns.Board.ForHost(HOST).owed == 0, "Wit, who saw the payment, shows nothing owed")

print("3. she revokes her key with a handover backdated to 1970: the answer still counts")
local E = a.ns.Ed25519
local K0 = E.KeyFromSeed(E.FromHex(a.ns.Fair.SeedFor(ME)))
local NK = E.KeyFromSeed(E.FromHex(a.ns.sha256("sassy new key")))
local pk1 = E.ToHex(NK.pk)
local text = a.ns.Keys.Text(ME, pk0, pk1, 1, "revoke")
local so, sn = E.ToHex(E.Sign(K0, text)), E.ToHex(E.Sign(NK, text))
-- (her own client switches to the new key, as a modified build that backdated t would)
a.db().keys[ME].nextSeed = a.ns.sha256("sassy new key")
a.ns.Fair.HideKeys()
a.ns.Fair.PromoteNextKey()
check(select(2, a.ns.Fair.MyKey()) == pk1, "(Sassy signs with her new key)")
for _, x in ipairs({ house, w, L1 }) do
  check(x.ns.Keys.Receive(ME, pk0, pk1, 1, "revoke", so, sn, true) == "rotated", x.name .. " takes the (backdated) revoke from Sassy herself")
end
check(L1.db().pins[ME].pk == pk1 and L1.ns.Fair.WasKey(ME, pk0), "Lou pins her new key and keeps the old one as hers")
check(L1.db().pins[ME].revoked == nil, "no revoke time is kept")
check(L1.ns.Board.Status(L1.db().board.claims[id]) == "answered", "Lou: still answered")
local L2 = newcomer("Late")
L2.ns.Fair.PinKey(ME, pk0, false) -- (Late met her before the revoke...)
check(L2.ns.Keys.Receive(ME, pk0, pk1, 1, "revoke", so, sn, true) == "rotated", "...and hears the revoke from her too")
a.ns.Board.PublishClaim(HOST, before)
run(20)
local l2c = L2.db().board and L2.db().board.claims[id]
check(l2c and L2.ns.Board.Status(l2c) == "answered", "a newcomer who first sees the answer after the revoke: answered (" .. tostring(l2c and L2.ns.Board.Status(l2c)) .. ")")
check(L2.ns.Board.ForHost(HOST).owed == 0, "nothing owed")

print("4. denying it with her new key: disputed, never unpaid")
a.out = {}
a.env.SlashCmdList.BILGEWATERCASINO("deny")
check(said(a, "entry %d+ with Hobart"), "/bilgewater deny lists the host's answer signed under her old key")
local entry = L1.db().board.rebuttals[id].lc
a.env.SlashCmdList.BILGEWATERCASINO("deny Hobart " .. entry .. " my key was stolen")
run(20)
local st, owed = L1.ns.Board.Status(L1.db().board.claims[id])
check(st == "disputed" and owed > 0, "Lou: disputed, " .. tostring(owed) .. " (" .. tostring(st) .. ")")
check(L1.ns.Board.Describe(L1.db().board.claims[id]):find("Sassy denies signing this under an old key: my key was stolen"), "and says who denies what: " .. L1.ns.Board.Describe(L1.db().board.claims[id]))
st = L2.ns.Board.Status(L2.db().board.claims[id])
check(st == "disputed", "Late: disputed (" .. tostring(st) .. ")")
check(L1.db().board.rebuttals[id], "the host's signed answer is still kept and shown")

print("5. nobody can deny what their current key signed")
L1.db().board.rebuttals[id].pk = pk1 -- (as if the host's answer were under her current key)
check(L1.ns.Board.Status(L1.db().board.claims[id]) == "answered", "a denial of a current-key record doesn't count")
L1.db().board.rebuttals[id].pk = pk0
a.out = {}
a.env.SlashCmdList.BILGEWATERCASINO("deny Hobart 99999")
check(said(a, "No record with Hobart at entry 99999"), "the command refuses an entry it can't deny")
-- a denial only ever speaks for its own author: Nix "denying" names Nix's own records
thief.ns.Net.Publish("deny:" .. HOST, "P." .. entry .. "." .. L1.db().board.rebuttals[id].lh, 3600)
run(10)
check(L1.ns.Board.Status(L1.db().board.claims[id]) == "disputed",
  "Sassy's record is unaffected by Nix's denial")
print("6. the host's key leaks: a forged debt still shows, until the host denies it")
local hostOldSeed = house.ns.Fair.SeedFor(HOST)
local _, hpk0 = house.ns.Fair.MyKey()
house.env.SlashCmdList.BILGEWATERCASINO("rotate-key revoke")
house.fire("PLAYER_LOGOUT") house.ns.Fair.HideKeys()
house.ns.Keys.Resume()
run(15)
local _, hpk1 = house.ns.Fair.MyKey()
check(hpk1 ~= hpk0 and w.db().pins[HOST].pk == hpk1, "Wit moved to the host's new key")
local leaked = E.KeyFromSeed(E.FromHex(hostOldSeed))
local fh = thief.ns.sha256("fake")
local stmt = thief.ns.Fair.Statement(HOST, thief.name, 5, fh, 9000 * GOLD)
thief.ns.Net.Publish("owed:" .. HOST, table.concat({ 5, fh, 9000 * GOLD, E.ToHex(E.Sign(leaked, stmt)), hpk0, 0, 0 }, "~"), 3600)
run(10)
local fid = thief.name .. "/" .. HOST
local fc = w.db().board.claims[fid]
st, owed = w.ns.Board.Status(fc)
check(st == "unpaid" and owed == 9000 * GOLD, "signed by the host's old key: it counts, as everything that key signed does (" .. tostring(st) .. ")")
house.out = {}
house.env.SlashCmdList.BILGEWATERCASINO("deny")
check(said(house, "Nix's claim that you owe them"), "the host's /bilgewater deny lists it")
house.env.SlashCmdList.BILGEWATERCASINO("deny Nix 5 never signed this")
run(15)
st, owed = w.ns.Board.Status(w.db().board.claims[fid])
check(st == "disputed" and owed == 9000 * GOLD, "denied: disputed, still shown (" .. tostring(st) .. ")")
check(w.ns.Board.Describe(w.db().board.claims[fid]):find("Hobart denies signing this"), "with the host's denial: " .. w.ns.Board.Describe(w.db().board.claims[fid]))

print("7. many quick revokes can't push an old key off the list")
local p = w.db().pins[ME]
for i = 1, 40 do
  table.insert(p.changes, { old = w.ns.sha256("filler" .. i), new = w.ns.sha256("filler" .. (i + 1)), t = os.time() })
end
local a1 = E.KeyFromSeed(E.FromHex(a.ns.sha256("one more")))
local t1 = w.ns.Net.Clock()
local tx = w.ns.Keys.Text(ME, pk1, E.ToHex(a1.pk), t1, "revoke")
w.ns.Keys.Receive(ME, pk1, E.ToHex(a1.pk), t1, "revoke", E.ToHex(E.Sign(NK, tx)), E.ToHex(E.Sign(a1, tx)), true)
check(#p.changes > 40 and w.ns.Fair.WasKey(ME, pk0), "her first key still verifies what it signed (" .. #p.changes .. " changes kept)")

print("ALL DENIAL TESTS PASSED")
