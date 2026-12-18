-- Provably-fair randomness.
--
-- Host side: a hash chain. The host picks a secret seed S and hashes it N times.
-- The last hash (chain[0]) is sent to the player up front as a commitment.
-- Spin k reveals chain[k]; anyone can check sha256(chain[k]) == chain[k-1],
-- so the host can never swap a seed after the fact.
--
-- Player side: before each spin the player sends sha256(e) for a fresh random
-- e, and only reveals e after the host has revealed its seed. Neither side can
-- see the outcome before both are locked in, so neither side can bias it or
-- back out of a spin it knows is bad for them.
local _, ns = ...
ns = ns or {}
local F = {}
ns.Fair = F

local sha256 = ns.sha256
local floor, tostring, tonumber = math.floor, tostring, tonumber

local function entropyString()
  local parts = {}
  for i = 1, 8 do parts[i] = tostring(math.random(0, 2147483646)) end
  parts[9] = tostring(time and time() or os.time())
  parts[10] = tostring(GetTime and GetTime() or os.clock())
  parts[11] = tostring(debugprofilestop and debugprofilestop() or 0)
  return table.concat(parts, ":")
end

-- Random 64-char hex secret.
function F.NewSecret()
  return sha256(entropyString())
end

-- Returns chain table with indices 0..len. chain[0] is the public commitment.
function F.BuildChain(len)
  local chain = {}
  chain[len] = F.NewSecret()
  for i = len - 1, 0, -1 do
    chain[i] = sha256(chain[i + 1])
  end
  return chain
end

-- The ledger chain: every change to a balance at a house is an entry whose
-- hash covers the entry before it. Host and player each append the same entry
-- (in the order the host announces them) and compare heads, so editing any
-- past entry on either side shows up on the very next message.
-- Entry: count | kind | ref | a | b    (spin: ref = spin number, a = cost, b = win;
--                                       dep / pay / mdep / mpay: a = amount)
function F.LedgerGenesis(host, player)
  return sha256("BILGEWATER-LEDGER|" .. tostring(host) .. "|" .. tostring(player))
end

function F.LedgerNext(prev, c, kind, ref, a, b)
  return sha256(table.concat({ prev, c, kind, ref, a, b }, "|"))
end

