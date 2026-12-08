-- Dispute resolver: both addons swap their books for a pair, line them up, and point
-- to the correction; the correction still goes through the house's offer the player
-- accepts.  node run.js test_dispute.lua
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run
local GOLD = 10000

local function said(c, pat)
  for i = #c.out, 1, -1 do if tostring(c.out[i]):find(pat) then return c.out[i] end end
end

local host = T.newClient("Grizzle", 1000 * GOLD)
local player = T.newClient("Pitboss", 300 * GOLD)
local stranger = T.newClient("Nobody", 10 * GOLD)
host.fire("PLAYER_LOGIN") player.fire("PLAYER_LOGIN") stranger.fire("PLAYER_LOGIN")
T.trade(player, host)
player.env.SlashCmdList.GALLYWIXKETTLES("play Grizzle")
pump()
host.ns.HouseSeat(player.name)
pump()
local ps, hs = player.session(), host.acct(player)
check(ps and ps.seated and hs and hs.seated, "seated")
player.ns.RequestDeposit(10 * GOLD)
pump()
T.completeTrade()
pump()
check(ps.balance == 10 * GOLD and hs.balance == 10 * GOLD, "both books show 10g")
local PD, HD = player.ns.Dispute, host.ns.Dispute

print("1. matching books: the window says they agree")
player.ns.OpenDispute("Grizzle")
pump()
local gotH = PD.db().got[host.name .. "|H"]
check(gotH and #gotH.entries == hs.lc and gotH.sigOk and #gotH.breaks == 0 and gotH.complete, "the player got the house's whole book, signed, chain intact")
local gotP = HD.db().got[player.name .. "|P"]
check(gotP and gotP.sigOk and #gotP.entries > 0, "the house asked back and got the player's book")
local rep = PD.Report(host.name, "P")
check(rep.cmp and rep.cmp.agree and rep.cmp.suggest == nil, "they agree: nothing to suggest")
check(rep.lines[1]:find("The books agree"), "summary: " .. rep.lines[1])
local w = player.ns.DisputeWindow()
check(w and w:IsShown(), "the dispute window is open")

run(6)
print("2. the house books a 1g deposit the player never agreed to (v0.18.5-style)")
host.ns.Fair.LedgerAppend(hs, "dep", 0, GOLD, 0)
hs.balance = hs.balance + GOLD
-- the player's client takes the house's figure and keeps its own count (Session.lua adopt)
player.ns.SyncAdopt(ps, hs.balance, "test")
check(ps.balance == 11 * GOLD and ps.drift.mine == 10 * GOLD, "player shows the house's 11g, own count 10g")
pump() run(1)
gotH = PD.db().got[host.name .. "|H"]
check(gotH and #gotH.entries == hs.lc, "the drift fetched the house's book at once")
rep = PD.Report(host.name, "P")
local cmp = rep.cmp
check(not cmp.agree and cmp.firstDiff == hs.lc, "they part at the house's last entry (" .. tostring(cmp.firstDiff) .. ")")
check(#cmp.items == 1 and cmp.items[1].status == "house" and cmp.items[1].delta == GOLD, "one entry only the house has, +1g")
check(cmp.gap == GOLD and cmp.net == GOLD, "the 1g gap is fully explained")
check(cmp.suggest == -GOLD, "suggested correction: -1g to the house's book")
local text = table.concat(rep.lines, "\n")
print(text)
check(text:find("only Grizzle's book has deposit 1g") and text:find("accounts for the whole difference"), "summary names the deposit")

print("3. the player asks; the house offers from the window; the player accepts")
PD.Ask(host.name, -GOLD, "deposit I never agreed to")
pump()
local ask = HD.db().asks[player.name]
check(ask and ask.delta == -GOLD and ask.reason == "deposit I never agreed to", "the house sees the player's ask")
host.ns.OpenDispute("Pitboss")
pump()
local hw = host.ns.DisputeWindow()
check(hw:IsShown() and hw.amount:GetText() == "1g", "the house's window fills in the ask")
hw.debit.scripts.OnClick(hw.debit)
pump()
check(hs.settle and hs.settle.state == "offered" and hs.settle.delta == -GOLD, "offered as a settlement")
check(hs.balance == 11 * GOLD, "nothing booked until the player accepts")
check(HD.db().asks[player.name] == nil, "the ask is answered")
local st = player.db().myClaims[host.name].settle
check(st and st.state == "offered", "the player has the offer")
check(w.accept:IsShown(), "the player's window shows Accept")
w.accept.scripts.OnClick(w.accept)
pump() run(3) pump()
check(hs.balance == 10 * GOLD and ps.balance == 10 * GOLD, "both books back to 10g")

print("4. a tampered book is caught")
local H = host.ns.Dispute
-- the house's addon edits an old entry's amount but keeps its hash: the chain doesn't add up
hs.ledger[2].a = tostring(tonumber(hs.ledger[2].a) + 5 * GOLD)
player.ns.OpenDispute("Grizzle")
pump()
gotH = PD.db().got[host.name .. "|H"]
check(#gotH.breaks > 0, "chain broken at entry " .. tostring(gotH.breaks[1]))
hs.ledger[2].a = tostring(tonumber(hs.ledger[2].a) - 5 * GOLD)
-- a forged end of book (someone else's signature) fails the check
PD.Request(host.name, "P")
player.fire("CHAT_MSG_ADDON", "GWDISPUTE", "S|H|1|" .. ("ab"):rep(32) .. "|999999|0||" .. ("cd"):rep(64), "WHISPER", host.name)
gotH = PD.db().got[host.name .. "|H"]
check(gotH.signed and not gotH.sigOk, "a bad signature is flagged")
pump()

print("5. strangers and junk")
stranger.ns.Dispute.Request(host.name, "P")
pump()
local none = stranger.ns.Dispute.db().got[host.name .. "|H"]
check(none and none.none, "someone without an account gets 'no book'")
local before = #PD.db().got[host.name .. "|H"].entries
player.fire("CHAT_MSG_ADDON", "GWDISPUTE", "E|H|1|dep|0|100|0|0|" .. ("ab"):rep(32), "WHISPER", host.name)
check(#PD.db().got[host.name .. "|H"].entries == before, "entries nobody asked for are dropped")
player.fire("CHAT_MSG_ADDON", "GWDISPUTE", "R|H|-100|x", "WHISPER", host.name)
check(next(PD.db().asks) == nil, "a player can't be asked for a house correction")

print("6. the player's book outlives the seat")
player.env.SlashCmdList.GALLYWIXKETTLES("leave")
pump()
check(player.session() == nil, "left the table")
local bk = PD.Book("P", host.name)
check(bk and #bk.entries >= 1 and bk.lc == hs.lc and bk.bal == 10 * GOLD, "the book is still there, up to the house's head (" .. (bk and bk.lc or 0) .. ")")
player.env.SlashCmdList.GALLYWIXKETTLES("dispute Grizzle")
pump()
check(PD.Report(host.name, "P").cmp, "and can still be compared after leaving")

print("7. money parsing")
check(PD.ParseMoney("1g 20s 5c") == 12005, "1g 20s 5c")
check(PD.ParseMoney("2") == 20000 and PD.ParseMoney("2.5g") == 25000 and PD.ParseMoney("35s") == 3500, "2 / 2.5g / 35s")
check(PD.ParseMoney("abc") == nil and PD.ParseMoney("") == nil, "junk is refused")

print("test_dispute PASSED")
