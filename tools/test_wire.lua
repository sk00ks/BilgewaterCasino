-- Addon messages are untrusted input (security audit, 2026-12-08, issue #8):
-- strict numbers off the wire, length caps, whisper-only seat messages.
--   node run.js test_wire.lua
local T = dofile("harness.lua")
local check, pump = T.check, T.pump
local GOLD = 10000

local host = T.newClient("Grizzle", 1000 * GOLD)
local player = T.newClient("Pitboss", 300 * GOLD)
host.fire("PLAYER_LOGIN") player.fire("PLAYER_LOGIN")
local N = host.ns.WireNumber

print("1. ns.WireNumber")
check(N("12") == 12 and N("-7") == -7 and N(" 30 ") == 30 and N("1.5") == 1.5, "plain decimals read")
check(N(42) == 42 and N(nil) == nil and N(true) == nil and N("") == nil, "numbers pass, nothing else does")
check(N("nan") == nil and N("inf") == nil and N("-inf") == nil, "no nan or inf")
check(N("0x10") == nil and N("1e9") == nil and N("1E3") == nil, "no hex or exponents")
check(N("12abc") == nil and N("1.") == nil and N(".5") == nil and N("+5") == nil, "no junk around the digits")
check(N(0 / 0) == nil and N(1 / 0) == nil and N(2 ^ 60) == nil, "non-finite or huge numbers refused")
check(N("ff", 16) == 255, "with a base it is the client's own tonumber")
check(N(string.rep("9", 41)) == nil, "overlong strings refused")

-- seat the player with a 20g deposit
T.trade(player, host)
player.env.SlashCmdList.BILGEWATERCASINO("play Grizzle")
pump()
host.ns.HouseSeat(player.name)
pump()
local ps, hs = player.session(), host.acct(player)
check(ps and ps.seated and hs and hs.seated, "seated")
player.ns.RequestDeposit(20 * GOLD)
pump()
T.completeTrade()
pump()
check(ps.balance == 20 * GOLD and hs.balance == 20 * GOLD, "both book 20g")

local function inject(to, from, msg, channel)
  to.queue = to.queue or {}
  table.insert(to.queue, { to.ns.PREFIX, msg, channel or "WHISPER", from.name })
  pump()
end

print("2. junk numbers in a cash-out request")
hs.cashRequest = nil
for _, junk in ipairs({ "nan", "inf", "0x10", "1e5", "-nan" }) do
  inject(host, player, "CASH|" .. junk .. "|trade|99")
  check(hs.cashRequest == nil, "CASH|" .. junk .. " files no request")
end
inject(host, player, "CASH|50000|trade|99")
check(hs.cashRequest and hs.cashRequest.amount == 5 * GOLD, "a plain CASH|50000 still files a 5g request")
hs.cashRequest = nil

print("3. seat messages only by whisper")
local before = ps.balance
inject(player, host, "BAL|" .. (before + 50 * GOLD) .. "|late|" .. (50 * GOLD) .. "|x|1", "GUILD")
check(ps.balance == before, "a house BAL over guild is ignored")
inject(player, host, "BAL|" .. (before + 50 * GOLD) .. "|late|" .. (50 * GOLD) .. "|x|1", "PARTY")
check(ps.balance == before, "...and over party")

print("4. length caps")
local long = "BAL|" .. before .. "|late|100|" .. string.rep("a", 300) .. "|1"
inject(player, host, long)
check(ps.balance == before, "a message over 255 bytes is dropped")
local ok = pcall(function()
  player.fire("CHAT_MSG_ADDON", player.ns.PREFIX, nil, "WHISPER", host.name)
  player.fire("CHAT_MSG_ADDON", player.ns.PREFIX, "PING", "WHISPER", nil)
  player.fire("CHAT_MSG_ADDON", "BWDISPUTE", string.rep("Q|H|", 100), "WHISPER", host.name)
  player.fire("CHAT_MSG_ADDON", "BWPIT", string.rep("x", 400), "WHISPER", host.name)
end)
check(ok, "no text, no sender or oversized text on any prefix raises no error")

print("5. play still works")
check(ps.seated and not ps.dispute, "still seated, books agree")

print("ALL WIRE TESTS PASSED")
