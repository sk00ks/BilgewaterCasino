-- Dispute resolver and trade watch: what a house, a partner or a stranger can do with
-- crafted BWDISPUTE / BWTRADEW messages (audit, 2026-12-09).
-- node run.js test_dispute_input.lua
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run
local GOLD = 10000

local host = T.newClient("Grizzle", 1000 * GOLD)
local player = T.newClient("Pitboss", 300 * GOLD)
local stranger = T.newClient("Nobody", 10 * GOLD)
host.fire("PLAYER_LOGIN") player.fire("PLAYER_LOGIN") stranger.fire("PLAYER_LOGIN")
T.trade(player, host)
player.env.SlashCmdList.BILGEWATERCASINO("play Grizzle")
pump()
host.ns.HouseSeat(player.name)
pump()
local ps, hs = player.session(), host.acct(player)
player.ns.RequestDeposit(10 * GOLD)
pump()
T.completeTrade()
pump()
check(ps.balance == 10 * GOLD and hs.balance == 10 * GOLD, "both books show 10g")
local PD, HD = player.ns.Dispute, host.ns.Dispute
local function hex(s, n) return (s):rep(n) end

print("1. a real deposit neither addon agreed to, booked on both books: still undone automatically")
run(4)
player.ns.Fire("TABLE_TRADE", host.name, { role = "player", gave = GOLD, got = 0, agreed = false, booked = true })
host.ns.Fire("TABLE_TRADE", player.name, { role = "house", gave = 0, got = GOLD, agreed = false, booked = true })
host.ns.Fair.LedgerAppend(hs, "dep", 0, GOLD, 0)
hs.balance = hs.balance + GOLD
player.ns.Fair.LedgerAppend(ps, "dep", 0, GOLD, 0)
ps.balance = ps.balance + GOLD
check(ps.lh == hs.lh and not player.ns.DisputeOpen(host.name, player.name), "both books have it, nothing frozen")
player.ns.OpenDispute("Grizzle")
pump() run(3) pump()
check(hs.settle and hs.settle.reason:find("^auto:") and hs.settle.state == "complete", "the house offered the reversal and the player's addon took it: " .. tostring(hs.settle and hs.settle.state))
check(hs.balance == 10 * GOLD and ps.balance == 10 * GOLD, "both back at 10g")

