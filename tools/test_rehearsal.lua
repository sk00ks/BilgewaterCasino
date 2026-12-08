-- Launch dress rehearsal: the two-account test, simulated. A house and a player on
-- separate clients with REAL signatures: sit down, check builds, deposit by trade,
-- play every game on the menu (bonus buys and table bets included), then cash out
-- by trade and leave. Every spin: same nonce, same balance, no mismatch flags.
-- node run.js test_rehearsal.lua
local T = dofile("harness.lua")
T.realCrypto = true
local check = T.check
-- signature checks wait out the UI's busy moments (F.WhenQuiet), so let timers run too
local function pump() T.pump() T.run(0.5, true) end
local GOLD = 10000

local host = T.newClient("Gallywix", 20000 * GOLD)
local player = T.newClient("Sassy", 600 * GOLD)
host.fire("PLAYER_LOGIN") player.fire("PLAYER_LOGIN")
T.run(6, true) -- past the login rejoin timer
local startGold = host.money + player.money
T.trade(player, host)

print("1. same build, sit down")
check(player.ns.BuildPrint() == host.ns.BuildPrint(), "both clients run build " .. player.ns.BuildName(player.ns.VERSION, player.ns.BuildPrint()))
player.env.SlashCmdList.BILGEWATERCASINO("play Gallywix")
pump()
host.ns.HouseSeat(player.name)
pump()
local ps, hs = player.session(), host.acct(player)
check(ps and ps.seated and hs and hs.seated, "player seated at a real (not practice) table")
check(not ps.practice, "real gold table")
check(player.db().pins[host.name] and host.db().pins[player.name], "keys swapped")

print("2. deposit 500g by trade")
player.ns.RequestDeposit(500 * GOLD)
T.completeTrade()
pump()
check(ps.balance == 500 * GOLD and hs.balance == 500 * GOLD, "both ledgers show 500g")

print("3. every game on the menu")
local TABLE_BETS = {
  roulette = { "red", "n17", "d2", "c3", "n0" },
  keno = { "7", "3.17.22.41.58.66", "1.2.3.4.5.6.7.8.9.10" },
  dice = { "o50", "u10", "o95", "d100", "d1000" },
  blackjack = { "", "", "" },
  plinko = { "8L", "12M", "16H" },
}
local played, buys, i = 0, 0, 0
local function spin(game, buy, opt)
  local list = player.ns.AllowedBets(ps, game)
  local bet = list[1]
  local before = ps.nonce
  local ok, why = player.ns.Spin(bet, game, buy, opt)
  if not ok then return false, why end
  pump()
  -- a dealt hand (blackjack): hit once if allowed, then stand
  local acts = 0
  while ps.pending and ps.pending.table and ps.pending.table.at and not ps.pending.acting and acts < 10 do
    local v = ps.pending.table
    player.ns.DealtAct((acts == 0 and v.legal.H) and "H" or "S")
    acts = acts + 1
    pump()
  end
  i = i + 1
  assert(ps.nonce == before + 1 and hs.nonce == ps.nonce, game .. ": nonce mismatch")
  assert(ps.balance == hs.balance, ("%s: ledger mismatch %d vs %d"):format(game, ps.balance, hs.balance))
  assert(not ps.mismatch, game .. ": player flagged a mismatch")
  assert(not ps.pending, game .. ": spin never finished")
  return true
end
local pvp = 0
for _, game in ipairs(player.ns.GAME_ORDER) do
  local meta = player.ns.GAMES[game]
  if meta.pvp then
    -- the Deathroll (player vs player) isn't spun against the house: test_pit_quick.lua plays it
    local ok, why = player.ns.Spin(player.ns.AllowedBets(ps, game)[1] or 1, game)
    check(not ok and tostring(why):find("pit"), game .. "       can't be spun against the house (" .. tostring(why) .. ")")
    pvp = pvp + 1
  else
    local opts = TABLE_BETS[game] or { false, false }
    for _, opt in ipairs(opts) do
      local ok, why = spin(game, false, opt or nil)
      assert(ok, game .. " spin refused: " .. tostring(why))
    end
    local bought = ""
    if meta.buy then
      local ok = spin(game, true, nil)
      if ok then buys = buys + 1 bought = ", feature bought" end
    end
    played = played + 1
    check(true, ("%-10s %d spins%s, ledgers agree at %s"):format(game, #opts, bought, player.ns.Money(ps.balance, true)))
  end
end
check(played + pvp == #player.ns.GAME_ORDER and played >= 21, played .. " games played through the session")

print("4. signatures")
check(ps.hostSig and ps.hostSig.lc == ps.lc, "player holds the host's signature on the latest entry (" .. ps.lc .. ")")
check(not ps.sigFaults, "no bad host signatures")
check((hs.unsignedP or 0) == 0, "player countersigned everything")

print("5. cash out by trade, leave")
local owed = ps.balance
player.ns.RequestCashout("trade")
pump()
host.ns.HousePayout(player.name, owed)
T.completeTrade()
pump()
check(ps.balance == 0 and hs.balance == 0, "ledgers zeroed after paying " .. player.ns.Money(owed, true))
check(host.money + player.money == startGold, "no gold made or lost between the two")
player.ns.EndSession()
pump()
check(not player.session() and not hs.seated, "player left, seat freed")
check(#(player.ns.errors or {}) == 0 and #(host.ns.errors or {}) == 0, "no Lua errors captured on either side")
print(("DRESS REHEARSAL PASSED (%d spins, %d bonus buys)"):format(i, buys))
