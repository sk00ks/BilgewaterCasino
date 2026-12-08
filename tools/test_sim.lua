-- Busy-house rehearsal (Sim.lua): bot seats against a pretend house in one client.
-- The house code is the real one; every bot checks its seeds and balances. Under load
-- the house must always cover every spin in flight and turn down every over-limit bet.
-- Nothing may reach the wire, and the real house and seat stay untouched.
-- node run.js test_sim.lua
local T = dofile("harness.lua")
local check, run = T.check, T.run

local c = T.newClient("Sassy", 300 * 10000)
c.fire("PLAYER_LOGIN")
local ns = c.ns
local Sim = ns.Sim

-- every whisper or addon message that leaves the client
local sent = 0
local realRaw = ns.SendRaw
ns.SendRaw = function(msg, chan, target)
  if type(target) == "string" and target:find("(bot)", 1, true) then sent = sent + 1 end
  return realRaw(msg, chan, target)
end

local function problems(st) return st.seedBad + st.balBad + st.uncovered + st.overTaken end

-- 1. eight bots, a mid-sized house
local r = Sim.Start({ bots = 8, bank = 20000, rate = 10 })
run(60)
r.paused = true -- let every spin in flight settle before counting
run(3)
local st = r.st
print(("  ..  8 bots: %d spins, %d refused, %d over-limit probes, held up to %s"):format(st.spins, st.refused, st.overTried, ns.Money(st.maxHeld, true)))
check(st.spins >= 300, "8 bots spun (" .. st.spins .. " spins in a minute)")
check(st.seedOK >= st.spins and st.seedBad == 0, "every seed matched its commitment")
check(st.balOK + st.lost == st.spins and st.balBad == 0, "every balance matched what the bot worked out")
check(st.uncovered == 0, "the house could always cover every spin in flight")
check(st.overTaken == 0, "no bet over the house's limit was taken")
check(ns.HouseSeated(r.H) == 8, "the table stayed full")
check(st.maxHeld > 0, "spins in flight held gold back")
-- the books agree: house net = what came in minus what went out
local h = Sim.HouseNow(r)
check(h.gold == r.startMoney + st.deposits - st.cashouts, "house gold = start + deposits - cash-outs")
local inFlight = 0
for _, a in pairs(r.H.accounts) do if a.pending then inFlight = inFlight + a.pending.cost end end
check(inFlight == 0, "paused: nothing left in flight")
check(h.gold - h.owed == r.startMoney + h.net, "what the house is up = bets in minus wins out (" .. ns.Money(h.net, true) .. ")")
local owed = 0
for name, b in pairs(r.bots) do
  local a = r.H.accounts[name]
  if a and not b.gone and not b.pending and not a.pending then
    check(a.balance == b.balance, name .. ": bot and house agree on the balance (" .. ns.Money(b.balance, true) .. ")")
  end
end
Sim.Stop()
check(Sim.run == nil, "stopped")
run(2)

-- 2. forty bots at a small house: max bets shrink, the house still covers everything
r = Sim.Start({ bots = 40, bank = 1000, rate = 20 })
run(30)
st = r.st
print(("  ..  40 bots: %d spins, %d refused, %d joined, %d left, held up to %s of %s"):format(st.spins, st.refused,
  st.joins, st.leaves, ns.Money(st.maxHeld, true), ns.Money(r.H.fakeMoney, true)))
for why, k in pairs(st.reasons) do print(("  ..     %d x %s"):format(k, why)) end
check(st.spins >= 300, "40 bots spun (" .. st.spins .. ")")
check(ns.HouseSeated(r.H) >= 36, "the table stayed (nearly) full: " .. ns.HouseSeated(r.H))
check(problems(st) == 0, "no check failed with 40 seats (" .. problems(st) .. ")")
for _, f in ipairs(st.fair) do print("  !!  " .. f) end
-- 3. resizing and the rate while it runs
Sim.SetSize(4)
r.H.seats = 4
Sim.SetRate(5)
run(20)
check(r.size == 4, "size can change mid-run")
Sim.Stop()

-- 4. nothing left the client, and the real house and seat were never touched
check(sent == 0, "no message was sent to a bot over the wire")
check(next(ns.db.house.accounts) == nil, "the real house has no accounts from the rehearsal")
check(ns.db.session == nil, "you weren't seated anywhere")
check(ns.practiceHouse == nil, "the practice table wasn't touched")


-- 6. the window builds and refreshes
Sim.Toggle()
run(1)
print("BUSY HOUSE REHEARSAL TESTS PASSED")
