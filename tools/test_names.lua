-- Two-word character names (WoW: Forever "First Last"), pasted junk and the realm
-- suffix: what we type, what we whisper and what we match must agree.  node run.js test_names.lua
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run

local host = T.newClient("Grizzle Gearbolt", 1000 * 10000)
local player = T.newClient("Nix Sparkfuse", 300 * 10000)
local guildie = T.newClient("Solo", 100 * 10000)
host.fire("PLAYER_LOGIN") player.fire("PLAYER_LOGIN") guildie.fire("PLAYER_LOGIN")
local ns = player.ns

print("0. names pass the wire check")
local V = ns.Fair.ValidName
for _, n in ipairs({ "Wife-", "Wife-Realm", "Gallywix-Area52", "Grizzle Gearbolt", "Gallywix Pitboss" }) do check(V(n), n .. " is a valid name") end
for _, n in ipairs({ "Wife", "-Realm", "a b-R", "x|y-R", "Ghost-Re~alm", string.rep("a", 70) .. "-", "a  b", "a b c", " a b" }) do
  check(not V(n), ("%q is refused"):format(n:sub(1, 20)))
end

print("1. cleaning names")
local cases = {
  { "Grizzle Gearbolt-", "Grizzle Gearbolt-Realm" },
  { "  grizzle   gearbolt  ", "Grizzle Gearbolt-Realm" },
  { "grizzle gearbolt-realm", "Grizzle Gearbolt-Realm" },
  { "Grizzle Gearbolt - Realm", "Grizzle Gearbolt-Realm" },
  { "[Grizzle Gearbolt]", "Grizzle Gearbolt-Realm" },
  { "|cff40ff40Grizzle Gearbolt|r", "Grizzle Gearbolt-Realm" },
  { "|Hplayer:Grizzle Gearbolt-Realm:42|h[Grizzle Gearbolt]|h", "Grizzle Gearbolt-Realm" },
  { "Solo", "Solo-Realm" },
  { "Grizzle Gearbolt-Aerie Peak", "Grizzle Gearbolt-AeriePeak" },
}
for _, c in ipairs(cases) do
  check(ns.FullName(c[1]) == c[2], ("%q -> %s"):format(c[1], c[2]))
end
check(ns.FullName("") == nil and ns.FullName("  -  ") == nil and ns.FullName(nil) == nil, "empty input gives no name")
check(ns.WhisperTarget("Grizzle Gearbolt-Realm") == "Grizzle Gearbolt", "same realm: whisper the bare name")
check(ns.WhisperTarget("Grizzle Gearbolt-") == "Grizzle Gearbolt", "never whisper a dangling hyphen")
check(ns.WhisperTarget("Grizzle Gearbolt-AeriePeak") == "Grizzle Gearbolt-AeriePeak", "other realm keeps Name-Realm")
check(ns.DisplayName("Grizzle Gearbolt-Realm") == "Grizzle Gearbolt" and ns.DisplayName("Grizzle Gearbolt-AeriePeak") == "Grizzle Gearbolt-AeriePeak",
  "status shows the short name on our realm, Name-Realm elsewhere")
check(ns.SameName("Grizzle Gearbolt-Realm", "grizzle gearbolt-realm") and not ns.SameName("Grizzle Gearbolt-Realm", nil), "names match whatever the case")

