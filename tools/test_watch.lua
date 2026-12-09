-- Watching a seat from My house: the host's machine plays a seated player's spins as
-- they land, from what the host's own client worked out. Display only: no new
-- messages, no change to balances or ledgers, your own play comes first.
-- node run.js test_watch.lua
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run
local GOLD = 10000

local host = T.newClient("Mortimer", 1000 * GOLD)
local player = T.newClient("Quill", 300 * GOLD)
for _, x in ipairs(T.list) do x.guild = true x.fire("PLAYER_LOGIN") end
local HN, H = host.ns, host.house()
local L, UIh = HN.Lobby, HN.UI
H.autoSeat = true

T.trade(player, host)
player.env.SlashCmdList.BILGEWATERCASINO("play Mortimer")
pump()
player.ns.RequestDeposit(50 * GOLD)
pump()
T.completeTrade()
run(3)
local ps, ha = player.session(), host.acct(player)
check(ps and ps.seated and ha and ha.balance == 50 * GOLD, "player seated with 50g on both books")

-- what the host's HOUSE_SPIN listeners get
local seen = {}
HN.On("HOUSE_SPIN", function(name, res, cost, win, rec) seen[#seen + 1] = { name = name, rec = rec } end)

-- count what goes over the wire from the host
local sentByHost = 0
local origSend = host.env.C_ChatInfo.SendAddonMessage
host.env.C_ChatInfo.SendAddonMessage = function(...) sentByHost = sentByHost + 1 return origSend(...) end

local function spin(game)
  local list = player.ns.AllowedBets(player.session(), game)
  assert(list and list[1], "no bet for " .. game)
  assert(player.ns.Spin(list[1], game), "spin refused")
  pump()
end

print("1. not watching: nothing is copied")
spin("wolves")
check(#seen == 1 and seen[1].rec == nil, "HOUSE_SPIN carries no copy while nobody is watched")
local sentPlain = sentByHost
sentByHost = 0

print("2. WATCH: the seat's spin plays on the host's machine")
L:Watch(player.name)
check(HN.HouseWatching == player.name, "watching the player's seat")
check(L.watchFrame and L.watchFrame:IsShown(), "the watch panel is open")
spin("wolves")
check(sentByHost == sentPlain, "a watched spin sends exactly what an unwatched one did (" .. sentByHost .. " messages)")
local rec = seen[#seen].rec
check(rec and rec.watch and rec.seat == player.name, "the spin came with a display copy")
local mine = player.db().spins[#player.db().spins]
check(rec.n == mine.n and rec.game == mine.game and rec.bet == mine.bet and rec.cost == mine.cost, "same spin, game, bet and stake as the player's own record")
check(math.abs(rec.totalX - mine.totalX) < 1e-9 and rec.win == mine.win, "same result the player's client worked out (" .. HN.FmtX(rec.totalX) .. "x)")
check(rec.to == ha.balance and rec.from - rec.cost + rec.win == rec.to, "balance before and after match the host's books")
check(UIh.replay == rec and UIh.playing, "the host's machine is playing it")
check(UIh.subtitle:GetText():find("WATCHING", 1, true) ~= nil, "the machine says it's watching, display only")
check(rec.res ~= ha.levels and rec.res.levels ~= ha.levels[HN.LevelsKey("wolves", rec.bet)], "the machine plays a copy, not the house's own tables")

print("3. spins while the machine is busy: the newest waits, the rest are counted")
spin("kettles") spin("kettles") spin("kettles")
check(L.watchQueue and L.watchQueue == seen[#seen].rec, "the newest spin waits for the machine")
check(L.watchSkipped == 2, "two spins shown on the panel only")
check(L.watchFrame.last:GetText():find("2 spins shown here only", 1, true) ~= nil, "the panel says so")
local t = 0
while (UIh.playing or L.watchQueue) and t < 600 do run(0.5) t = t + 0.5 end
check(L.watchQueue == nil and UIh.replay == seen[#seen].rec, "the waiting spin played once the machine stopped")
while UIh.playing and t < 1200 do run(0.5) t = t + 0.5 end
check(not UIh.playing, "and finished")

print("4. watching changes no money")
check(ha.balance == player.session().balance, "host's and player's books still agree (" .. HN.Money(ha.balance, true) .. ")")
check(ha.lc == player.session().lc and ha.lh == player.session().lh, "same ledger chain head on both sides")
check(ha.spins == 5, "5 spins on the host's books")

print("5. using the machine yourself stops watching")
UIh:ChangeBet(1)
check(HN.HouseWatching == nil, "changing the bet on your machine stopped watching")
check(not (L.watchFrame and L.watchFrame:IsShown()), "the watch panel closed")
local before = #seen
spin("wolves")
check(#seen == before + 1 and seen[#seen].rec == nil, "no copies once you stop watching")
check(UIh.replay == nil, "the machine stays yours")

print("6. Escape (panel hidden) stops watching; a cleared account stops it too")
L:Watch(player.name)
-- Escape hides the panel; the harness Hide stub skips OnHide, so run it like the game does
L.watchFrame:Hide() L.watchFrame:GetScript("OnHide")(L.watchFrame)
check(HN.HouseWatching == nil, "hiding the panel stopped watching")
L:Watch(player.name)
L:ToggleWatch(player.name)
check(HN.HouseWatching == nil, "clicking the spyglass again stopped watching")
L:Watch(player.name)
H.accounts[player.name] = nil
HN.Fire("HOUSE_CHANGED")
check(HN.HouseWatching == nil, "the account went away: stopped watching")
H.accounts[player.name] = ha -- (put back for the next part)

print("7. closing the machine ends watching at the next spin; it never pops back open")
L:Watch(player.name)
check(HN.HouseWatching == player.name and UIh.frame:IsShown(), "watching again, machine open")
UIh.frame:Hide()
spin("wolves")
check(HN.HouseWatching == nil and not UIh.frame:IsShown(), "the next spin stopped watching and left the machine closed")

print("PASSED test_watch")