print("2. a house that makes up an entry in the copy of its book it sends: not taken without asking")
run(4)
local realBook = HD.Book
HD.Book = function(side, other)
  local bk = realBook(side, other)
  if side ~= "H" or other ~= player.name or not bk then return bk end
  local list = {}
  for i, e in ipairs(bk.entries) do list[i] = e end
  local c = bk.lc + 1
  local h = host.ns.Fair.LedgerNext(bk.lh, c, "dep", "0", tostring(5 * GOLD), "0")
  list[#list + 1] = { c = c, kind = "dep", ref = "0", a = tostring(5 * GOLD), b = "0", h = h, t = os.time() }
  return { entries = list, lc = c, lh = h, bal = bk.bal + 5 * GOLD }
end
local claimBefore = player.db().myClaims[host.name].settle.id
player.ns.OpenDispute("Grizzle")
pump() run(3) pump()
local ar = PD.AutoFor(host.name, "P")
check(#ar.items == 1 and ar.delta == -5 * GOLD, "the made-up 5g deposit reads as one to undo")
local st = player.db().myClaims[host.name].settle
check(st and st.id ~= claimBefore and st.delta == -5 * GOLD and st.reason:find("^auto:"), "the house sent an automatic -5g offer")
check(st.state == "offered", "the player's addon did not accept it on its own: " .. tostring(st.state))
check(ps.balance == 10 * GOLD, "the player's balance is untouched")
player.ns.SettleAnswer(host.name, false)
pump() run(3) pump()
HD.Book = realBook

print("3. times off the wire that date() can't show don't break the window")
PD.Request(host.name, "P")
local c = hs.lc + 7
player.fire("CHAT_MSG_ADDON", "BWDISPUTE", "V|H|1|0", "WHISPER", host.name)
player.fire("CHAT_MSG_ADDON", "BWDISPUTE", "W|H|" .. os.time() .. "|99999999999|in|700|1|1", "WHISPER", host.name)
player.fire("CHAT_MSG_ADDON", "BWDISPUTE", "E|H|" .. c .. "|dep|0|700|0|99999999999|" .. hex("ab", 32), "WHISPER", host.name)
player.fire("CHAT_MSG_ADDON", "BWDISPUTE", "S|H|" .. c .. "|" .. hex("ab", 32) .. "|700|1||", "WHISPER", host.name)
local ok, rep = pcall(PD.Report, host.name, "P")
check(ok and rep and rep.lines, "the report is built: " .. tostring(ok and "" or rep))
check(table.concat(rep.lines, "\n"):find("entry " .. c), "the odd entry is listed")
local ok2, err2 = pcall(PD.AutoFor, host.name, "P")
check(ok2, "the automatic check runs: " .. tostring(ok2 and "" or err2))
check(PD.Clock("%H:%M", -5) == "?" and PD.Clock("%H:%M", nil) == "?" and PD.Clock("%H:%M", 60) ~= "?", "Clock: '?' for what date() can't show")

print("4. asking again while the book is still on its way doesn't queue it again")
for _ = 1, 250 do host.ns.Fair.LedgerAppend(hs, "spin", 1, 1, 0) end
run(10)
local sentE = 0
local realSend = host.env.C_ChatInfo.SendAddonMessage
-- a busy client: the server takes only a few of its addon messages a second (3 = throttled)
local sec, inSec = -1, 0
host.env.C_ChatInfo.SendAddonMessage = function(prefix, msg, ...)
  if prefix == "BWDISPUTE" then
    if math.floor(T.now) ~= sec then sec, inSec = math.floor(T.now), 0 end
    if inSec >= 8 then return 3 end
    inSec = inSec + 1
    if msg:find("^E|") then sentE = sentE + 1 end
  end
  return realSend(prefix, msg, ...)
end
player.env.C_ChatInfo.SendAddonMessage("BWDISPUTE", "Q|H|0|0", "WHISPER", host.name)
pump() run(3.5)
check(sentE < 100, "the first answer is still on its way (" .. sentE .. " entries sent)")
player.env.C_ChatInfo.SendAddonMessage("BWDISPUTE", "Q|H|0|0", "WHISPER", host.name)
pump() run(90)
host.env.C_ChatInfo.SendAddonMessage = realSend
check(sentE > 0 and sentE <= HD.MAX_ENTRIES, "one book sent, not two (" .. sentE .. " entries)")

print("5. trade watch: a stranger can't plant a flag, and can't confirm one for its subject")
local TWp, TWh = player.ns.TradeWatch, host.ns.TradeWatch
local nAbout = #TWp.db().about
stranger.env.C_ChatInfo.SendAddonMessage("BWTRADEW", "F|beefbeef0001|" .. os.time() .. "|open|house|dep|100|0|0|0|0|online|9|BAL|", "WHISPER", player.name)
pump()
check(#TWp.db().about == nAbout, "a stranger's flag is ignored")
-- the house's flag carries a time date() can't show: kept and shown without an error
host.env.C_ChatInfo.SendAddonMessage("BWTRADEW", "F|beefbeef0002|99999999999|open|house|dep|100|0|0|0|0|online|9|BAL|", "WHISPER", player.name)
pump()
check(#TWp.db().about == nAbout + 1, "the house's flag is kept")
local okd, line = pcall(TWp.Describe, TWp.db().about[#TWp.db().about])
check(okd and line:find("%(Grizzle's report, %?%)"), "and described: " .. tostring(line))
local f = { id = "feedfeed0003", who = player.name, with = host.name, rep = host.name, toSend = true, t = os.time() }
table.insert(TWh.db().mine, f)
host.fire("CHAT_MSG_ADDON", "BWTRADEW", "K|feedfeed0003", "WHISPER", stranger.name)
check(f.toSend == true, "a K from someone else leaves it waiting for its subject")
host.fire("CHAT_MSG_ADDON", "BWTRADEW", "K|feedfeed0003", "WHISPER", player.name)
check(f.toSend == nil and f.delivered, "its subject's K confirms it")

print("test_dispute_input PASSED")
