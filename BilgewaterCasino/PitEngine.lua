-- Gadgetzan Deathroll: a player-vs-player deathroll for 2 to 8 players at a house's table.
--
-- Everyone at the round rolls in turn, 1 to the last number rolled; whoever rolls a 1 is out.
--   LAST MAN STANDING  the one who rolls a 1 drops out and the range goes back to the start;
--                      the last player left takes the pot. Heads-up this pays the winner 2x.
--   SUDDEN DEATH       the first 1 ends it: that player loses their stake and everyone
--                      else splits the pot.
-- The house takes no side and risks no gold: the pot is the players' stakes. It may take a
-- rake of 0 to 3% (its own setting, shown before anyone sits, signed into the round).
--
-- Who rolls what is fixed before the first roll: every seated player commits to a secret
-- (sends its hash), and the rolls come from the hash of the round id and every secret in
-- seat order. No client, the house's included, can pick a number. Play() is deterministic:
-- every client computes the same rolls from the same secrets (Pit.lua runs the protocol).
--
-- A seat whose secret never comes in CANCELS the round (owner, 2026-12-10, #72): nobody rolls,
-- every seat that revealed gets its stake back plus an even share of the missing seats'
-- stakes, rail bets come back, and there is no rake. (Before, the round was played without
-- that seat. That gave a second, different round to whoever could see the other secrets
-- first and hold one back: the house, with two of its own characters seated. Now holding a
-- secret back can only cancel, at the cost of that seat's whole stake.)
local ADDON, ns = ...
local floor = math.floor
local sha256 = ns.sha256

local G = {}
ns.PitEngine = G
G.ID = "pit"
G.NAME = "Gadgetzan Deathroll"
ns.RegisterGame(G, {
  name = "Gadgetzan Deathroll", by = "Marin Noggenfogger's",
  icon = { "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", "Interface\\Icons\\INV_Misc_Dice_01", "Interface\\Icons\\INV_Misc_Coin_01" },
  blurb = "Deathroll the other players at this table, 2 to 8 at once. Last Man Standing or Sudden Death. The pot is the players' own stakes: the house only referees.",
  tagline = "Player vs player deathroll, 2 to 8 seats.",
  tags = { "table", "dice", "roll", "deathroll", "pvp", "players", "multiplayer", "gadgetzan", "goblin", "pot" },
  rtp = "100% less rake", volatility = "Your pick", maxWin = 8, color = { 1, 0.35, 0.2 }, table = true, pvp = true,
})
-- The house risks nothing on a round, so no max bet comes from its bankroll. MAX_WIN_X is the
-- biggest pot one stake can win (8 seats); it only sizes the "top win" shown in lists.
G.MAX_WIN_X = 8
G.RTP = 1
G.STARTS = { 100, 1000, 10000 }
G.MODES = { "last", "sudden" }
G.MODE_NAME = { last = "Last Man Standing", sudden = "Sudden Death" }
G.MIN_SEATS, G.MAX_SEATS = 2, 8
G.RAKE_MAX = 3            -- percent; the house picks 0, 1, 2 or 3 (default 0)
G.MAX_ROLLS = 4000        -- a safety stop; from 10,000 a whole 8-seat round averages under 100
G.DEFAULT = "last"

function G.IsMode(m) return m == "last" or m == "sudden" end
function G.IsStart(n)
  n = tonumber(n)
  for _, s in ipairs(G.STARTS) do if s == n then return true end end
  return false
end
function G.CleanRake(r)
  r = floor(tonumber(r) or 0)
  if r < 0 then r = 0 end
  if r > G.RAKE_MAX then r = G.RAKE_MAX end
  return r
end

-- The slot-style spin API is never used: rounds don't go through SPIN (House.lua refuses them).
function G.CleanMode(opt) return G.IsMode(opt) and opt or G.DEFAULT end
function G.NewLevels() return {} end
function G.Spin() return { steps = { { type = "done", total = 0 } }, totalX = 0, capped = false, levels = {} } end
function G.Payout(totalX, bet) return floor(totalX * bet + 1e-9) end

-- The commitment a seat sends: the hash of its secret.
function G.Commit(secret) return sha256("BILGEWATER-PIT-SECRET|" .. tostring(secret)) end

-- The round's seed: the round id and every revealed secret, in seat order.
-- secrets[i] = the secret of seat i, or false for a seat that never revealed.
function G.Seed(rid, secrets)
  local parts = { "BILGEWATER-PIT", tostring(rid) }
  for i = 1, #secrets do parts[#parts + 1] = secrets[i] or "-" end
  return sha256(table.concat(parts, "|"))
end

-- Play a round. n seats (in seat order), alive[i] = false for seats that never revealed: if
-- any did, the round is cancelled with no roll (res.cancel, res.revealed). Returns
--   { steps = { {type="roll", seat, max, roll}, {type="out", seat, place}, {type="reset", start} ... },
--     winners = { seat = true }, losers = { seat = true }, order = { seats in the order they went out },
--     rolls = count, opener = seat }
-- rng: a stream of floats in [0,1) (Fair.Stream).
function G.Play(rng, n, mode, start, alive)
  mode = G.CleanMode(mode)
  start = tonumber(start) or 100
  local live, steps, order = {}, {}, {}
  for i = 1, n do
    if not alive or alive[i] ~= false then live[#live + 1] = i
    else
      order[#order + 1] = i
      steps[#steps + 1] = { type = "out", seat = i, place = n - #order + 1, why = "noreveal" }
    end
  end
  local res = { steps = steps, winners = {}, losers = {}, order = order, rolls = 0 }
  for _, i in ipairs(order) do res.losers[i] = true end
  if #live == 0 then res.void = true return res end
  if #order > 0 then
    -- someone's secret is missing: no roll, the round is cancelled (see the top of this file)
    res.cancel, res.revealed = true, live
    steps[#steps + 1] = { type = "cancel", seats = live }
    return res
  end
  -- the opener is drawn from the seed, so sitting first is no edge
  local turn = floor(rng() * #live) + 1
  res.opener = live[turn]
  local cur = start
  while true do
    local seat = live[turn]
    res.rolls = res.rolls + 1
    local r = floor(rng() * cur) + 1
    if res.rolls >= G.MAX_ROLLS then r = 1 end
    steps[#steps + 1] = { type = "roll", seat = seat, max = cur, roll = r }
    if r == 1 then
      order[#order + 1] = seat
      res.losers[seat] = true
      table.remove(live, turn)
      steps[#steps + 1] = { type = "out", seat = seat, place = #live + 1 }
      if mode == "sudden" or #live == 1 then break end
      -- the range goes back to the start; the next player in seat order opens it
      if turn > #live then turn = 1 end
      cur = start
      steps[#steps + 1] = { type = "reset", start = start, seat = live[turn] }
    else
      cur = r
      turn = turn % #live + 1
    end
  end
  for _, i in ipairs(live) do res.winners[i] = true end
  steps[#steps + 1] = { type = "win", seats = live }
  return res
end

-- Who gets what. stake = each seat's stake, n = seats, winners = { seat = true }.
-- The pot is n stakes; the rake (percent, rounded down to the copper) comes off it, and
-- the rest is split evenly among the winners; the odd coppers go one each to the first
-- winners in seat order. Returns payouts[seat] (0 for losers), rake, pot.
-- A void round (nobody revealed) refunds every stake and takes no rake. A cancelled one (some
-- secrets missing) pays each seat that revealed its stake plus a share of the missing stakes.
function G.Settle(stake, n, res, rake)
  local pot = stake * n
  local pay = {}
  for i = 1, n do pay[i] = 0 end
  if res.void then
    for i = 1, n do pay[i] = stake end
    return pay, 0, pot
  end
  if res.cancel then
    -- each seat that revealed: its stake back, plus an even share of the missing stakes
    -- (odd coppers one each to the first in seat order); no rake
    local back = {}
    for i = 1, n do if not res.losers[i] then back[#back + 1] = i end end
    local forfeit = stake * (n - #back)
    local share = floor(forfeit / #back)
    local odd = forfeit - share * #back
    for k, i in ipairs(back) do pay[i] = stake + share + (k <= odd and 1 or 0) end
    return pay, 0, pot
  end
  local cut = floor(pot * G.CleanRake(rake) / 100)
  local w = {}
  for i = 1, n do if res.winners[i] then w[#w + 1] = i end end
  local left = pot - cut
  local share = floor(left / #w)
  local odd = left - share * #w
  for k, i in ipairs(w) do pay[i] = share + (k <= odd and 1 or 0) end
  return pay, cut, pot
end

-- Rail bets: players at the table who aren't in a Last Man round can back one seat. The
-- rail pool is shared out among everyone who backed the winner, in proportion to what they
-- put in, less the same rake; odd coppers go one each to the first backers by name. If
-- nobody backed the winner (or the round is void or cancelled) every rail bet is handed back, no rake.
-- bets: { { name, seat, amount } ... } sorted by name. Returns pays[k] (by bet), rake.
G.RAIL_MODES = { last = true }
function G.SortBets(bets)
  table.sort(bets, function(a, b) return a.name < b.name end)
  return bets
end
function G.SettleRail(bets, res, rake)
  local pays, pool, backed = {}, 0, 0
  for k, b in ipairs(bets) do
    pays[k] = 0
    pool = pool + b.amount
    if res.winners[b.seat] then backed = backed + b.amount end
  end
  if res.void or res.cancel or backed == 0 then
    for k, b in ipairs(bets) do pays[k] = b.amount end
    return pays, 0, pool
  end
  local cut = floor(pool * G.CleanRake(rake) / 100)
  local left, given = pool - cut, 0
  local win = {}
  for k, b in ipairs(bets) do
    if res.winners[b.seat] then
      -- in floating point: left * amount can pass 2^31 (the harness's integers wrap there)
      local share = floor((left + 0.0) * b.amount / backed)
      pays[k] = share
      given = given + share
      win[#win + 1] = k
    end
  end
  local odd = left - given
  local i = 1
  while odd > 0 and #win > 0 do
    pays[win[i]] = pays[win[i]] + 1
    odd = odd - 1
    i = i % #win + 1
  end
  return pays, cut, pool
end

-- The text the house signs when a round locks: every term of the round and every seat's
-- commitment (and every rail bet). Each client rebuilds it and checks the house's signature, and that its own
-- commitment is in it, before revealing its secret.
function G.LockText(host, rid, mode, start, stake, rake, seats, bets)
  local parts = { "BILGEWATER-PIT-LOCK", tostring(host), tostring(rid), tostring(mode), ("%.0f"):format(start),
    ("%.0f"):format(stake), tostring(rake) }
  for i = 1, #seats do parts[#parts + 1] = seats[i].name .. ":" .. seats[i].commit end
  for _, b in ipairs(bets or {}) do parts[#parts + 1] = ("R:%s:%d:%.0f"):format(b.name, b.seat, b.amount) end
  return table.concat(parts, "|")
end

-- The text the house signs when a round is settled (its result and every payout).
function G.ResultText(host, rid, lockHash, pays, rake, railPays, railRake)
  local p, q = {}, {}
  for i = 1, #pays do p[i] = ("%.0f"):format(pays[i]) end
  for i = 1, #(railPays or {}) do q[i] = ("%.0f"):format(railPays[i]) end
  return table.concat({ "BILGEWATER-PIT-RESULT", tostring(host), tostring(rid), tostring(lockHash), table.concat(p, ","), ("%.0f"):format(rake),
    table.concat(q, ","), ("%.0f"):format(railRake or 0) }, "|")
end
