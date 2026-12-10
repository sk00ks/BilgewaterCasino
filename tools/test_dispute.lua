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
player.env.SlashCmdList.BILGEWATERCASINO("play Grizzle")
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
-- the first trade record is written just after its booking: a record that starts a second
-- after the entry must not read as an agreed trade the book is missing (found under load)
do
  local hs0, ps0 = HD.db().tradesSince, PD.db().tradesSince
  HD.db().tradesSince, PD.db().tradesSince = hs.ledger[1].t + 1, hs.ledger[1].t + 1
  for _, w in pairs(HD.db().trades) do for _, r in ipairs(w.list) do r.st, r.lt = r.st + 1, r.lt + 1 end end
  local a = HD.AutoFor(player.name, "H")
  check(#a.items == 0 and #a.manual == 0, "a booking a second before the records began isn't booked again")
  for _, w in pairs(HD.db().trades) do for _, r in ipairs(w.list) do r.st, r.lt = r.st - 1, r.lt - 1 end end
  HD.db().tradesSince, PD.db().tradesSince = hs0, ps0
end
local w = player.ns.DisputeWindow()
check(w and w:IsShown(), "the dispute window is open")

run(6)
print("2. the house books a 1g deposit the player never agreed to (v0.18.5-style); no trade records, so by hand")
PD.db().tradesSince, HD.db().tradesSince, PD.db().trades, HD.db().trades = nil, nil, {}, {}
host.ns.Fair.LedgerAppend(hs, "dep", 0, GOLD, 0)
hs.balance = hs.balance + GOLD
-- the player's balance check sees the house's 11g: it keeps its own 10g and freezes play
player.ns.SyncAdopt(ps, hs.balance, "test")
check(ps.balance == 10 * GOLD and ps.dispute and ps.dispute.host == 11 * GOLD, "player keeps its own 10g; the house says 11g")
check(player.ns.DisputeOpen(host.name, player.name), "frozen")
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
check(w.freeze:GetText():find("Disputed"), "the window shows the freeze")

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
check(not player.ns.DisputeOpen(host.name, player.name) and not host.ns.DisputeOpen(host.name, player.name), "the freeze is lifted")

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
player.fire("CHAT_MSG_ADDON", "BWDISPUTE", "S|H|1|" .. ("ab"):rep(32) .. "|999999|0||" .. ("cd"):rep(64), "WHISPER", host.name)
gotH = PD.db().got[host.name .. "|H"]
check(gotH.signed and not gotH.sigOk, "a bad signature is flagged")
pump()

print("5. strangers and junk")
stranger.ns.Dispute.Request(host.name, "P")
pump()
local none = stranger.ns.Dispute.db().got[host.name .. "|H"]
check(none and none.none, "someone without an account gets 'no book'")
local before = #PD.db().got[host.name .. "|H"].entries
player.fire("CHAT_MSG_ADDON", "BWDISPUTE", "E|H|1|dep|0|100|0|0|" .. ("ab"):rep(32), "WHISPER", host.name)
check(#PD.db().got[host.name .. "|H"].entries == before, "entries nobody asked for are dropped")
player.fire("CHAT_MSG_ADDON", "BWDISPUTE", "R|H|-100|x", "WHISPER", host.name)
check(next(PD.db().asks) == nil, "a player can't be asked for a house correction")

print("8. automatic resolution: both addons find the same trades on their own")
-- put the earlier sections' entries before the trade records began (time() is the harness clock)
local now0 = host.env.time() - 5
local last = 0
for _, e in ipairs(hs.ledger) do if (e.t or 0) > last then last = e.t end end
local shift = math.max(100, last - now0 + 100)
for _, e in ipairs(hs.ledger) do e.t = e.t - shift end
PD.db().tradesSince, HD.db().tradesSince = now0, now0
PD.db().trades, HD.db().trades = {}, {}
local hb0 = hs.balance
-- an agreed 2g deposit, booked by both (the money code records the trade on both sides): stands
player.ns.RequestDeposit(2 * GOLD)
pump()
T.completeTrade()
pump()
check(hs.balance == hb0 + 2 * GOLD and ps.balance == hb0 + 2 * GOLD, "the agreed 2g is booked on both")
check(#PD.db().trades[host.name].list == 1 and #HD.db().trades[player.name].list == 1, "both addons recorded the trade")
-- a 1g private trade the house booked anyway (neither addon agreed): reversed automatically
player.ns.Fire("TABLE_TRADE", host.name, { role = "player", gave = GOLD, got = 0, agreed = false, booked = false })
host.ns.Fire("TABLE_TRADE", player.name, { role = "house", gave = 0, got = GOLD, agreed = false, booked = true })
host.ns.Fair.LedgerAppend(hs, "dep", 0, GOLD, 0)
hs.balance = hs.balance + GOLD
run(4)
-- the player's balance check finds the house's figure is 1g higher: frozen, and the books go back and forth
player.ns.SyncAdopt(ps, hs.balance, "test")
check(player.ns.DisputeOpen(host.name, player.name), "frozen on the player's side")
pump() run(3) pump()
player.ns.OpenDispute("Grizzle") -- fresh copies of both books
pump()
local ar = PD.AutoFor(host.name, "P")
local hr = HD.AutoFor(player.name, "H")
check(ar.key == hr.key and ar.delta == 0 and hr.delta == 0, "after the fix both addons find nothing left (key " .. tostring(ar.key) .. ")")
check(hs.settle and hs.settle.reason:find("^auto:") and hs.settle.delta == -GOLD and hs.settle.state == "complete", "the house offered -1g automatically; booked and acknowledged: " .. tostring(hs.settle and hs.settle.state))
local pst = player.db().myClaims[host.name].settle
check(pst and pst.state == "complete" and pst.reason:find("^auto:"), "the player's addon accepted it on its own check")
check(hs.balance == hb0 + 2 * GOLD and ps.balance == hs.balance, "both books agree again at " .. host.ns.Money(hs.balance, true))
check(not player.ns.DisputeOpen(host.name, player.name) and not host.ns.DisputeOpen(host.name, player.name), "the freeze is lifted on both sides")
-- a tampered offer (different amount, same key) is not accepted automatically
check(not player.ns.DisputeAutoAccept(host.name, { reason = "auto:" .. tostring(hr.key) .. " x", delta = -2 * GOLD, id = 99 }), "a different amount isn't accepted automatically")
pump()

print("9. what the addons can't settle on their own goes to a proposal")
local sid = hs.settle.id
-- a 3s deposit: the player's addon has it as agreed, the house's doesn't
player.ns.Fire("TABLE_TRADE", host.name, { role = "player", gave = 300, got = 0, agreed = true, booked = true })
host.ns.Fire("TABLE_TRADE", player.name, { role = "house", gave = 0, got = 300, agreed = false, booked = true })
host.ns.Fair.LedgerAppend(hs, "dep", 0, 300, 0)
hs.balance = hs.balance + 300
run(6)
player.ns.SyncAdopt(ps, hs.balance, "test")
pump() run(3) pump()
ar = PD.AutoFor(host.name, "P")
check(#ar.items == 0 and #ar.manual == 1, "left for a proposal: " .. (ar.manual[1] and ar.manual[1].what or ""))
check(hs.settle.id == sid, "nothing was offered automatically")
check(player.ns.DisputeOpen(host.name, player.name), "still frozen")
host.ns.Dispute.Offer(player.name, -300, "3s both of us looked at")
pump()
player.ns.SettleAnswer(host.name, true)
pump() run(3) pump()
check(hs.settle.state == "complete" and hs.balance == ps.balance, "proposed, accepted, booked, acknowledged: both at " .. host.ns.Money(hs.balance, true))
check(not player.ns.DisputeOpen(host.name, player.name), "the freeze is lifted")
player.ns.OpenDispute("Grizzle")
pump()
local again = HD.AutoFor(player.name, "H")
check(#again.items == 0 and #again.manual == 0, "nothing is corrected twice, on the house's side")
local pa = PD.AutoFor(host.name, "P")
check(#pa.items == 0 and #pa.manual == 0, "or on the player's side")
check(hs.settle.state == "complete", "no new offer went out")

print("9b. BOOKS buttons on My table and the house's player rows")
player.ns.Lobby:Show("table", true)
host.ns.Lobby:Show("house", true)
local pb = player.ns.Lobby.books
check(pb and pb:IsShown(), "My table has BOOKS")
w:Hide()
pb.scripts.OnClick(pb)
pump()
check(w:IsShown() and w.mySide == "P" and w.other == host.name, "it opens the player's side of the books")
player.ns.TradeWatch = player.ns.TradeWatch or { Between = function() return { { id = 1 } } end, Describe = function() return "Grizzle went quiet mid-trade" end }
w.logs.scripts.OnClick(w.logs)
local logLines = player.ns.Dispute.ListLines(w.rep, false, true)
local seen = false
for _, l in ipairs(logLines) do if tostring(l[2]):find("went quiet") or tostring(l[2]):find("signed reports") then seen = true end end
check(seen, "Logs shows both logs and the signed mid-trade reports")
w.logs.scripts.OnClick(w.logs)
local row
for _, r in ipairs(host.ns.Lobby.acctRows) do if r.acct == player.name then row = r end end
check(row and row.books, "the player's row on My house has BOOKS")
hw:Hide()
row.books.scripts.OnClick(row.books)
pump()
check(hw:IsShown() and hw.mySide == "H" and hw.other == player.name, "it opens the house's side")

print("10. the player's book outlives the seat")
player.env.SlashCmdList.BILGEWATERCASINO("leave")
pump()
check(player.session() == nil, "left the table")
local bk = PD.Book("P", host.name)
check(bk and #bk.entries >= 1 and bk.lc == hs.lc and bk.bal == hs.balance, "the book is still there, up to the house's head (" .. (bk and bk.lc or 0) .. ")")
player.env.SlashCmdList.BILGEWATERCASINO("dispute Grizzle")
pump()
check(PD.Report(host.name, "P").cmp, "and can still be compared after leaving")

print("11. money parsing")
check(PD.ParseMoney("1g 20s 5c") == 12005, "1g 20s 5c")
check(PD.ParseMoney("2") == 20000 and PD.ParseMoney("2.5g") == 25000 and PD.ParseMoney("35s") == 3500, "2 / 2.5g / 35s")
check(PD.ParseMoney("abc") == nil and PD.ParseMoney("") == nil, "junk is refused")

print("test_dispute PASSED")
