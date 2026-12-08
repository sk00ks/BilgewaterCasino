-- Per-entry signatures with the REAL Ed25519 (slow under the test runner, so
-- few spins): the host signs every ledger entry, the player checks it and
-- countersigns, and forged, missing or re-keyed signatures are caught.
-- node run.js test_signatures.lua
local T = dofile("harness.lua")
T.realCrypto = true
local check = T.check
-- signature checks wait out the UI's busy moments (F.WhenQuiet), so let timers run too
local function pump() T.pump() T.run(0.5, true) end
local GOLD = 10000

local house = T.newClient("Hobart", 2000 * GOLD)
local a = T.newClient("Sassy", 500 * GOLD)
for _, x in ipairs(T.list) do x.guild = true x.fire("PLAYER_LOGIN") end
local H = house.house()
local HF, AF = house.ns.Fair, a.ns.Fair
H.autoSeat = true
local HOST, ME = house.ns.Me(), a.ns.Me()

local function spins(k)
  for _ = 1, k do
    local list = a.ns.AllowedBets(a.session(), "kettles")
    assert(a.ns.Spin(list[1], "kettles"), "spin refused")
    pump()
  end
end

print("1. sitting down swaps keys")
a.env.SlashCmdList.BILGEWATERCASINO("play Hobart")
pump()
local hostKey = house.db().keys[HOST].pk
local myKey = a.db().keys[ME].pk
check(#hostKey == 64 and #myKey == 64 and hostKey ~= myKey, "each character made its own key")
check(a.db().pins[HOST].pk == hostKey, "player pinned the host's key")
check(house.db().pins[ME].pk == myKey, "host pinned the player's key")

print("2. a deposit and spins are signed by both sides")
T.trade(a, house)
a.ns.RequestDeposit(100 * GOLD)
T.completeTrade()
pump()
spins(3)
local s, acct = a.session(), house.acct(a)
check(s.hostSig and s.hostSig.lc == s.lc and s.lc == 4, "player holds the host's signature on entry 4")
local text = AF.Statement(HOST, ME, s.lc, s.lh, s.balance)
check(AF.VerifyHex(hostKey, text, s.hostSig.sig), "and anyone can check it against the host's key")
check(not AF.VerifyHex(hostKey, AF.Statement(HOST, ME, s.lc, s.lh, s.balance + 1), s.hostSig.sig), "it doesn't cover a different balance")
check(acct.psig and acct.psig.lc == acct.lc and HF.VerifyHex(myKey, acct.psig.text, acct.psig.sig), "host holds the player's countersignature")
check(acct.receipts and acct.receipts[1].kind == "dep", "the deposit has its own countersigned receipt")
check(s.receipts and s.receipts[1].kind == "dep", "and the player has the host's receipt for it")
check(not s.sigFaults and not s.unsigned and not acct.unsignedP and not acct.badPsig, "no faults either side")

print("3. a forged signature is caught")
do
  local real = house.ns.Send
  house.ns.Send = function(to, cmd, lc, sig, ...)
    if cmd == "SIG" then sig = string.rep("ab", 64) end
    return real(to, cmd, lc, sig, ...)
  end
  spins(1)
  house.ns.Send = real
  check(a.session().sigFaults and #a.session().sigFaults == 1, "player flags the bad signature")
  check(table.concat(a.out, "\n"):find("doesn't check out"), "and says so in chat")
  check(acct.unsignedP == nil, "no countersignature for a statement it couldn't check yet")
end

print("4. a host that stops signing is counted")
do
  local real = house.ns.Send
  house.ns.Send = function(to, cmd, ...)
    if cmd == "SIG" then return end
    return real(to, cmd, ...)
  end
  spins(2)
  house.ns.Send = real
  check((a.session().unsigned or 0) >= 1, "player counts the unsigned entries")
  check(table.concat(a.out, "\n"):find("didn't sign your balance"), "and warns once")
  check((acct.unsignedP or 0) >= 1, "host notes the missing countersignatures too")
end

print("5. a changed key is flagged, the old one kept")
do
  local other = string.rep("cd", 32)
  check(HF.PinKey(ME, other) == "changed", "a new key for the same name is reported")
  local p = house.db().pins[ME]
  check(p.pk == other and p.changes[1].old == myKey, "old key kept on record")
  check(HF.PinKey(ME, "nothex") == nil, "junk isn't pinned")
end

print("ALL SIGNATURE TESTS PASSED")