-- every whisper target that actually leaves this client
local sentTo = {}
local raw = player.env.C_ChatInfo.SendAddonMessage
player.env.C_ChatInfo.SendAddonMessage = function(p, msg, channel, target)
  if channel == "WHISPER" then sentTo[#sentTo + 1] = target end
  return raw(p, msg, channel, target)
end

local bounced = false
local later = T.later
T.later = function(c, event, msg, ...)
  if event == "CHAT_MSG_SYSTEM" and tostring(msg):find("No player named", 1, true) then bounced = true print("      " .. msg) end
  return later(c, event, msg, ...)
end

print("2. sit down with the name typed the way the screenshot had it")
local printed = {}
local oldPrint = ns.Print
ns.Print = function(fmt, ...) printed[#printed + 1] = fmt:format(...) return oldPrint(fmt, ...) end
player.env.SlashCmdList.BILGEWATERCASINO("play Grizzle Gearbolt-")
check(sentTo[1] == "Grizzle Gearbolt", "the seat request goes to 'Grizzle Gearbolt', no hyphen")
local asked
for _, l in ipairs(printed) do if l:find("Asked", 1, true) then asked = l end end
check(asked and asked:find("Asked Grizzle Gearbolt for", 1, true), "status line names the same player")
pump()
check(host.popups[1] and host.popups[1].which == "BILGEWATERCASINO_INVITE", "host is asked to seat Nix Sparkfuse")
host.ns.HouseSeat(player.name)
pump()
local ps, hs = player.session(), host.acct(player)
check(ps and ps.seated and ps.partner == "Grizzle Gearbolt-Realm", "player is seated at Grizzle Gearbolt-Realm")
check(hs and hs.seated, "house has Nix Sparkfuse seated")
run(120)
pump()
check(player.session() and player.session().seated and host.acct(player).seated, "still seated two minutes later")
check(not bounced, "no 'No player named' bounces")

print("2b. the house stands the player up with gold still owed")
ps.balance, hs.balance = 18900, 18900
ps.nonce = ps.nonce
host.ns.HouseUnseat(player.name, "the house stood you up")
pump()
local ps2 = player.session()
check(ps2 and ps2.seated == false, "player is unseated, the session (and its balance) stays")
check(ps2.standReason and ps2.standReason == "the house stood you up", "it knows why: " .. tostring(ps2.standReason))
player.ns.Resume()
pump()
if host.popups[#host.popups] and host.popups[#host.popups].which == "BILGEWATERCASINO_INVITE" then host.ns.HouseSeat(player.name) pump() end
check(player.session().seated and player.session().standReason == nil, "REJOIN seats them again and clears the reason")

print("3. a server that names senders without the realm")
local deliver = T.deliverOne
T.deliverOne = function(c)
  local m = c.queue and c.queue[1]
  if m and m[4] then m[4] = m[4]:gsub("%-Realm$", "") end
  return deliver(c)
end
guildie.env.SlashCmdList.BILGEWATERCASINO("play grizzle gearbolt")
pump()
local solo
for _, pp in ipairs(host.popups) do if pp.which == "BILGEWATERCASINO_INVITE" and pp ~= host.popups[1] then solo = pp end end
check(solo, "host gets Solo's request")
host.ns.HouseSeat(guildie.name)
pump()
check(guildie.session() and guildie.session().seated and guildie.session().partner == "Grizzle Gearbolt-Realm",
  "bare sender still matches the invite")
T.deliverOne = deliver

print("4. slash commands take two-word names")
local paidTo
host.ns.HousePayout = function(name, amt) paidTo = { name, amt } end
host.env.SlashCmdList.BILGEWATERCASINO("payout nix sparkfuse 25")
check(paidTo and paidTo[1] == "Nix Sparkfuse-Realm" and paidTo[2] == 25, "/bilgewater payout Nix Sparkfuse 25")
host.env.SlashCmdList.BILGEWATERCASINO("payout Nix Sparkfuse")
check(paidTo[1] == "Nix Sparkfuse-Realm" and paidTo[2] == nil, "/bilgewater payout Nix Sparkfuse (no amount)")

print("5. a client with no realm name (GetNormalizedRealmName gives \"\"), senders bare")
local h2 = T.newClient("Gor Dun", 1000 * 10000)
local p2 = T.newClient("Ama Lia", 300 * 10000)
for _, c in ipairs({ h2, p2 }) do
  c.env.GetNormalizedRealmName = function() return "" end
  c.env.GetRealmName = function() return "" end
  c.guild = true
end
h2.fire("PLAYER_LOGIN") p2.fire("PLAYER_LOGIN")
check(p2.ns.Me() == "Ama Lia" and p2.ns.FullName("Gor Dun-") == "Gor Dun", "no realm: names carry no suffix and no dangling hyphen")
T.deliverOne = function(c)
  local m = c.queue and c.queue[1]
  if m and m[4] then m[4] = m[4]:gsub("%-Realm$", "") end
  return deliver(c)
end
bounced = false
p2.ns.FindHosts()
pump()
check(p2.ns.hostsFound and p2.ns.hostsFound["Gor Dun"], "search guild & group finds Gor Dun's house")
p2.env.SlashCmdList.BILGEWATERCASINO("play Gor Dun-")
pump()
local pop
for _, pp in ipairs(h2.popups) do if pp.which == "BILGEWATERCASINO_INVITE" then pop = pp end end
check(pop, "host is asked to seat Ama Lia")
h2.ns.HouseSeat("Ama Lia")
pump()
run(120)
pump()
check(p2.session() and p2.session().seated and h2.house().accounts["Ama Lia"] and h2.house().accounts["Ama Lia"].seated,
  "seated on both sides, and still seated two minutes later")
check(not bounced, "no whisper bounced")
T.deliverOne = deliver

print("6. WoW: Forever names: UnitName gives (first, surname), no realm")
local h3 = T.newClient("Grizzle", 1000 * 10000)
local p3 = T.newClient("Gallywix", 300 * 10000)
for _, c in ipairs({ h3, p3 }) do
  c.env.GetNormalizedRealmName = function() return "" end
  c.env.GetRealmName = function() return "" end
  c.guild = true
end
h3.env.UnitName = function(u) if u == "player" then return "Grizzle", "Gearbolt" end end
p3.env.UnitName = function(u) if u == "player" then return "Gallywix", "Pitboss" end end
-- the harness routes by its own names; the server knows them by their full names
T.clients["Grizzle Gearbolt-Realm"], T.clients["Gallywix Pitboss-Realm"] = h3, p3
h3.fire("PLAYER_LOGIN") p3.fire("PLAYER_LOGIN")
check(p3.ns.Me() == "Gallywix Pitboss" and h3.ns.Me() == "Grizzle Gearbolt", "Me() is first name and surname")
for raw, want in pairs({ ["Grizzle Gearbolt-"] = "Grizzle Gearbolt", ["Grizzle-Gearbolt"] = "Grizzle Gearbolt", ["grizzle gearbolt"] = "Grizzle Gearbolt",
    ["Grizzle Gearbolt-Realm"] = "Grizzle Gearbolt" }) do
  check(p3.ns.FullName(raw) == want, ("%q -> %q"):format(raw, want))
end
check(p3.ns.ShortName("Grizzle Gearbolt") == "Grizzle Gearbolt" and p3.ns.WhisperTarget("Grizzle-Gearbolt") == "Grizzle Gearbolt", "short name and whisper keep both names")
local sent3 = {}
local raw3 = p3.env.C_ChatInfo.SendAddonMessage
p3.env.C_ChatInfo.SendAddonMessage = function(p, msg, channel, target)
  if channel == "WHISPER" then sent3[#sent3 + 1] = target end
  return raw3(p, msg, channel, target)
end
T.deliverOne = function(c)
  local m = c.queue and c.queue[1]
  if m and m[4] == "Grizzle-Realm" then m[4] = "Grizzle Gearbolt" elseif m and m[4] == "Gallywix-Realm" then m[4] = "Gallywix Pitboss" end
  return deliver(c)
end
bounced = false
p3.ns.FindHosts()
pump()
check(p3.ns.hostsFound and p3.ns.hostsFound["Grizzle Gearbolt"], "search guild & group finds Grizzle Gearbolt's house")
p3.env.SlashCmdList.BILGEWATERCASINO("play Grizzle Gearbolt-")
check(sent3[#sent3] == "Grizzle Gearbolt", "seat request goes to 'Grizzle Gearbolt'")
pump()
h3.ns.HouseSeat("Gallywix Pitboss")
pump()
run(120)
pump()
check(p3.session() and p3.session().seated and h3.house().accounts["Gallywix Pitboss"] and h3.house().accounts["Gallywix Pitboss"].seated,
  "seated on both sides, still seated two minutes later")
-- net chat between two Forever names (signed records whose origin is "First Surname")
local okSay, why = p3.ns.Community.Say("hello from Forever")
check(okSay, "net chat line sent " .. tostring(why or ""))
run(30)
pump()
local heard = false
for _, l in ipairs(h3.ns.Community.Chat()) do if l.from == "Gallywix Pitboss" and l.text == "hello from Forever" then heard = true end end
check(heard, "Grizzle Gearbolt sees Gallywix Pitboss's net chat line")
check(not bounced, "no whisper bounced")
T.deliverOne = deliver

print("7. no hosting while seated anywhere")
p3.ns.SetHouseOpen(true)
check(not p3.house().open, "a seated player can't open their house")
local before = h3.session()
h3.env.SlashCmdList.BILGEWATERCASINO("play Gallywix Pitboss")
check(h3.session() == before, "a host with a player seated can't sit at another table")
check(not p3.house().open and not p3.ns.HouseAccountFor("Grizzle Gearbolt"), "nobody is at Gallywix Pitboss's house")

print("8. a payout the addon didn't count can be recorded by hand")
local ac = h3.house().accounts["Gallywix Pitboss"]
ac.balance = ac.balance + 10000
local before8 = ac.balance
h3.env.SlashCmdList.BILGEWATERCASINO("house paid gallywix pitboss 10000")
T.pump()
check(ac.balance == before8, "proposed only, until they accept")
-- (the harness delivers h3's whispers under its own short name here, so hand the answer straight to the house)
h3.ns.HouseHandlers.ADJA(h3.house(), "Gallywix Pitboss", ac.settle.id, -10000)
T.pump()
check(ac.balance == before8 - 10000, "/bilgewater house paid Gallywix Pitboss 10000 takes 1g off their balance")

print("ALL TESTS PASSED")