-- t: a player's session or a house account (fields lh = head, lc = count, ledger = recent entries)
function F.LedgerAppend(t, kind, ref, a, b)
  ref, a, b = tostring(ref or 0), tostring(a or 0), tostring(b or 0)
  t.lc = (t.lc or 0) + 1
  t.lh = F.LedgerNext(t.lh, t.lc, kind, ref, a, b)
  t.ledger = t.ledger or {}
  local L = t.ledger
  L[#L + 1] = { c = t.lc, kind = kind, ref = ref, a = a, b = b, h = t.lh, t = time() }
  while #L > 300 do table.remove(L, 1) end
  if ns.OnLedgerEntry then ns.OnLedgerEntry(t, kind, tonumber(a) or 0, tonumber(b) or 0) end -- house stats (Verify.lua)
  return t.lh, t.lc
end

-- Signatures (Ed25519, Libs/ed25519.lua). Every character has its own key.
-- After each ledger entry the host signs a statement of the account (both
-- names, entry count, chain head, balance) and the player countersigns the
-- same text when it agrees, so each side can later prove what the other
-- accepted. The chain head covers every entry before it.
local function num(x) return ("%.0f"):format(tonumber(x) or 0) end

function F.Statement(host, player, lc, lh, balance)
  return table.concat({ "BILGEWATER-LEDGER-SIG", tostring(host), tostring(player), num(lc), tostring(lh), num(balance) }, "|")
end

function F.CanSign() return ns.Ed25519 ~= nil and ns.db ~= nil end

---------------------------------------------------------------------------
-- Keeping signing keys out of sight (issue #11)
---------------------------------------------------------------------------
-- WoW gives addons no private storage: SavedVariables are a plain file, and every
-- addon runs in the same Lua state, so any addon can read BilgewaterCasinoDB while
-- the game runs. The secret halves of our keys (db.keys[name].seed, and a key
-- waiting to take over after /bilgewater rotate-key: .nextSeed) are moved into this
-- file-local table as soon as the saved data loads, and written back at
-- PLAYER_LOGOUT, just before WoW saves the file. Nothing else here can reach
-- `vault`.
--
-- What this is NOT (#46): a lock against a malicious addon. It stops casual reads of
-- the saved table (another addon dumping it, a WTF folder copied while you play), but
-- WoW has no real isolation between addons. An addon that loads first can wrap the
-- shared globals a seed passes through (table.concat, string functions, tostring)
-- and log it when a key is made or used, and any addon's own PLAYER_LOGOUT handler
-- that runs after F.RestoreKeys can copy the seeds into its own saved data. The
-- recovery for a key that may have leaked is /bilgewater rotate-key revoke (Keys.lua),
-- then /bilgewater deny for anything the old key signed that you didn't (Board.lua).
--
-- Why a crash can't lose a key: WoW writes SavedVariables only on a clean logout,
-- /reload or quit (after PLAYER_LOGOUT). A crash or disconnect writes nothing, so
-- the file on disk keeps the copy (seed included) from the last clean save.
-- The only way the file is written is through PLAYER_LOGOUT, which puts them back.
local vault = {}       -- name -> { seed = hex, nextSeed = hex }
local loadedNext = {}  -- names whose pending key was read from disk (it's saved)

local SECRET_FIELDS = { "seed", "nextSeed" }

-- Move every secret out of the saved table (safe to call again: it only moves what's there).
function F.HideKeys()
  local keys = ns.db and ns.db.keys
  if type(keys) ~= "table" then return end
  for name, k in pairs(keys) do
    if type(k) == "table" then
      for _, f in ipairs(SECRET_FIELDS) do
        local s = k[f]
        if type(s) == "string" and #s == 64 then
          vault[name] = vault[name] or {}
          vault[name][f] = s
          if f == "nextSeed" then loadedNext[name] = true end
        end
        k[f] = nil
      end
    end
  end
end

-- Put them back (PLAYER_LOGOUT: WoW writes the file right after).
function F.RestoreKeys()
  local db = BilgewaterCasinoDB
  if type(db) ~= "table" then return end
  db.keys = type(db.keys) == "table" and db.keys or {}
  for name, v in pairs(vault) do
    local k = db.keys[name]
    if type(k) ~= "table" then k = {} db.keys[name] = k end
    for _, f in ipairs(SECRET_FIELDS) do
      if v[f] then k[f] = v[f] end
    end
  end
end

-- A character's secret (field "seed" or "nextSeed"), wherever it is right now.
local function secret(name, f)
  local v = vault[name]
  if v and v[f] then return v[f] end
  -- something put a seed straight into the table (an older build sharing the file,
  -- or the test harness): take it into the vault
  local k = ns.db and ns.db.keys and ns.db.keys[name]
  if type(k) == "table" and type(k[f]) == "string" and #k[f] == 64 then
    F.HideKeys()
    return vault[name] and vault[name][f]
  end
end
F.SeedFor = function(name) return secret(name, "seed") end

local function setSecret(name, f, s)
  vault[name] = vault[name] or {}
  vault[name][f] = s
end

-- Our own logout handler, on its own frame and registered at load, so nothing else
-- running at logout (another file's handler, another addon's error) can stop it.
if CreateFrame then
  local kf = CreateFrame("Frame")
  kf:RegisterEvent("PLAYER_LOGOUT")
  kf:SetScript("OnEvent", function() F.RestoreKeys() end)
end

---------------------------------------------------------------------------
-- Entropy for long-lived keys (issue #14)
---------------------------------------------------------------------------
-- Round secrets are fine with entropyString(): commit-reveal protects them. A
-- signing key lives for months, so its seed also mixes in a pool stirred for the
-- first minute after login with frame timings (debugprofilestop has sub-ms
-- resolution and jitters every frame), the cursor, and a few things that differ
-- per player and per moment: the character's GUID, gold, memory use and table
-- addresses.
local function memUse() local ok, n = pcall(collectgarbage, "count") return ok and n or 0 end
local pool = sha256("BILGEWATER-POOL|" .. entropyString())
local stirs = 0
local function stir(extra)
  local x, y = 0, 0
  if GetCursorPosition then x, y = GetCursorPosition() end
  pool = sha256(table.concat({ pool, tostring(debugprofilestop and debugprofilestop() or 0), tostring(x), tostring(y),
    tostring(GetTime and GetTime() or 0), tostring(memUse()), tostring({}), tostring(extra or "") }, "|"))
  stirs = stirs + 1
end
if CreateFrame then
  local ef, left = CreateFrame("Frame"), 60
  ef:SetScript("OnUpdate", function(self, dt)
    stir(dt)
    left = left - (tonumber(dt) or 1)
    if left <= 0 then self:SetScript("OnUpdate", nil) end
  end)
end

-- A fresh 64-hex seed for a signing key.
function F.NewKeySeed()
  stir(table.concat({ tostring(UnitGUID and UnitGUID("player") or ""), tostring(GetMoney and GetMoney() or 0),
    tostring(time and time() or 0), stirs }, ":"))
  return sha256(table.concat({ "BILGEWATER-KEYSEED", pool, entropyString(), F.NewSecret(), F.NewSecret() }, "|"))
end
F.Stir = stir

local myKey
-- This character's key (made the first time it's needed, kept in saved data).
function F.MyKey()
  local me = ns.Me()
  if myKey and myKey.me == me then return myKey.key, myKey.hex end
  local E = ns.Ed25519
  ns.db.keys = ns.db.keys or {}
  local k = ns.db.keys[me]
  if type(k) ~= "table" then k = {} ns.db.keys[me] = k end
  local seed = secret(me, "seed")
  if not seed then
    seed = F.NewKeySeed()
    setSecret(me, "seed", seed)
    k.made, k.guid = time(), UnitGUID and UnitGUID("player") or nil
  end
  local key = E.KeyFromSeed(E.FromHex(seed))
  k.pk = E.ToHex(key.pk)
  myKey = { me = me, key = key, hex = k.pk }
  return key, k.pk
end

-- The key /bilgewater rotate-key made and that waits to take over (nil if none).
-- saved: it was read back from the saved file, so a crash can no longer lose it.
function F.NextKey()
  local me = ns.Me()
  local seed = secret(me, "nextSeed")
  if not seed then return nil end
  local key = ns.Ed25519.KeyFromSeed(ns.Ed25519.FromHex(seed))
  return key, ns.Ed25519.ToHex(key.pk), loadedNext[me] == true
end

function F.MakeNextKey()
  local me = ns.Me()
  setSecret(me, "nextSeed", F.NewKeySeed())
  loadedNext[me] = nil
  local _, pk = F.NextKey()
  local k = ns.db.keys[me]
  if k then k.nextPk, k.nextMade = pk, time() end
  return pk
end

function F.DropNextKey()
  local me = ns.Me()
  if vault[me] then vault[me].nextSeed = nil end
  loadedNext[me] = nil
  local k = ns.db.keys and ns.db.keys[me]
  if k then k.nextPk, k.nextMade = nil, nil end
end

-- The waiting key takes over: the old secret is forgotten (it can only sign the handover,
-- which is done by now).
function F.PromoteNextKey()
  local me = ns.Me()
  local nextSeed = secret(me, "nextSeed")
  if not nextSeed then return nil end
  local _, oldPk = F.MyKey()
  setSecret(me, "seed", nextSeed)
  vault[me].nextSeed = nil
  loadedNext[me] = nil
  myKey = nil
  local k = ns.db.keys[me]
  k.nextPk, k.nextMade = nil, nil
  k.made = time()
  k.retired = k.retired or {}
  table.insert(k.retired, { pk = oldPk, t = time() })
  while #k.retired > 10 do table.remove(k.retired, 1) end
  local _, pk = F.MyKey()
  return pk, oldPk
end

-- Sign with a given key (the handover is signed by both the old and the new key).
function F.SignWith(key, text) return ns.Ed25519.ToHex(ns.Ed25519.Sign(key, text)) end

function F.SignHex(text)
  local key = F.MyKey()
  return ns.Ed25519.ToHex(ns.Ed25519.Sign(key, text))
end

local function isHex(s, len) return type(s) == "string" and #s == len and not s:find("[^0-9a-f]") end

-- A signature check costs about 20 ms. Keep them off the frames where the reels
-- start: the UI marks those moments busy and checks wait until they pass.
F.BUSY = 0.3
function F.MarkBusy(sec)
  if not GetTime then return end
  F.busyUntil = math.max(F.busyUntil or 0, GetTime() + (sec or F.BUSY))
end
function F.WhenQuiet(fn)
  local wait = GetTime and (F.busyUntil or 0) - GetTime() or 0
  if wait > 0 and C_Timer then C_Timer.After(wait, fn) else fn() end
end

function F.VerifyHex(pkHex, text, sigHex)
  if not isHex(pkHex, 64) or not isHex(sigHex, 128) then return false end
  local E = ns.Ed25519
  -- a malformed key or signature from the network must never raise an error
  local ok, good = pcall(E.Verify, E.FromHex(pkHex), text, E.FromHex(sigHex))
  return ok and good and true or false
end

-- A character name as it appears on the wire: "Name-Realm", nothing odd in it.
-- The realm part can be empty: WoW: Forever reports no realm name, so names there are "Name-".
-- "Name-Realm", "Name-" (older builds on WoW: Forever), or "First Surname"
-- (WoW: Forever, which has no realm; see ns.FullName).
function F.ValidName(s)
  return type(s) == "string" and #s <= 64 and (s:find("^[^%s|~/#:%-]+%-[^%s|~/#:]*$") ~= nil
    or s:find("^[^%s|~/#:%-]+ [^%s|~/#:%-]+$") ~= nil)
end

-- Other players' keys, pinned the first time they're seen.
-- Returns "new", "same", "changed", or nil for something that isn't a key.
-- relayed: the key came from a third player (Bilgewater Net), not from its owner.
-- A relayed key never replaces one we already hold.
-- Keys passed on by a third player cost that player nothing to make up: one character can
-- answer our key questions for any number of invented names. So only so many are kept, and
-- when that's full the oldest one nothing of ours depends on makes room (security audit,
-- 2026-12-18). Keys we had from their owners first-hand are never dropped.
F.MAX_RELAYED_PINS = 200
local function pinNeeded(name, p)
  if not p.relayed or p.changes or p.pending or p.contested or p.unlinked or p.replaced then return true end
  local d = ns.db
  return (d.house and d.house.accounts and d.house.accounts[name]) or (d.house and d.house.proofs and d.house.proofs[name])
    or (d.hostStats and d.hostStats[name]) or (d.myClaims and d.myClaims[name]) or (d.session and d.session.partner == name) or false
end
local function roomForRelayed(pins)
  local n, oldest, oldestAt = 0, nil, nil
  for name, p in pairs(pins) do
    if p.relayed then
      n = n + 1
      if not pinNeeded(name, p) and (not oldestAt or (p.first or 0) < oldestAt) then oldest, oldestAt = name, p.first or 0 end
    end
  end
  if n < F.MAX_RELAYED_PINS then return true end
  if not oldest then return false end
  pins[oldest] = nil
  return true
end

function F.PinKey(name, pkHex, relayed)
  if not isHex(pkHex, 64) then return nil end
  ns.db.pins = ns.db.pins or {}
  local p = ns.db.pins[name]
  if relayed and not p and not roomForRelayed(ns.db.pins) then
    if ns.Log then ns.Log("A player passed on a key for %s, but this client already keeps %d keys it didn't get from their owners. Not kept.", name, F.MAX_RELAYED_PINS) end
    return nil
  end
  -- two handovers signed by the same old key (Keys.lua): the key the character shows us
  -- themselves (the server stamps who sent it) settles which one is theirs
  if p and p.contested and not relayed and ns.Keys then
    ns.Keys.Resolve(name, pkHex)
    return "same"
  end
  if not p or not p.pk then
    p = p or { first = time() }
    p.pk, p.relayed = pkHex, relayed and true or nil
    ns.db.pins[name] = p
    ns.Log("Signing key for %s%s: %s", name, relayed and " (passed on by another player)" or "", pkHex)
    return "new"
  end
  if p.pk == pkHex then
    if not relayed then
      p.relayed = nil
      -- they showed us the key we hold, so a handover passed on to some other key isn't theirs
      if p.pending then p.pending = nil if ns.Fire then ns.Fire("KEYS_CHANGED", name) end end
    end
    return "same"
  end
  -- a handover to this key that reached us second-hand (Keys.lua, #45): the character
  -- showing it to us themselves makes it first-hand, linked to the old key
  if not relayed and p.pending and p.pending[pkHex] and ns.Keys then
    local st = ns.Keys.FromPending(name, pkHex)
    if p.pk == pkHex then return st == "contested" and "changed" or "same" end
  end
  if relayed then
    ns.Log("A player passed on a key for %s that doesn't match the one you hold; ignored.", name)
    return "conflict"
  end
  if p.relayed then
    -- the owner's own key beats one a third player passed on; that one may have been a fake
    p.replaced = p.replaced or {}
    table.insert(p.replaced, { old = p.pk, new = pkHex, t = time() })
    while #p.replaced > 5 do table.remove(p.replaced, 1) end
    ns.Log("Signing key for %s now comes from %s directly: %s (the key passed on earlier, %s, was wrong).", name, name, pkHex, p.pk)
    p.pk, p.relayed = pkHex, nil
    return "new"
  end
  p.changes = p.changes or {}
  table.insert(p.changes, { old = p.pk, new = pkHex, t = time() })
  ns.Log("SIGNING KEY CHANGED for %s: was %s, now %s", name, p.pk, pkHex)
  p.pk = pkHex
  -- no handover signed by the old key (yet): shown as "new key, unverified". Debts signed
  -- under the old key still count (F.WasKey); a handover arriving later links the two.
  p.unlinked = time()
  ns.Print("|cffff8040%s is signing with a different key than before.|r Their older signed records still check out under the old key. (Reinstalling or a new computer also does this.)", ns.ShortName(name))
  return "changed"
end

-- A character's permanent ID, read straight from the game when they're your
-- target, in your group or trading with you (never taken from a message).
-- Same name with a new ID means the old character was deleted and remade:
-- their history doesn't carry over to the new one.
function F.PinGuid(name, guid)
  if type(guid) ~= "string" or not guid:find("^Player%-") or not ns.db then return nil end
  local d = ns.db
  local known = (d.pins and d.pins[name]) or (d.hostStats and d.hostStats[name]) or (d.house and d.house.accounts[name])
    or (d.session and d.session.partner == name)
  if not known then return nil end
  d.pins = d.pins or {}
  local p = d.pins[name] or { first = time() }
  d.pins[name] = p
  if not p.guid then
    p.guid = guid
    ns.Log("Character ID for %s: %s", name, guid)
    return "new"
  end
  if p.guid == guid then return "same" end
  local old = p.guid
  p.guidChanges = p.guidChanges or {}
  table.insert(p.guidChanges, { old = old, new = guid, t = time() })
  p.guid = guid
  ns.Log("DIFFERENT CHARACTER: %s now has character ID %s (was %s). The old character was deleted or renamed.", name, guid, old)
  ns.Print("|cffff4040%s is a different character from the %s you dealt with before|r (same name, new character). Their history doesn't carry over.", ns.ShortName(name), ns.ShortName(name))
  if d.hostStats and d.hostStats[name] then
    d.hostStats[name .. "#" .. old] = d.hostStats[name]
    d.hostStats[name] = { first = time(), deposited = 0, paid = 0, payouts = 0, guid = guid }
  end
  ns.Fire("CHARACTER_CHANGED", name)
  return "changed"
end

-- The key we hold for a character, and whether it came from them directly
-- (a session, or their own whisper). A key passed on by a third player can
-- move records around the network but never confirms a debt or a payment.
-- While two handovers fight over a character's key (Keys.lua) nothing counts as first-hand.
function F.PinnedKey(name)
  local p = ns.db and ns.db.pins and ns.db.pins[name]
  if not p or not p.pk then return nil, false end
  return p.pk, not p.relayed and not p.contested
end

-- Was pk a key this character signed with before (one we had from them first-hand)?
-- A host that reinstalls gets a new key; debts signed under the old one still count.
function F.WasKey(name, pk)
  local p = ns.db and ns.db.pins and ns.db.pins[name]
  for _, c in ipairs(p and p.changes or {}) do if c.old == pk then return true end end
  return false
end

-- A key change never changes what an earlier signature proves (owner, 2026-12-09, #44):
-- every key a character has had (F.WasKey) keeps verifying what it signed, for good,
-- revoke included. A character who says an old key was stolen denies the SPECIFIC
-- records they didn't sign (Board.lua, /bilgewater deny), and those show as disputed,
-- with both sides' word. There is deliberately no "revoked at" time: a time the
-- character signs could be backdated to cancel a payment they really received.

-- A short note on a character's signing key for lists and the debt board ("" if nothing to say).
F.ROTATED_SHOW = 7 * 86400
F.UNLINKED_SHOW = 30 * 86400
function F.KeyNote(name)
  local p = ns.db and ns.db.pins and ns.db.pins[name]
  if not p then return "" end
  local t = time()
  if p.contested then return "signing key contested" end
  if p.pending and next(p.pending) then return "key change pending, unconfirmed" end
  if p.unlinked and t - p.unlinked < F.UNLINKED_SHOW then return "new key, unverified" end
  if p.rotatedAt and t - p.rotatedAt < F.ROTATED_SHOW then
    return p.lastMode == "revoke" and "replaced a leaked key" or "rotated key"
  end
  return ""
end

function F.VerifyLink(revealed, previous)
  return type(revealed) == "string" and sha256(revealed) == previous
end

-- Deterministic stream of floats in [0,1) built from both secrets.
-- Both clients build the same stream and therefore the same spin.
function F.Stream(hostSeed, playerSecret, nonce)
  local counter, pos = 0, 9
  local words = {}
  return function()
    if pos > 8 then
      counter = counter + 1
      local h = sha256(hostSeed .. ":" .. playerSecret .. ":" .. tostring(nonce) .. ":" .. counter)
      for i = 1, 8 do
        local p = i * 8 - 7
        words[i] = tonumber(h:sub(p, p + 3), 16) * 65536.0 +tonumber(h:sub(p + 4, p + 7), 16)
      end
      pos = 1
    end
    local v = words[pos]
    pos = pos + 1
    return v / 4294967296
  end
end

return F
