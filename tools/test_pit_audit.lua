-- Gadgetzan Deathroll audit fixes (#57): a /reload after a round doesn't flag a false
-- "unpaid" or file the round twice, a rail bettor gets the lock and result again, a round
-- held across a computer restart still settles, and a malformed rail bet in a lock is ignored.
--   node run.js test_pit_audit.lua
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run
local GOLD = 10000

local host = T.newClient("Grizzle", 1000 * GOLD)
host.fire("PLAYER_LOGIN")
host.house().seats = 8

local function seatPlayer(name)
  local p = T.newClient(name, 300 * GOLD)
  p.fire("PLAYER_LOGIN")
  T.trade(p, host)
  p.env.SlashCmdList.BILGEWATERCASINO("play Grizzle")
  pump()
  host.ns.HouseSeat(p.name)
  pump()
  p.ns.RequestDeposit(20 * GOLD)
  pump() run(0.3, true)
  T.completeTrade()
  pump()
  check(p.session().balance == 20 * GOLD and host.acct(p).balance == 20 * GOLD, name .. " seated with 20g on both books")
  return p
end
local a1, a2, rb = seatPlayer("Pitboss"), seatPlayer("Sprocket"), seatPlayer("Gizmo")
local function view(p) return p.ns.Pit.view end
local function rounds(p) return #(p.ns.db.pitRounds[p.ns.Me()] or {}) end
-- what a /reload forgets: the pit as the house last told us
local function reload(p) p.ns.Pit.view = nil end

print("1. a three-seat Last Man round with a rail bet, played out")
a1.ns.Pit.Open("last", 100, GOLD, 3)
pump()
a2.ns.Pit.Join() pump()
check(rb.ns.Pit.Bet(a1.name, GOLD), "Gizmo backs Pitboss from the rail")
pump()
a1.ns.Pit.Go() pump()
local v = view(a1)
check(v.result and not v.fault, "played, no fault")
local winner = v.result.res.winners[1] and a1 or a2
local n1, nr = rounds(winner), rounds(rb)
check(n1 == 1 and nr == 1, "the winner and the rail bettor each filed the round once")
local before = {}
for _, p in ipairs({ a1, a2, rb }) do before[p] = p.session().balance end

print("2. everyone /reloads and asks the house what's on: no false 'unpaid', nothing filed twice")
for _, p in ipairs({ a1, a2, rb }) do reload(p) p.ns.Pit.Ask() end
pump()
run(host.ns.Pit.PAY_SECONDS + 5)
for _, p in ipairs({ a1, a2, rb }) do
  local pv = view(p)
  check(pv and pv.result and not pv.fault, p.short .. " has the round's result again, no fault (" .. tostring(pv and pv.fault) .. ")")
  check(not p.ns.DisputeOpen(host.name, p.name), p.short .. " isn't frozen")
  check(p.session().balance == before[p], p.short .. "'s balance didn't move")
end
check(rounds(winner) == n1 and rounds(rb) == nr, "the history still has the round once")
check(view(rb).myRail and view(rb).lock, "the rail bettor got the lock again (before the fix only seats did)")

print("3. a round locked before the house's computer restarted still settles")
for _, p in ipairs({ a1, a2 }) do before[p] = p.session().balance end
a1.ns.Pit.Open("last", 100, GOLD, 2)
pump()
-- Sprocket's reveal never reaches the house
local deliver = T.deliverOne
T.deliverOne = function(x)
  if x == host and x.queue and x.queue[1] and x.queue[1][1] == "BWPIT" and x.queue[1][2]:match("^REV|") and x.queue[1][4] == a2.name then
    table.remove(x.queue, 1) return true
  end
  return deliver(x)
end
a2.ns.Pit.Join()
pump()
T.deliverOne = deliver
local r = host.ns.Pit.HouseState().round
check(r.state == "locked" and r.lockT, "locked and waiting on a reveal; the wall-clock time is saved with it")
-- the restart: GetTime() starts again near 0, far below the saved lockAt; the round's timer is gone
r.lockAt = T.now + 1e6
r.lockT = T.time() - host.ns.Pit.REVEAL_SECONDS - 5
check(host.ns.Pit.Overdue(r.lockAt, r.lockT, host.ns.Pit.REVEAL_SECONDS), "overdue by the wall clock")
check(not host.ns.Pit.Overdue(T.now, T.time(), host.ns.Pit.REVEAL_SECONDS), "a round locked just now isn't")
check(host.ns.Pit.Overdue(T.now + 1e6, nil, host.ns.Pit.REVEAL_SECONDS), "and an old save with no wall-clock time settles too")
run(31) pump()
check(host.ns.Pit.HouseState().round.state == "done", "the house's tidy settled it (before the fix it stayed locked, stakes held)")
check(host.ns.PitHeld(host.house()) == 0, "nothing held any more")
check(view(a1).result and view(a1).result.res.cancel and view(a1).result.res.losers[2], "Sprocket never revealed: the round is cancelled")
check(a1.session().balance == before[a1] + GOLD and host.acct(a1).balance == before[a1] + GOLD, "Pitboss got his stake back plus Sprocket's, on both books")

print("4. a lock with a malformed rail bet: ignored, the lock is reported incomplete")
local P1 = a1.ns.Pit
P1.view = { host = host.name, id = "9-test", state = "open", mode = "last", start = 100, stake = GOLD, rake = 0, reveals = {}, ls = {} }
local PH = P1.PlayerHandlers
PH.LB(host.name, "9-test", "1", a2.name, "0", tostring(GOLD))
PH.LB(host.name, "9-test", "2", a2.name, "1.5", tostring(GOLD))
PH.LB(host.name, "9-test", "3", a2.name, "1", "-5")
check(not P1.view.lb or next(P1.view.lb) == nil, "seat 0, seat 1.5 and a negative amount are all dropped")
PH.LB(host.name, "9-test", "1", a2.name, "1", tostring(GOLD))
check(P1.view.lb and P1.view.lb[1] and P1.view.lb[1].seat == 1, "a well-formed one is kept")
PH.LS(host.name, "9-test", "1.5", a2.name, ("a"):rep(64))
check(not P1.view.ls[1.5], "a seat number of 1.5 is dropped")
P1.view = nil

print("5. old and new rules don't mix (#72)")
local function said(c, pat) for i = #c.out, 1, -1 do if tostring(c.out[i]):find(pat) then return true end end end
-- an older client opens without saying which rules it plays: the house turns it away
a1.ns.Pit.Send(host.name, "OPEN", "last", 100, GOLD, 2, ("c"):rep(64))
pump()
check(said(a1, "Update Bilgewater Casino"), "an OPEN with no rules version is refused with an update note")
check(not host.ns.Pit.HouseState().round or host.ns.Pit.HouseState().round.state ~= "open", "and no round was opened")
-- a house on the old rules (its T carries no rules field): the player's client won't sit
a1.ns.Pit.PlayerHandlers.T(host.name, "", "none", "", "", "", "0", "", "", "", "0")
local ok, why = a1.ns.Pit.Open("last", 100, GOLD, 2)
check(not ok and why:find("older Deathroll rules"), "an old-rules house: the player's client won't open a round there")
a1.ns.Pit.Ask() pump()
check(view(a1).rules == a1.ns.Pit.RULES, "the real house says it's on the new rules")

print("test_pit_audit PASSED")
