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
  return sha256("GALLYWIX-LEDGER|" .. tostring(host) .. "|" .. tostring(player))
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
  return table.concat({ "GALLYWIX-LEDGER-SIG", tostring(host), tostring(player), num(lc), tostring(lh), num(balance) }, "|")
end

function F.CanSign() return ns.Ed25519 ~= nil and ns.db ~= nil end

local myKey
-- This character's key (made the first time it's needed, kept in saved data).
function F.MyKey()
  local me = ns.Me()
  if myKey and myKey.me == me then return myKey.key, myKey.hex end
  local E = ns.Ed25519
  ns.db.keys = ns.db.keys or {}
  local k = ns.db.keys[me]
  if type(k) ~= "table" or type(k.seed) ~= "string" or #k.seed ~= 64 then
    k = { seed = sha256(entropyString() .. F.NewSecret() .. F.NewSecret()), made = time(),
      guid = UnitGUID and UnitGUID("player") or nil }
    ns.db.keys[me] = k
  end
  local key = E.KeyFromSeed(E.FromHex(k.seed))
  k.pk = E.ToHex(key.pk)
  myKey = { me = me, key = key, hex = k.pk }
  return key, k.pk
end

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
-- relayed: the key came from a third player (Gallywix Net), not from its owner.
-- A relayed key never replaces one we already hold.
function F.PinKey(name, pkHex, relayed)
  if not isHex(pkHex, 64) then return nil end
  ns.db.pins = ns.db.pins or {}
  local p = ns.db.pins[name]
  if not p or not p.pk then
    p = p or { first = time() }
    p.pk, p.relayed = pkHex, relayed and true or nil
    ns.db.pins[name] = p
    ns.Log("Signing key for %s%s: %s", name, relayed and " (passed on by another player)" or "", pkHex)
    return "new"
  end
  if p.pk == pkHex then
    if not relayed then p.relayed = nil end
    return "same"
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
function F.PinnedKey(name)
  local p = ns.db and ns.db.pins and ns.db.pins[name]
  if not p or not p.pk then return nil, false end
  return p.pk, not p.relayed
end

-- Was pk a key this character signed with before (one we had from them first-hand)?
-- A host that reinstalls gets a new key; debts signed under the old one still count.
function F.WasKey(name, pk)
  local p = ns.db and ns.db.pins and ns.db.pins[name]
  for _, c in ipairs(p and p.changes or {}) do if c.old == pk then return true end end
  return false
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
