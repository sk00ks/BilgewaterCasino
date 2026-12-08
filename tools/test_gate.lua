-- The inbound message gate (issue #12, Core.lua ns.Admit) under the heaviest traffic real
-- play makes, with the clock running: 8 seats spinning flat out, every seat re-syncing
-- at once after a reload, an 8-seat Deathroll, a dispute-sized burst from a seated
-- player, and a big Bilgewater Net catch-up. No table message may be dropped, and real
-- play shouldn't even be delayed. Then a griefer floods the house during play: cut
-- off, while the seated players don't notice.
-- node run.js test_gate.lua
local T = dofile("harness.lua")
T.realGateLimits = true
local check, run, pump = T.check, T.run, T.pump
local GOLD = 10000

local host = T.newClient("Grizzle", 20000 * GOLD)
host.fire("PLAYER_LOGIN")
host.house().seats = 8
local G = host.ns.Gate
local players = {}
local function seatPlayer(name)
  local p = T.newClient(name, 300 * GOLD)
  p.fire("PLAYER_LOGIN")
  T.trade(p, host)
  p.env.SlashCmdList.BILGEWATERCASINO("play Grizzle")
  pump()
  host.ns.HouseSeat(p.name)
  pump()
  p.ns.RequestDeposit(100 * GOLD)
  pump() run(0.3, true)
  T.completeTrade()
  pump()
  players[#players + 1] = p
  return p
end
for _, n in ipairs({ "Pitboss", "Sprocket", "Gizmo", "Nixxa", "Rivvet", "Kezzle", "Boomer", "Fizzik" }) do seatPlayer(n) end
check(#players == 8, "eight players seated with 100g each")
for _, c in ipairs(T.list) do c.ns.Net.AddPeer(host.name, "test") end

local function totals()
  local d, x = 0, 0
  for _, c in ipairs(T.list) do d, x = d + c.ns.Gate.stats.delayed, x + c.ns.Gate.stats.dropped end
  return d, x
end
local function agree()
  for _, p in ipairs(players) do
    local s, a = p.session(), host.acct(p)
    if s.balance ~= a.balance or s.lh ~= a.lh then return false, p.short end
  end
  return true
end

print("1. 8 seats spinning flat out (a spin each every half second, about 4x autospin)")
local spun = 0
for _ = 1, 40 do
  for _, p in ipairs(players) do
    local list = p.ns.AllowedBets(p.session(), "kettles")
    if list[1] and p.ns.Spin(list[1], "kettles") then spun = spun + 1 end
  end
  pump()
  run(0.5, true)
end
run(3, true)
local d, x = totals()
check(spun >= 300, spun .. " spins played")
check(agree(), "every seat's books agree with the house")
check(d == 0 and x == 0, "nothing delayed, nothing dropped on any client")
local realPeak = G.stats.peakUse
print(("  (busiest sender used %d of a %d-message allowance)"):format(realPeak, G.TIERS.table.burst))

print("2. the host reloads: all 8 seats re-sync at the same moment")
for _, p in ipairs(players) do p.session().seated = nil end
for _, p in ipairs(players) do p.ns.Resume() end
pump()
run(5, true)
local all = true
for _, p in ipairs(players) do if not p.session().seated then all = false end end
d, x = totals()
check(all and agree(), "everyone is seated again with matching books")
check(d == 0 and x == 0, "nothing delayed, nothing dropped")

print("3. an 8-seat Deathroll: every commit and reveal at once")
host.env.SlashCmdList.BILGEWATERCASINO("pit rake 0")
for _, p in ipairs(players) do p.ns.Pit.Ask() end
pump()
players[1].ns.Pit.Open("last", 10000, 1 * GOLD, 8)
pump()
for i = 2, 8 do players[i].ns.Pit.Join() end -- all joins in the same instant
pump()
run(5, true)
local v = players[5].ns.Pit.view
check(v and v.result and #v.lock == 8, "eight seats locked and played")
check(agree(), "books agree after the round")
d, x = totals()
check(d == 0 and x == 0, "nothing delayed, nothing dropped")

print("4. a seated player sends 1000 messages at once (far past any book swap): delayed, never dropped")
local got, inOrder, last = 0, true, 0
local D = host.ns.Dispute
local real = D.OnMessage
D.OnMessage = function(prefix, text, channel, sender)
  local n = tonumber(text:match("^ZZ|(%d+)$"))
  if n then
    got = got + 1
    if n ~= last + 1 then inOrder = false end
    last = n
    return
  end
  return real(prefix, text, channel, sender)
end
for i = 1, 1000 do players[2].env.C_ChatInfo.SendAddonMessage(D.PREFIX, "ZZ|" .. i, "WHISPER", host.name) end
pump()
check(got >= 300 and got < 1000 and G.stats.delayed > 0, ("the first %d at once, the rest wait"):format(got))
run(30, true)
check(got == 1000 and inOrder, "all 1000 handled, in the order sent")
check(G.stats.dropped == 0, "none dropped")
D.OnMessage = real

print("5. a big Bilgewater Net catch-up: 12 peers we know each send 80 messages at the net's own pace")
for i = 1, 12 do host.db().pins["Peer" .. i .. "-Realm"] = { pk = host.ns.sha256("peer" .. i) } end
local before = G.stats.dropped
for i = 1, 12 do
  for k = 1, 80 do
    T.after(k / 8, function()
      host.queue = host.queue or {}
      table.insert(host.queue, { host.ns.PREFIX, "ZZNET|" .. k, "WHISPER", "Peer" .. i .. "-Realm" })
    end)
  end
end
run(15, true)
check(G.stats.dropped == before, "960 net messages, none dropped")

print("6. a griefer floods the house during play: cut off; the table doesn't notice")
local ns0 = host.ns
spun = 0
for step = 1, 20 do
  for k = 1, 250 do -- 500 junk messages a second from one character...
    host.queue = host.queue or {}
    table.insert(host.queue, { ns0.PREFIX, "NR|1|Ghost-Realm|host|1|2|x|" .. ("0"):rep(128), "WHISPER", "Griefer-Realm" })
  end
  for j = 1, 40 do -- ...and 100 a second from 40 made-up ones
    if step % 2 == 0 then table.insert(host.queue, { ns0.PREFIX, "NK?|Ghost-Realm", "WHISPER", "Bot" .. j .. "-Realm" }) end
  end
  for _, p in ipairs(players) do
    local list = p.ns.AllowedBets(p.session(), "kettles")
    if list[1] and p.ns.Spin(list[1], "kettles") then spun = spun + 1 end
  end
  pump()
  run(0.5, true)
end
run(3, true)
local b = G.stats
check(spun >= 140 and agree(), spun .. " spins played through the flood, books agree")
check(b.dropped > 4500, "the flood was dropped (" .. b.dropped .. " messages)")
check(G.Waiting() == 0, "nothing left waiting")
-- the griefer got through only its allowance: its first burst plus 4 a second
local passed = 5400 - (b.dropped - before) -- the 400 bot messages included
check(passed <= 500, "only a trickle got through: " .. passed .. " of 5400, most of them the bots' few each")
local tableDelayed = 0
for _, p in ipairs(players) do tableDelayed = tableDelayed + p.ns.Gate.stats.delayed + p.ns.Gate.stats.dropped end
check(tableDelayed == 0, "the seated players' clients never delayed or dropped anything")

print(("ALL GATE TESTS PASSED (real play peaked at %d of a %d-message allowance)"):format(realPeak, G.TIERS.table.burst))
