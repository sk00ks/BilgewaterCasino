-- Bilgewater Net: an open house reaches every addon user through a sparse web
-- of contacts (no guild, no channel), duplicates are dropped, forgeries are
-- rejected, latecomers catch up, and floods are cut off.
-- node run.js test_net.lua
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run
local GOLD = 10000

local host = T.newClient("Hobart", 5000 * GOLD)
local P = {}
for i = 1, 12 do P[i] = T.newClient("P" .. i, 100 * GOLD) end
for _, c in ipairs(P) do c.house().open = false end -- only Hobart hosts here
for _, x in ipairs(T.list) do x.fire("PLAYER_LOGIN") end
run(10)
local HOST = host.name

-- who knows whom: the host knows two players; each player knows its two
-- neighbours and one player further along (as if they'd played together)
local function know(x, y) x.ns.Net.AddPeer(y.name, "test") end
know(host, P[1]) know(host, P[2])
for i = 1, 12 do
  if P[i - 1] then know(P[i], P[i - 1]) end
  if P[i + 1] then know(P[i], P[i + 1]) end
  know(P[i], P[(i + 4) % 12 + 1])
end

local function reached(list)
  local n = 0
  for _, c in ipairs(list) do
    local h = c.ns.hostsFound and c.ns.hostsFound[HOST]
    if h and h.net then n = n + 1 end
  end
  return n
end

print("1. a house opens: everyone hears, through other players")
run(15) -- (presence records from login settle first)
local base = {}
for i, c in ipairs(P) do base[i] = { c.ns.Net.stats.accepted, c.ns.Net.stats.duplicates, c.ns.Net.stats.forwarded } end
host.ns.SetHouseOpen(true)
run(30)
check(reached(P) == 12, "all 12 players see the open house (" .. reached(P) .. ")")
local h = P[9].ns.hostsFound[HOST]
check(h.free == host.house().seats and h.games:find("kettles") and h.maxBet > 0, "with its free seats, games and max bet")
local dup, acc, sent = 0, 0, 0
for i, c in ipairs(P) do
  acc = acc + c.ns.Net.stats.accepted - base[i][1]
  dup = dup + c.ns.Net.stats.duplicates - base[i][2]
  sent = sent + c.ns.Net.stats.forwarded - base[i][3]
end
check(acc == 12, "each player took the record exactly once")
check(dup > 0, "copies that arrived twice were dropped (" .. dup .. ")")
check(sent <= 12 * host.ns.Net.FANOUT, "bounded traffic: " .. sent .. " forwards for 12 players")

print("2. a forged record is rejected")
do
  local f = P[5]
  local seq = os.time() + 100
  local body = "9~999999~kettles~0"
  local text = table.concat({ "BILGEWATER-NET", HOST, "host", ("%.0f"):format(seq), ("%.0f"):format(seq + 900), body }, "|")
  local sig = f.ns.Fair.SignHex(text) -- signed with P5's key, not the host's
  f.ns.SendRaw(table.concat({ "NR", 1, HOST, "host", ("%.0f"):format(seq), ("%.0f"):format(seq + 900), body, sig }, "|"), "WHISPER", P[6].name)
  run(5)
  check(P[6].ns.Net.stats.bad == 1, "P6 drops it: the signature isn't the host's")
  check(P[6].ns.hostsFound[HOST].free ~= 9, "and keeps the real record")
end

print("3. someone who was offline catches up on login")
do
  local q = T.newClient("Late", 50 * GOLD)
  q.house().open = false
  q.ns.Net.AddPeer(P[7].name, "test")
  q.fire("PLAYER_LOGIN")
  run(20)
  check(q.ns.hostsFound[HOST] and q.ns.hostsFound[HOST].net, "a newcomer who knows one player gets the open house")
  check(q.db().pins[HOST] and not q.db().pins[HOST].relayed, "with the host's key asked from the host itself")
end

print("4. closing the house spreads too, around an offline player")
P[3].offline = true
host.ns.SetHouseOpen(false)
run(30)
local others = {}
for i, c in ipairs(P) do if i ~= 3 then others[#others + 1] = c end end
check(reached(others) == 0, "every online player dropped the house")
local noticed = false
for _, c in ipairs(T.list) do if c.ns.Net.IsOffline(P[3].name) then noticed = true end end
check(noticed, "whoever tried P3 marked them offline for a while")
P[3].offline = false

print("5. a flood from one player is cut off")
do
  for i = 1, 100 do
    P[8].ns.SendRaw(("NR|1|Ghost-Realm|host|%d|%d|x|%s"):format(os.time() + i, os.time() + 900 + i, string.rep("0", 128)), "WHISPER", P[9].name)
  end
  run(3)
  -- the message gate (Core.lua) cuts a flooding stranger off first; the net's own allowance backs it up
  local cut = P[9].ns.Net.stats.dropped + P[9].ns.Gate.stats.dropped
  check(cut >= 40, "P9 dropped everything past its allowance (" .. cut .. ")")
end

print("6. stale and junk messages do nothing")
do
  local before = P[10].ns.Net.stats.accepted
  P[11].ns.SendRaw("NR|1|" .. HOST .. "|host|5|10|old|" .. string.rep("0", 128), "WHISPER", P[10].name)
  P[11].ns.SendRaw("NR|nonsense", "WHISPER", P[10].name)
  P[11].ns.SendRaw("NX|zz|1|99|x", "WHISPER", P[10].name)
  run(3)
  check(P[10].ns.Net.stats.accepted == before, "expired, broken and oversized messages ignored")
end

print("7. a fake key passed on for the host can't frame or impersonate them")
do
  local N2 = T.newClient("Newbie", 50 * GOLD)
  N2.house().open = false
  N2.fire("PLAYER_LOGIN")
  run(10)
  local mal = P[4]
  local malPk = select(2, mal.ns.Fair.MyKey())
  local realPk = select(2, host.ns.Fair.MyKey())
  local rec
  for _, r in pairs(mal.db().net.records) do if r.origin == HOST then rec = r end end
  assert(rec, "P4 holds a host record")
  host.offline = true
  local honest = mal.ns.NetHandlers["NK?"]
  mal.ns.NetHandlers["NK?"] = function() end -- P4's doctored client: no honest answer
  mal.ns.SendRaw(table.concat({ "NR", 1, rec.origin, rec.kind, ("%.0f"):format(rec.seq), ("%.0f"):format(rec.exp), rec.body, rec.sig }, "|"), "WHISPER", N2.name)
  run(2)
  mal.ns.SendRaw("NK|" .. HOST .. "|" .. malPk, "WHISPER", N2.name) -- answers the key request with its own key
  run(2)
  local pk, direct = N2.ns.Fair.PinnedKey(HOST)
  check(pk == malPk and not direct, "Newbie holds the fake key, marked as passed on")
  check(not N2.db().net.records[rec.id], "the real record doesn't check out under it, so it waits")
  local unasked = T.newClient("Bystander", 50 * GOLD)
  unasked.fire("PLAYER_LOGIN")
  run(5)
  mal.ns.SendRaw("NK|" .. HOST .. "|" .. malPk, "WHISPER", unasked.name)
  run(2)
  check(not unasked.ns.Fair.PinnedKey(HOST), "a key nobody asked for is ignored")
  mal.ns.NetHandlers["NK?"] = honest
  -- P4 makes up a debt: "the host signed that I'm owed 1000g", signed with P4's own key
  local st = mal.ns.Fair.Statement(HOST, mal.name, 5, string.rep("a", 64), 1000 * GOLD)
  local keep = mal.db().net.peers
  mal.db().net.peers = { [N2.name] = { seen = os.time() } } -- send it straight to Newbie
  mal.ns.Board.PublishClaim(HOST, { lc = 5, lh = string.rep("a", 64), bal = 1000 * GOLD, sig = mal.ns.Fair.SignHex(st), hostPk = malPk, asked = os.time() - 9 * 86400 })
  mal.db().net.peers = keep
  run(5)
  local fc = N2.db().board and N2.db().board.claims[mal.name .. "/" .. HOST]
  check(fc and N2.ns.Board.Status(fc) == "unconfirmed" and N2.ns.Board.ForHost(HOST).owed == 0,
    "the made-up debt is only unconfirmed: the key behind it wasn't the host's own")
  host.offline = false
  run(35)
  N2.ns.Net.AskKey(HOST)
  run(5)
  pk, direct = N2.ns.Fair.PinnedKey(HOST)
  check(pk == realPk and direct, "the host's own answer replaces the fake key")
  check(not table.concat(N2.out, " "):find("different key"),"without blaming the host for changing keys")
  check(N2.db().net.records[rec.id], "the waiting record now checks out and is kept")
  local fst, fowed = N2.ns.Board.Status(fc)
  check((fst == "invalid" or fst == "other key") and fowed == 0, "and the made-up debt is shown under a key the host never used, not counted (" .. fst .. ")")
end

print("ALL NET TESTS PASSED")
