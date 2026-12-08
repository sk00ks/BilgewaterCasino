-- Grim Guzzler Dice: game math for two tavern dice games, picked per roll.
--
-- HI-LO: a /roll of 1-100. Call it over or under a line you pick. "Over 50" wins on
--   51-100; "Under 50" wins on 1-49. The pay is 96 / your chance (in %), so every
--   call returns 96%: over 50 pays 1.92x, over 90 pays 9.6x, over 97 pays 32x.
-- DEATHROLL: you and the house take turns rolling. You roll 1 to the start (100,
--   1,000 or 10,000), then each roll is 1 to the last number rolled. Whoever rolls a
--   1 loses. You always roll first; from a start this big that is all but exactly
--   even (49.99% from 100). The pay is 96% over your exact chance (worked out below): 1.92x.
-- The call is picked before the roll (part of the commitment).
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor = math.floor

local G = {}
ns.DiceEngine = G
G.ID = "dice"
G.NAME = "Grim Guzzler Dice"
ns.RegisterGame(G, {
  name = "Grim Guzzler Dice", by = "Plugger Spazzring's",
  icon = { "Interface\\Icons\\INV_Misc_Dice_02", "Interface\\Icons\\INV_Misc_Dice_01", "Interface\\Icons\\INV_Drink_05" },
  blurb = "Tavern dice in the Grim Guzzler. Hi-Lo: call over or under any line on a /roll 100, from 1.92x to 32x. Or deathroll the house from 100, 1,000 or 10,000: whoever rolls a 1 loses.",
  tagline = "Hi-Lo on a /roll 100, or a deathroll against the house.",
  tags = { "table", "dice", "roll", "deathroll", "hi-lo", "over under", "tavern", "dwarf", "blackrock", "classic" },
  rtp = "96%", volatility = "Your pick", maxWin = 32, color = { 1, 0.6, 0.25 }, modes = true, table = true,
})
G.MAX_WIN_X = 32
G.RTP = 0.96
G.LINE_MIN, G.LINE_MAX = 4, 97
G.STARTS = { 100, 1000, 10000 }
G.DEFAULT = "o50"

-- Deathroll: L[n] = chance the player about to roll 1..n ends up losing.
-- L(1) = 1; L(n) = (2 + S(n-1)) / (n + 1), S(k) = sum over r = 2..k of (1 - L(r)).
local L = { [1] = 1 }
do
  local S = 0
  for n = 2, 10000 do
    L[n] = (2 + S) / (n + 1)
    S = S + (1 - L[n])
  end
end
G.DR_WIN, G.DR_PAY = {}, {}
for _, n in ipairs(G.STARTS) do
  G.DR_WIN[n] = 1 - L[n]
  G.DR_PAY[n] = floor(G.RTP / G.DR_WIN[n] * 1000) / 1000
end

-- A call: "o<line>" / "u<line>" (Hi-Lo) or "d<start>" (Deathroll).
function G.CleanMode(opt)
  opt = tostring(opt or "")
  local k, v = opt:match("^([oud])(%d+)$")
  v = tonumber(v)
  if (k == "o" or k == "u") and v and v >= G.LINE_MIN and v <= G.LINE_MAX then return k .. v end
  if k == "d" and G.DR_PAY[v] then return "d" .. v end
  return G.DEFAULT
end
function G.BuyCost() return 1 end

-- chance (0-1) and total return x for a call
function G.Odds(call)
  call = G.CleanMode(call)
  local k, v = call:match("^(%a)(%d+)$")
  v = tonumber(v)
  if k == "d" then return G.DR_WIN[v], G.DR_PAY[v] end
  local pct = k == "o" and (100 - v) or (v - 1)
  return pct / 100, floor(G.RTP * 100 / pct * 1000) / 1000
end

function G.CallLabel(call)
  call = G.CleanMode(call)
  local k, v = call:match("^(%a)(%d+)$")
  if k == "o" then return "Over " .. v end
  if k == "u" then return "Under " .. v end
  return "Deathroll from " .. v
end

function G.NewLevels() return {} end

function G.Spin(rng, _, _, opt)
  local call = G.CleanMode(opt)
  local k, v = call:match("^(%a)(%d+)$")
  v = tonumber(v)
  local _, pays = G.Odds(call)
  local steps, x = {}, 0
  if k == "d" then
    local cur, who, rolls = v, "player", 0
    while true do
      rolls = rolls + 1
      local r = floor(rng() * cur) + 1
      steps[#steps + 1] = { type = "roll", who = who, max = cur, roll = r }
      if r == 1 then
        x = who == "house" and pays or 0
        break
      end
      cur = r
      who = who == "player" and "house" or "player"
    end
    steps[#steps + 1] = { type = "deathroll_end", call = call, won = x > 0, rolls = rolls, win = x }
  else
    local r = floor(rng() * 100) + 1
    local won = (k == "o" and r > v) or (k == "u" and r < v)
    x = won and pays or 0
    steps[#steps + 1] = { type = "hilo", call = call, roll = r, line = v, over = k == "o", won = won, win = x }
  end
  steps[#steps + 1] = { type = "done", total = x, capped = false }
  return { steps = steps, totalX = x, capped = false, levels = {} }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
