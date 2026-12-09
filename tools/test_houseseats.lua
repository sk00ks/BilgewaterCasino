-- House seat paths (audit, 2026-12-09): only the host (or auto-seat) seats a new player;
-- a stranger can't open an account or take a seat with addon messages alone; "Clear
-- settled" keeps accounts that still hold a dispute or a spin a late reveal can claim.
-- node run.js test_houseseats.lua
local T = dofile("harness.lua")
local check, pump = T.check, T.pump
local GOLD = 10000

local host = T.newClient("Mortimer", 1000 * GOLD)
local player = T.newClient("Quill", 100 * GOLD)
local stranger = T.newClient("Nettle", 100 * GOLD)
for _, x in ipairs(T.list) do x.fire("PLAYER_LOGIN") end
local H, HN = host.house(), host.ns
H.autoSeat, H.seats = false, 2

local function inject(to, from, msg, channel)
  to.queue = to.queue or {}
  table.insert(to.queue, { to.ns.PREFIX, msg, channel or "WHISPER", from.name })
  pump()
end

print("1. a stranger can't open an account or sit down by messages alone")
inject(host, stranger, "MAIL|5000")
check(host.acct(stranger) == nil, "an old build's MAIL note opens no account")
inject(host, stranger, "MAIL|1.5")
inject(host, stranger, "MAIL|99999999999")
inject(host, stranger, "MAIL|-3")
check(host.acct(stranger) == nil, "junk MAIL amounts: no error, no account")
inject(host, stranger, "SPIN|1|1|" .. string.rep("a", 64) .. "|blackjack")
check(host.acct(stranger) == nil and HN.HouseSeated(H) == 0, "a SPIN from a stranger seats no one")

print("2. an account with nothing in it can't take a seat back with a SPIN")
player.env.SlashCmdList.BILGEWATERCASINO("play Mortimer")
pump()
HN.HouseSeat(player.name)
pump()
local ps, ha = player.session(), host.acct(player)
check(ps and ps.seated and ha and ha.seated, "the host seated the player")
HN.HouseUnseat(player.name, "stood up", H, true)
check(not ha.seated and ha.balance == 0, "stood up with nothing on the books")
inject(host, player, "SPIN|1|1|" .. string.rep("b", 64) .. "|blackjack")
check(not ha.seated and HN.HouseSeated(H) == 0, "a SPIN doesn't seat them again without the host")

print("3. a player with gold on the books still re-sits by spinning")
ha.balance = 1 * GOLD
inject(host, player, "SPIN|1|1|" .. string.rep("c", 64) .. "|blackjack")
check(ha.seated, "an account holder with a balance is seated again")
check(HN.HouseSeated(H) == 1, "one seat taken")

print("4. auto-seat still seats anyone who spins with an account")
HN.HouseUnseat(player.name, "stood up", H, true)
ha.balance = 0
H.autoSeat = true
inject(host, player, "SPIN|1|1|" .. string.rep("d", 64) .. "|blackjack")
check(ha.seated, "auto-seat on: seated")
H.autoSeat = false

print("5. Clear settled keeps money records")
HN.HouseUnseat(player.name, "stood up", H, true)
ha.balance, ha.pending = 0, nil
ha.dispute = { player = 5 * GOLD, house = 0, t = 0 }
HN.HouseTidy()
check(host.acct(player) ~= nil, "an account in dispute is kept")
ha.dispute = nil
ha.unrevealed = { [7] = { seed = "s", hashE = "h", game = "blackjack", bet = 1, cost = 1, levels = {}, t = 0 } }
HN.HouseTidy()
check(host.acct(player) ~= nil, "an account with a spin a late reveal can still claim is kept")
ha.unrevealed = {}
HN.HouseTidy()
check(host.acct(player) == nil, "a settled account is cleared")
check(H.proofs and H.proofs[player.name], "and its last proof kept")

print("PASSED test_houseseats")
