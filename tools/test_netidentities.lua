-- Made-up Bilgewater Net identities (security audit, 2026-12-18). When we ask whoever passed
-- a record on for its author's key, they can answer with a key of their own for any name,
-- real or invented. One character can so mint as many "characters" as it likes. Their keys
-- are kept only up to a cap, never count as first-hand, can't put pairs on the leaderboard,
-- are evicted first when the net store is full, and their unconfirmed claims don't stay forever.
-- lua5.1 run51.lua test_netidentities.lua   (or node run.js test_netidentities.lua)
local T = dofile("harness.lua")
local check, run = T.check, T.run
local function pump() T.pump() T.run(0.5, true) end

local obs = T.newClient("Ozzie", 10000)
local mal = T.newClient("Mallow", 10000)
local real = T.newClient("Realo", 10000)
for _, x in ipairs(T.list) do x.house().open = false x.fire("PLAYER_LOGIN") end
run(10)
local E = obs.ns.Ed25519
local N = obs.ns.Net
local function whisper(to, text, from) to.fire("CHAT_MSG_ADDON", "BWCASINO", text, "WHISPER", from) end
local function send(text)
  if #text <= 250 then return whisper(obs, text, mal.name) end
  local n = math.ceil(#text / 220)
  local id = ("%04x"):format(math.random(0, 65535))
  for i = 1, n do whisper(obs, ("NX|%s|%d|%d|%s"):format(id, i, n, text:sub((i - 1) * 220 + 1, i * 220)), mal.name) end
end

-- Mallow invents a character: its own key, a signed record, and an answer to the key question
local keys = {}
local function mint(name, kind, body, ttl)
  local key = keys[name]
  if not key then
    key = E.KeyFromSeed(E.FromHex(obs.ns.sha256("seed:" .. name)))
    keys[name] = key
  end
  local now = N.Clock()
  local seq, exp = now, now + (ttl or 20 * 86400)
  local text = table.concat({ "BILGEWATER-NET", name, kind, ("%.0f"):format(seq), ("%.0f"):format(exp), body }, "|")
  local sig = E.ToHex(E.Sign(key, text))
  send(table.concat({ "NR", "1", name, kind, ("%.0f"):format(seq), ("%.0f"):format(exp), body, sig }, "|"))
  send("NK|" .. name .. "|" .. E.ToHex(key.pk))
  pump()
end
local function letter(i) return string.char(64 + (i - 1) % 26 + 1) .. string.char(97 + math.floor((i - 1) / 26)) end

print("1. a made-up character gets in, but only as a passed-on key")
mint("Fakeaa Nobody", "host", "4~0~vault~0~0")
local pk, direct = obs.ns.Fair.PinnedKey("Fakeaa Nobody")
check(pk and not direct, "pinned as passed on, not first-hand")
check(obs.ns.hostsFound and obs.ns.hostsFound["Fakeaa Nobody"], "(its open-house record is shown, as before)")

print("2. passed-on keys are capped; the oldest nothing depends on makes room")
obs.ns.Fair.MAX_RELAYED_PINS = 12
for i = 1, 30 do
  mint("Fake" .. letter(i) .. " Nobody", "host", "4~0~vault~0~0")
  if i % 10 == 0 then run(61) end -- (60 net messages a sender a minute)
end
local relayed = 0
for _, p in pairs(obs.db().pins) do if p.relayed then relayed = relayed + 1 end end
check(relayed <= 12, "passed-on keys kept: " .. relayed)
check(obs.db().pins[real.name] == nil or not obs.db().pins[real.name].relayed, "(no real key touched)")
-- a passed-on key for a host we hold gold with is never dropped
obs.db().hostStats = obs.db().hostStats or {}
obs.db().hostStats["Fakeqq Nobody"] = { spins = 1 }
mint("Fakeqq Nobody", "host", "4~0~vault~0~0")
for i = 31, 50 do mint("Fake" .. letter(i) .. " Nobody", "host", "4~0~vault~0~0") if i % 10 == 0 then run(61) end end
check(obs.db().pins["Fakeqq Nobody"], "a passed-on key we have a table record for stays")

print("3. made-up keys don't count as first-hand peers at the next login")
N.Bootstrap()
local trusted = 0
for name, e in pairs(N.DB().peers) do if N.TRUSTED[e.src] and name:find("Nobody") and name ~= "Fakeqq Nobody" then trusted = trusted + 1 end end
check(trusted == 0, "made-up characters trusted as peers: " .. trusted)

print("4. a made-up house and player can't put a pair on the leaderboard")
run(61)
local LB = obs.ns.Leaderboard
mint("Fakeyy Housey", "lbh", "2~Fakezz Playery:0:50:40:4000000:9000000:5000000", 6 * 3600)
mint("Fakezz Playery", "lb", "2~on~Fakeyy Housey:0:50:40:4000000:9000000:5000000", 6 * 3600)
check(LB.agreed["Fakeyy Housey\nFakezz Playery"], "(both records arrived and match)")
local shown = false
for _, row in ipairs(LB.Rows("net")) do if row.origin == "Fakezz Playery" then shown = true end end
check(not shown, "the pair isn't on the board")
-- the same pair counts once both keys come from the characters themselves
obs.db().pins["Fakeyy Housey"].relayed, obs.db().pins["Fakezz Playery"].relayed = nil, nil
shown = false
for _, row in ipairs(LB.Rows("net")) do if row.origin == "Fakezz Playery" then shown = true end end
check(shown, "with first-hand keys the pair shows (the matching rule itself is unchanged)")

print("5. a full net store drops made-up records first")
N.MAX_RECORDS = 6
local rr = real.ns.Net.Publish("host", "4~0~vault~0~0", 900)
pump() run(2) pump()
-- (Realo whispers Ozzie its key itself: first-hand)
whisper(obs, ("NR|1|%s|host|%.0f|%.0f|%s|%s"):format(real.name, rr.seq, rr.exp, rr.body, rr.sig), real.name)
whisper(obs, "NK|" .. real.name .. "|" .. select(2, real.ns.Fair.MyKey()), real.name)
pump()
check(N.DB().latest[real.name .. "/host"], "Realo's 15-minute record is kept")
N.Tidy()
check(N.DB().latest[real.name .. "/host"], "after tidying a full store, Realo's record is still there")
local n = 0
for _ in pairs(N.DB().records) do n = n + 1 end
check(n <= 6, "store back to its cap: " .. n)

print("6. an unconfirmed claim against a host that never answers doesn't stay forever")
local B = obs.ns.Board
local hostKey = E.KeyFromSeed(E.FromHex(obs.ns.sha256("seed:host")))
local hpk = E.ToHex(hostKey.pk)
local st = E.ToHex(E.Sign(hostKey, obs.ns.Fair.Statement("Ghost Hostly", "Fakeab Nobody", 3, "abcd", 500000)))
local body = table.concat({ "3", "abcd", "500000", st, hpk, ("%.0f"):format(N.Clock()), "0", "500000", "1", "" }, "~")
mint("Fakeab Nobody", "owed:Ghost Hostly", body, 86400)
local c = obs.db().board.claims["Fakeab Nobody/Ghost Hostly"]
check(c and B.Status(c) == "unconfirmed", "kept as unconfirmed: " .. tostring(c and B.Status(c)))
c.exp = N.Clock() - 1 -- the player stopped renewing it
B.Tidy()
check(obs.db().board.claims["Fakeab Nobody/Ghost Hostly"] == nil, "gone once it expires")

print("test_netidentities PASSED")
