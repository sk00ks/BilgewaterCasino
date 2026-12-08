-- One house, one player, plus every feature through the machine.  node run.js test_session.lua
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run

local host = T.newClient("Gallywix", 1000 * 10000) -- 1000g
local player = T.newClient("Sassy", 300 * 10000)   -- 300g
host.fire("PLAYER_LOGIN") player.fire("PLAYER_LOGIN")
T.trade(player, host)

print("1. ask for a seat")
player.env.SlashCmdList.BILGEWATERCASINO("play Gallywix")
pump()
check(host.popups[1] and host.popups[1].which == "BILGEWATERCASINO_INVITE", "host is asked to seat a new player")
host.ns.HouseSeat(player.name)
pump()
local ps, hs = player.session(), host.acct(player)
check(ps and ps.seated and hs and hs.seated, "player is seated, house has an account")
check(ps.lastHash == hs.chain[0], "player holds the house's seed commitment")

print("2. deposit 50g through the trade window")
player.ns.RequestDeposit(50 * 10000)
pump() -- the gold goes in once the house's addon accepts, a moment later
run(0.3, true)
pump()
check(T.tradeOpen() and player.tradeMoney == 500000, "trade opened with 50g filled in")
T.completeTrade()
check(ps.balance == 500000 and hs.balance == 500000, "both ledgers show 50g")
check(player.money == 250 * 10000 and host.money == 1050 * 10000, "gold actually moved")
local _, maxBet = player.ns.AllowedBets(ps)
print(("      max bet = %s"):format(player.ns.Money(ps.maxBet, true)))
check(ps.maxBet == math.floor((1050 * 10000 - 500000) / 4999), "max bet covers a 5000x win from the house's own gold")

-- A modified player client against an honest house.  node run.js test_cheats.lua
local sha = player.ns.sha256
local bet = player.ns.AllowedBets(ps, "kettles")[1]

print("3. reveal-withholding: see the result, then back out of a losing spin")
do
  local before = hs.balance
  local n = hs.nonce + 1
  local e = "cheater-secret-1"
  -- send the spin by hand (the player's own client never learns of it, so it won't auto-reveal)
  player.ns.Send(host.name, "SPIN", n, bet, sha(e), "kettles", 0, "")
  pump()
  local p = hs.pending
  check(p and p.seed and hs.balance < before, "the house took the bet and sent its seed")
  -- the cheater now knows seed + e, so knows the outcome. Say it lost: rejoin without the reveal.
  player.ns.Send(host.name, "INV", player.ns.PROTOCOL, n - 1, "", "", "", player.ns.VERSION, player.ns.BuildPrint())
  pump()
  check(hs.balance < before, ("backing out after seeing the seed must not refund the bet (house balance %d, was %d)"):format(hs.balance, before))
  check(hs.pending and hs.pending.n == n, "the spin stays open, waiting for its reveal")
  -- never reveal: ten minutes on, the house counts it as lost and frees the reserve
  local seed = hs.pending.seed
  local G = host.ns.Game("kettles")
  local Fh = host.ns.Fair
  local want = G.Payout(G.Spin(Fh.Stream(seed, e, n), host.ns.DeepCopy(host.ns.LevelsFor(hs, bet, "kettles")), false, "").totalX, bet)
  T.run(host.ns.GIVEUP_SECONDS + 130, true)
  check(not hs.pending and hs.nonce == n, "after ten minutes the unrevealed spin is settled as a loss")
  check(hs.unrevealed and hs.unrevealed[n], "what's needed to pay it late is kept")
  local held = hs.balance
  -- a late reveal is still paid what it won, once
  player.ns.Send(host.name, "REV", n, e)
  pump()
  check(hs.balance == held + want, ("a late reveal is paid what it won (%d)"):format(want))
  player.ns.Send(host.name, "REV", n, e)
  pump()
  check(hs.balance == held + want, "and only once")
end

