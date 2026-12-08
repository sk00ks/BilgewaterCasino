-- A seated player logs in while their host is offline (a friend, 2026-12-08:
-- a dozen "No player named 'Gallywix Pitboss' is currently playing." lines at login).
-- Expected: no such lines in chat, one plain note instead, the seat/balance/debt claim
-- kept, and the player sits back down by itself once the host is back.
-- node run.js test_offline_host.lua
local T = dofile("harness.lua")
local check, run = T.check, T.run
local function pump() T.pump() T.run(0.5, true) end
local GOLD = 10000

local house = T.newClient("Gallywix Pitboss", 3000 * GOLD)
local p = T.newClient("Brixi Coilspring", 500 * GOLD)
local w = T.newClient("Wit", 10 * GOLD)
p.house().open, w.house().open = false, false
house.house().autoSeat = true
for _, x in ipairs(T.list) do x.fire("PLAYER_LOGIN") end
run(10)
for _, x in ipairs(T.list) do for _, y in ipairs(T.list) do if x ~= y then x.ns.Net.AddPeer(y.name, "test") end end end
house.ns.SetHouseOpen(true)
run(10)

local function notFound(c)
  local n = 0
  for _, l in ipairs(c.chat) do if tostring(l):find("No player named", 1, true) then n = n + 1 end end
  return n
end
local function said(c, pat) return table.concat(c.out, "\n"):find(pat) ~= nil end

print("1. sit down, deposit, ask for a cash-out (so there's a debt claim to publish)")
p.env.SlashCmdList.GALLYWIXKETTLES("play Gallywix Pitboss")
pump()
T.trade(p, house)
p.ns.RequestDeposit(100 * GOLD)
T.completeTrade()
pump()
local list = p.ns.AllowedBets(p.session(), "kettles")
assert(p.ns.Spin(list[1], "kettles"), "spin refused")
pump()
p.ns.RequestCashout("mail")
pump()
run(10)
local bal = p.session().balance
check(p.session().seated and bal > 0, "seated with a balance of " .. bal)
check(p.db().myClaims[house.name] and p.db().myClaims[house.name].asked, "the cash-out is on the debt board")

print("2. the host logs off; the player reloads and logs back in")
house.offline = true
-- (an offline client sends nothing: the harness keeps its timers running, so mute it)
local houseSend = house.env.C_ChatInfo.SendAddonMessage
house.env.C_ChatInfo.SendAddonMessage = function() return 0 end
p.fire("ADDON_LOADED", "GallywixEmporium")
p.fire("PLAYER_LOGIN")
p.db().myClaims[house.name].pubAt = 0 -- (a claim due for republishing, so the board whispers too)
local chatBefore, outBefore = #p.chat, #p.out
run(300)
pump()
run(300)
local bounces = 0
for i = chatBefore + 1, #p.chat do if tostring(p.chat[i]):find("No player named", 1, true) then bounces = bounces + 1 end end
check(bounces == 0, ("no 'No player named' lines in the player's chat (saw %d)"):format(bounces))
local notes = 0
for i = outBefore + 1, #p.out do if tostring(p.out[i]):find("is offline", 1, true) then notes = notes + 1 end end
check(notes == 1, ("one 'host is offline' note instead (saw %d)"):format(notes))
local s = p.session()
check(s and s.partner == house.name and s.balance == bal, "session, partner and balance kept")
check(p.db().myClaims[house.name] and p.db().myClaims[house.name].bal > 0, "the debt claim is kept")

print("3. a real whisper error the player caused themselves still shows")
run(30)
p.fire("CHAT_MSG_SYSTEM", "No player named 'Nobody Here' is currently playing.")
check(notFound(p) == 1, "an error for someone the addon didn't whisper is shown")

print("4. the host logs back in: the player sits back down by itself")
house.offline = false
house.env.C_ChatInfo.SendAddonMessage = houseSend
house.fire("ADDON_LOADED", "GallywixEmporium")
house.fire("PLAYER_LOGIN")
run(30)
pump()
run(10)
pump()
s = p.session()
check(s and s.seated, "seated again without pressing REJOIN")
check(said(p, "is back%. Sitting back down"), "told the host is back")
check(s.balance == bal and house.acct(p).balance == bal, "same balance on both sides")
check(notFound(p) == 1, "still no addon whisper errors")

print("ALL OFFLINE HOST TESTS PASSED")
