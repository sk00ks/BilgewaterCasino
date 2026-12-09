-- Signing keys (issues #11, #14): the secret stays out of the saved table while the game
-- runs and goes back at logout; /bilgewater rotate-key hands an identity to a new key
-- without touching balances, debts, disputes or cash-outs; a stolen key racing the
-- owner marks the character contested and freezes money until the owner shows up;
-- revoking a leaked key can't erase a debt (and, since #44, changes nothing by itself:
-- test_denials.lua covers denying old-key records).
-- node run.js test_keys.lua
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
for _, x in ipairs(T.list) do for _, y in ipairs(T.list) do if x ~= y then x.ns.Net.AddPeer(y.name, "test") end end end
local HOST, ME = house.name, a.name
house.ns.SetHouseOpen(true)
run(10)
local function said(c, pat) for _, l in ipairs(c.out) do if l:find(pat) then return true end end return false end
local function hex64(c, s) return c.ns.sha256(s) end

print("1. the secret stays out of the saved table while the game runs")
a.env.SlashCmdList.BILGEWATERCASINO("play Hobart")
pump()
T.trade(a, house)
a.ns.RequestDeposit(100 * GOLD)
pump()
T.completeTrade()
pump()
check(a.session().balance == 100 * GOLD, "Sassy seated with 100g")
local _, pk0 = a.ns.Fair.MyKey()
local SV = a.env.BilgewaterCasinoDB
check(SV.keys[ME] and SV.keys[ME].pk == pk0 and SV.keys[ME].seed == nil, "the saved table has the public key, not the seed")
local anySeed = false
for _, x in ipairs(T.list) do for _, k in pairs(x.env.BilgewaterCasinoDB.keys or {}) do if k.seed then anySeed = true end end end
check(not anySeed, "no client's saved table holds a seed while running")
a.fire("PLAYER_LOGOUT")
check(SV.keys[ME].seed and #SV.keys[ME].seed == 64, "PLAYER_LOGOUT puts the seed back just before WoW writes the file")
-- what the file on disk holds now; a crash after this point writes nothing, so it stays
local disk = SV.keys[ME].seed
a.ns.Fair.HideKeys() -- the next load
check(SV.keys[ME].seed == nil and select(2, a.ns.Fair.MyKey()) == pk0, "loaded again: hidden, same key")
check(disk == a.ns.Fair.SeedFor(ME), "the copy on disk is the key in use (a crash keeps it)")
local s1 = a.ns.Fair.NewKeySeed()
local s2 = a.ns.Fair.NewKeySeed()
check(#s1 == 64 and s1 ~= s2 and not s1:find("[^0-9a-f]"), "new key seeds are 64 hex and differ")

print("2. a cash-out request and a debt are on the board before any rotation")
a.ns.RequestCashout("trade", 40 * GOLD)
pump() run(10)
local id = ME .. "/" .. HOST
local wc = w.db().board.claims[id]
local st, owed = w.ns.Board.Status(wc)
check(st == "unpaid" and owed == 40 * GOLD, "Wit sees 40g asked, unpaid (" .. tostring(st) .. ")")
local psig0 = house.acct(a).psig
check(psig0 and house.ns.Fair.VerifyHex(pk0, psig0.text, psig0.sig), "the house holds Sassy's countersignature under her first key")

print("3. /bilgewater rotate-key: the new key waits for a /reload before going live")
a.env.SlashCmdList.BILGEWATERCASINO("rotate-key")
local _, nextPk, saved = a.ns.Fair.NextKey()
check(nextPk and not saved, "a new key is made and waiting")
check(select(2, a.ns.Fair.MyKey()) == pk0, "still signing with the old key")
check(SV.keys[ME].nextSeed == nil, "the waiting key's secret is hidden too")
a.ns.Keys.Resume()
check(select(2, a.ns.Fair.MyKey()) == pk0, "a login without the save in between doesn't switch")
-- the /reload: logout writes both secrets, the load reads them back
a.fire("PLAYER_LOGOUT")
check(SV.keys[ME].seed and SV.keys[ME].nextSeed, "the file gets the old and the waiting key")
a.ns.Fair.HideKeys()
house.out = {}
a.ns.Keys.Resume()
run(15)
local _, pk1 = a.ns.Fair.MyKey()
check(pk1 == nextPk, "after the reload the new key is live")
check(house.db().pins[ME].pk == pk1, "the house pinned the new key")
check(house.ns.Fair.WasKey(ME, pk0), "and keeps the old one as Sassy's earlier key")
check(not said(house, "different key"), "without the 'different key' warning")
check(house.ns.Fair.KeyNote(ME) == "rotated key", "the house shows 'rotated key' by the name")
check(w.db().pins[ME] and w.db().pins[ME].pk == pk1, "Wit (Bilgewater Net) has the new key too")

print("4. nothing else changed: balance, cash-out, debt, old signatures")
check(a.session().balance == 100 * GOLD and house.acct(a).balance == 100 * GOLD, "both ledgers still 100g")
check(a.db().myClaims[HOST] and a.db().myClaims[HOST].req and a.db().myClaims[HOST].req.amount == 40 * GOLD, "the 40g cash-out request is still open")
st, owed = w.ns.Board.Status(w.db().board.claims[id])
check(st == "unpaid" and owed == 40 * GOLD, "Wit still sees 40g unpaid (" .. tostring(st) .. ")")
check(house.ns.Fair.VerifyHex(pk0, psig0.text, psig0.sig) and house.ns.Fair.WasKey(ME, pk0),
  "the old countersignature still checks out and counts")
local lc0 = house.acct(a).psig.lc
local bet = a.ns.AllowedBets(a.session(), "kettles")[1]
check(a.ns.Spin(bet, "kettles"), "Sassy spins after the rotation")
pump() run(3)
check(house.acct(a).psig.lc > lc0 and not house.acct(a).badPsig, "the house takes her countersignature under the new key")
check(a.session().balance == house.acct(a).balance, "ledgers agree")

print("5. one rotation a day; revoke skips the wait")
a.out = {}
a.env.SlashCmdList.BILGEWATERCASINO("rotate-key")
check(said(a, "less than a day") and not a.ns.Fair.NextKey(), "a second rotation the same day is refused")

print("6. the host revokes a leaked key: debts stay owed, and what the old key signs still counts until denied")
local hostOldSeed = house.ns.Fair.SeedFor(HOST)
local _, hpk0 = house.ns.Fair.MyKey()
house.env.SlashCmdList.BILGEWATERCASINO("rotate-key revoke")
house.fire("PLAYER_LOGOUT") house.ns.Fair.HideKeys()
house.ns.Keys.Resume()
run(15)
local _, hpk1 = house.ns.Fair.MyKey()
check(hpk1 ~= hpk0 and w.db().pins[HOST].pk == hpk1, "Wit moved to the host's new key")
check(w.ns.Fair.WasKey(HOST, hpk0) and w.db().pins[HOST].revoked == nil, "and keeps the old one as the host's, with no revoke time")
st, owed = w.ns.Board.Status(w.db().board.claims[id])
check(st == "unpaid" and owed == 40 * GOLD, "Sassy's 40g debt still stands (" .. tostring(st) .. ")")
-- whoever holds the leaked key signs a big fake debt to themselves and publishes it
local E = thief.ns.Ed25519
local leaked = E.KeyFromSeed(E.FromHex(hostOldSeed))
local stmt = thief.ns.Fair.Statement(HOST, thief.name, 5, hex64(thief, "fake"), 9000 * GOLD)
local fsig = E.ToHex(E.Sign(leaked, stmt))
thief.ns.Net.Publish("owed:" .. HOST, table.concat({ 5, hex64(thief, "fake"), 9000 * GOLD, fsig, hpk0, 0, 0 }, "~"), 3600)
run(10)
local fc = w.db().board.claims[thief.name .. "/" .. HOST]
check(fc, "Wit keeps the claim")
st, owed = w.ns.Board.Status(fc)
check(st == "unpaid" and owed == 9000 * GOLD, "it counts like anything the old key signed, until the host denies it (" .. tostring(st) .. ")")
check(w.ns.Board.Describe(fc):find("host changed key"), "and says the host changed key: " .. w.ns.Board.Describe(fc))

print("7. a thief with Sassy's key races her: contested, money frozen, the owner settles it")
local stolen = a.ns.Fair.SeedFor(ME) -- what a shared SavedVariables file would give away
local K1 = E.KeyFromSeed(E.FromHex(stolen))
local function handover(newSeed, mode)
  local NK = E.KeyFromSeed(E.FromHex(newSeed))
  local t = house.ns.Net.Clock()
  local text = house.ns.Keys.Text(ME, pk1, E.ToHex(NK.pk), t, mode)
  return E.ToHex(NK.pk), t, mode, E.ToHex(E.Sign(K1, text)), E.ToHex(E.Sign(NK, text))
end
local p = house.db().pins[ME]
p.lastRot = nil -- (as if the last rotation were days ago: this step is about two handovers, not the cooldown)
local tNew, t1, m1, so1, sn1 = handover(hex64(thief, "thief key"), "rotate")
check(house.ns.Keys.Receive(ME, pk1, tNew, t1, m1, so1, sn1, false) == "rotated", "the thief's handover, passed on, arrives first")
local rNew, t2, m2, so2, sn2 = handover(hex64(thief, "another key"), "revoke")
check(house.ns.Keys.Receive(ME, pk1, rNew, t2, m2, so2, sn2, false) == "contested", "a second, different handover from the same old key: contested")
check(p.contested and select(2, house.ns.Fair.PinnedKey(ME)) == false, "nothing from Sassy counts as first-hand now")
check(house.acct(a).dispute and house.acct(a).dispute.why == house.ns.Keys.FREEZE_WHY, "the house froze Sassy's account")
check(house.ns.Fair.KeyNote(ME) == "signing key contested", "and shows 'signing key contested'")
local lcF = house.acct(a).lc
a.ns.Spin(bet, "kettles")
pump() run(3)
check(house.acct(a).lc == lcF, "the house plays no spin with her while frozen")
-- Sassy's own whisper settles it: the server stamps who sent it
a.env.SlashCmdList.BILGEWATERCASINO("rotate-key confirm")
run(10)
check(not p.contested and p.pk == pk1, "Sassy showed her key herself: contest over, her key pinned")
check(not house.acct(a).dispute, "the freeze it caused is lifted")
-- a third handover from a thief now is ignored for good
check(house.ns.Keys.Receive(ME, pk1, tNew, t1, m1, so1, sn1, false) == "ignored" and not p.contested, "the thief's copy can't start it again once she has spoken")

print("8. a freeze over the books is not lifted by a key contest ending")
house.ns.DisputeMark(HOST, ME, "books differ")
p.contested = { old = pk1, keys = {}, t = os.time() }
house.ns.Keys.Resolve(ME, pk1)
check(house.acct(a).dispute and house.acct(a).dispute.why == "books differ", "the books dispute stays until the books agree")
house.ns.DisputeClear(HOST, ME, "test")

print("8b. a contest over a key that never rotated: the owner's plain 'this is my key' settles it")
local saved = a.db().keys[ME].handovers
a.db().keys[ME].handovers = nil
p.contested = { old = pk1, keys = {}, t = os.time() }
house.ns.Keys.Freeze(ME, true)
check(house.acct(a).dispute, "frozen again")
a.env.SlashCmdList.BILGEWATERCASINO("rotate-key confirm")
run(10)
check(not p.contested and p.pk == pk1 and not house.acct(a).dispute, "settled by her whisper alone, freeze lifted")
a.db().keys[ME].handovers = saved

print("9. a new key with no handover (lost saved data) shows as unverified; old debts still count")
local lostPk = hex64(w, "a reinstall")
check(w.ns.Fair.PinKey(HOST, lostPk, false) == "changed", "Wit hears a brand-new host key first-hand")
check(w.ns.Fair.KeyNote(HOST) == "new key, unverified", "shown as 'new key, unverified'")
st, owed = w.ns.Board.Status(w.db().board.claims[id])
check(owed == 40 * GOLD, "Sassy's 40g is still owed (" .. tostring(st) .. ")")

print("10. a handover of OUR key that we never made sets off the alarm")
a.out = {}
local xNew, t3, m3, so3, sn3 = handover(hex64(thief, "third"), "rotate")
check(a.ns.Keys.Receive(ME, pk1, xNew, t3, m3, so3, sn3, false) == "alarm", "Sassy's client spots it")
check(said(a, "Someone has your signing key"), "and tells her to revoke")
check(a.ns.Keys.Receive(ME, pk1, xNew, t3, m3, so3, string.rep("0", 128), false) == nil, "a handover with a bad signature is ignored")

print("ALL KEY TESTS PASSED")