print("4. a host swaps its seed commitment in the middle of a blackjack hand")
do
  -- put the account back in a clean state first (the hand-sent late reveal above moved
  -- only the house's book)
  hs.pending = nil
  ps.balance = hs.balance
  ps.dispute, hs.dispute = nil, nil
  player.ns.Send(host.name, "INV", player.ns.PROTOCOL, hs.nonce, "", "", "", player.ns.VERSION, player.ns.BuildPrint())
  pump()
  check(ps.seated and not ps.pending and ps.verified ~= false, "the player is seated and nothing is in flight")
  local function toPlayerOnly() host.queue = {} while T.deliverOne(player) do end end
  local ok = player.ns.Spin(player.ns.AllowedBets(ps, "blackjack")[1], "blackjack", false, "")
  check(ok and ps.pending and ps.pending.dealt, "the player started a hand and revealed e up front")
  host.queue = {} -- the cheating host ignores the honest protocol from here on
  local n, e = ps.pending.n, ps.pending.secret
  local G = player.ns.Game("blackjack")
  local Fp = player.ns.Fair
  -- the host knows e, so it can try seeds until one beats the hand; any seed it likes:
  local evil = "a-seed-the-host-picked-after-seeing-e"
  host.ns.Send(player.name, "CHAIN", sha(evil))
  local opt = ""
  for _ = 1, 10 do
    local st = G.Play(Fp.Stream(evil, e, n), opt)
    host.ns.Send(player.name, "DEAL", n, #opt, G.Visible(st))
    toPlayerOnly()
    if st.phase == "done" then break end
    player.ns.DealtAct("S")
    opt = opt .. "S"
  end
  host.ns.Send(player.name, "SEED", n, evil, 0)
  toPlayerOnly()
  check(ps.verified == false, "a seed the host only committed to after seeing e must fail the fairness check")
  check(ps.lastHash ~= sha(evil), "the mid-hand CHAIN was refused")
end

-- a fresh, honest pair for the rest
local function freshPair(tag)
  local h = T.newClient("Host" .. tag, 1000 * 10000)
  local p = T.newClient("Play" .. tag, 300 * 10000)
  h.fire("PLAYER_LOGIN") p.fire("PLAYER_LOGIN")
  T.trade(p, h)
  p.env.SlashCmdList.BILGEWATERCASINO("play " .. h.name:match("^[^-]+"))
  pump()
  h.ns.HouseSeat(p.name)
  pump()
  p.ns.RequestDeposit(50 * 10000)
  T.completeTrade()
  return h, p, p.session(), h.acct(p)
end
local function dropTo(c, verb)
  local kept = {}
  for _, m in ipairs(c.queue or {}) do if not m[2]:match("^" .. verb .. "|") then kept[#kept + 1] = m end end
  c.queue = kept
end
local function deliverAll() pump() end

print("5. an honest player's reveal gets lost: the house asks again and the spin settles")
do
  local h, p, ps2, hs2 = freshPair("A")
  local b = p.ns.AllowedBets(ps2, "kettles")[1]
  check(p.ns.Spin(b, "kettles", false, ""), "spin sent")
  T.deliverOne(h)            -- SPIN reaches the house, SEED comes back
  T.deliverOne(p)            -- the player plays it out and sends REV
  dropTo(h, "REV")           -- ...which never arrives
  pump()
  check(hs2.pending and ps2.nonce == hs2.pending.n, "the house is still waiting on the reveal")
  T.run(h.ns.NUDGE_SECONDS + 70, true)
  check(not hs2.pending and hs2.nonce == ps2.nonce, "a minute later it sent the seed again and the reveal came back")
  check(hs2.balance == ps2.balance and hs2.lh == ps2.lh, "balances and ledgers agree")
end

print("6. the reveal never gets through in time: lost, then paid late, ledgers still agree")
do
  local h, p, ps2, hs2 = freshPair("B")
  local b = p.ns.AllowedBets(ps2, "kettles")[1]
  local tries = 0
  repeat -- find a winning spin so the late payment shows
    tries = tries + 1
    check(p.ns.Spin(b, "kettles", false, ""), "spin sent")
    T.deliverOne(h) T.deliverOne(p)
    local won = ps2.lastSpin and ps2.lastSpin.win > 0
    if won then dropTo(h, "REV") end
    pump()
  until won or tries > 60
  check(hs2.pending, "a winning spin's reveal was lost")
  local win = ps2.lastSpin.win
  hs2.pending.at = T.now - h.ns.GIVEUP_SECONDS - 1
  h.ns.HousePendingCheck(h.ns.db.house)
  pump()
  check(not hs2.pending, "the house counted it as lost")
  check(hs2.balance == ps2.balance and hs2.lh == ps2.lh and hs2.lc == ps2.lc, "the player re-sent the reveal and it was paid late; ledgers agree")
  check(ps2.lastSpin.lost and win > 0, ("the late payment was the spin's win (%d)"):format(win))
end

print("7. a stray seat message can't wipe a spin in flight or quietly change the balance")
do
  local h, p, ps2, hs2 = freshPair("C")
  local b = p.ns.AllowedBets(ps2, "kettles")[1]
  local bal = ps2.balance
  check(p.ns.Spin(b, "kettles", false, ""), "spin sent")
  T.deliverOne(h)                       -- house takes the bet, SEED waits in the player's inbox
  local seedMsg = table.remove(p.queue, 1)
  h.ns.HouseSeat(p.name)                -- the house re-sends the seat (ACC) unasked
  T.deliverOne(p)
  check(ps2.pending and ps2.balance == bal, "the spin in flight survives, balance unchanged")
  table.insert(p.queue, 1, seedMsg)
  pump()
  check(not ps2.pending and ps2.balance == hs2.balance and ps2.lh == hs2.lh, "the spin settles normally after it")
  -- now the house lowers the balance on a re-seat
  hs2.balance = hs2.balance - 10000
  h.ns.HouseSeat(p.name)
  pump()
  local st = p.ns.db.hostStats[h.name]
  check(st and (st.reseats or 0) == 1, "an unasked balance change on a re-seat goes on the host's record")
  hs2.balance = hs2.balance + 10000
end

print("8. a blackjack host that goes quiet mid-hand is noted")
do
  local h, p, ps2, hs2 = freshPair("D")
  local b = p.ns.AllowedBets(ps2, "blackjack")[1]
  local acted = false
  for _ = 1, 30 do
    check(p.ns.Spin(b, "blackjack", false, ""), "hand dealt")
    pump()
    if ps2.pending and ps2.pending.table and ps2.pending.table.legal and ps2.pending.table.legal.S then
      local realSend = h.env.C_ChatInfo.SendAddonMessage
      h.env.C_ChatInfo.SendAddonMessage = function() return true end -- the house goes quiet
      check(p.ns.DealtAct("S"), "the player stands")
      HOUSE_SEND = realSend
      acted = true
      break
    end
  end
  check(acted, "a hand waited on the player")
  T.run(p.ns.STALL_SECONDS + 5, true)
  local st = p.ns.db.hostStats[h.name]
  check(st and st.stalls == 1, "the stall is on the host's record")
  h.env.C_ChatInfo.SendAddonMessage = HOUSE_SEND
  -- and the house's side: a hand the player walks away from stands after ten minutes
  local h2, p2, ps3, hs3 = freshPair("F")
  local waiting = false
  for _ = 1, 30 do
    check(p2.ns.Spin(b, "blackjack", false, ""), "hand dealt")
    pump()
    if hs3.pending and hs3.pending.secret then waiting = true break end
  end
  check(waiting, "a hand is waiting on the player's move")
  hs3.pending.at = T.now - h2.ns.GIVEUP_SECONDS - 1
  h2.ns.HousePendingCheck(h2.ns.db.house)
  pump()
  check(not hs3.pending and not ps3.pending and hs3.balance == ps3.balance, "after ten minutes it stands and both sides settle it")
end

print("9. a trade with items in it isn't a deposit")
do
  local h, p, ps2, hs2 = freshPair("E")
  local pb, hb = ps2.balance, hs2.balance
  p.env.GetTradePlayerItemLink = function(i) return i == 1 and "|Hitem:2589|h[Linen Cloth]|h" or nil end
  h.env.GetTradeTargetItemLink = p.env.GetTradePlayerItemLink
  p.ns.RequestDeposit(20 * 10000)
  T.completeTrade()
  check(ps2.balance == pb and hs2.balance == hb, "gold traded with an item is a purchase: neither ledger counts it")
  p.env.GetTradePlayerItemLink, h.env.GetTradeTargetItemLink = nil, nil
end

print("CHEAT TESTS PASSED")
