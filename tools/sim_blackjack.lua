-- Return check for BlackjackEngine.lua: plays perfect basic strategy for these rules
-- (6 decks, dealer hits soft 17, double after split, no surrender) hand after hand,
-- replaying each hand through G.Play exactly as the two clients do.
-- node run.js sim_blackjack.lua [hands] [seed]
local root = "../GallywixEmporium/"
local ns = { RegisterGame = function() end }
assert(loadfile(root .. "BlackjackEngine.lua"))("GallywixEmporium", ns)
local G = ns.BlackjackEngine

local N = tonumber(ARGS[1]) or 300000
local seed0 = tonumber(ARGS[2]) or 20261204

local function lcg(seed)
  local x = seed % 2147483647
  if x <= 0 then x = x + 2147483646 end
  return function() x = (x * 16807) % 2147483647 return x / 2147483647 end
end

-- Basic strategy, 6 decks, H17, DAS. up: dealer up value 2..11 (11 = ace).
-- Returns the wanted action; the caller falls back when it isn't legal.
local function want(cards, up, canSplit)
  local t, soft = G.Total(cards)
  local r1, r2 = G.Rank(cards[1]), cards[2] and G.Rank(cards[2])
  if canSplit and #cards == 2 and r1 == r2 then
    local v = G.Value(cards[1])
    if v == 11 or v == 8 then return "P" end
    if v == 9 and up ~= 7 and up ~= 10 and up ~= 11 then return "P" end
    if v == 7 and up <= 7 then return "P" end
    if v == 6 and up <= 6 then return "P" end
    if v == 4 and (up == 5 or up == 6) then return "P" end
    if (v == 3 or v == 2) and up <= 7 then return "P" end
  end
  if soft then
    if t >= 20 then return "S" end
    if t == 19 then return up == 6 and "Ds" or "S" end
    if t == 18 then
      if up <= 6 then return "Ds" end
      if up <= 8 then return "S" end
      return "H"
    end
    if t == 17 then return (up >= 3 and up <= 6) and "D" or "H" end
    if t == 16 or t == 15 then return (up >= 4 and up <= 6) and "D" or "H" end
    return (up == 5 or up == 6) and "D" or "H"    -- soft 13, 14
  end
  if t >= 17 then return "S" end
  if t >= 13 then return up <= 6 and "S" or "H" end
  if t == 12 then return (up >= 4 and up <= 6) and "S" or "H" end
  if t == 11 then return "D" end
  if t == 10 then return up <= 9 and "D" or "H" end
  if t == 9 then return (up >= 3 and up <= 6) and "D" or "H" end
  return "H"
end

local function decide(st)
  local h = st.hands[st.at]
  local up = G.Value(st.dealer.cards[1])
  local a = want(h.cards, up, st.legal.P)
  if a == "Ds" then a = st.legal.D and "D" or "S" end
  if a == "D" and not st.legal.D then a = "H" end
  if a == "P" and not st.legal.P then a = want(h.cards, up, false) if a == "Ds" then a = "S" end if a == "D" then a = "H" end end
  if not st.legal[a] then a = "S" end
  return a
end

local ret, staked, hands = 0, 0, 0
local counts = { blackjack = 0, push = 0, win = 0, lose = 0, bust = 0, split = 0, double = 0 }
local sq = 0
local t0 = os.clock()
for i = 1, N do
  local seed = seed0 + i * 7919
  local acts = ""
  local st
  for _ = 1, 30 do
    st = G.Play(lcg(seed), acts)
    if st.phase == "done" then break end
    acts = acts .. decide(st)
  end
  -- settle the way the house does: the whole hand as a spin
  local res = G.Spin(lcg(seed), nil, false, acts)
  assert(res.totalX == st.totalX, "spin and play disagree on hand " .. i)
  local cost = G.BuyCost(acts)
  ret, staked, hands = ret + res.totalX, staked + cost, hands + 1
  local net = res.totalX - cost
  sq = sq + net * net
  if acts:find("P") then counts.split = counts.split + 1 end
  if acts:find("D") then counts.double = counts.double + 1 end
  for _, h in ipairs(st.hands) do if h.result then counts[h.result] = (counts[h.result] or 0) + 1 end end
end
local edge = (staked - ret) / hands               -- per initial bet, the usual way to quote it
local sd = math.sqrt(sq / hands)
print(("%d hands in %.1fs"):format(hands, os.clock() - t0))
print(("return per initial bet: %.3f%%  (house edge %.3f%% +/- %.3f%%)"):format(100 - edge * 100, edge * 100, 196 * sd / math.sqrt(hands)))
print(("return per gold wagered: %.3f%%"):format(ret / staked * 100))
print(("blackjacks %.2f%%  splits %.2f%%  doubles %.2f%%  hand sd %.2f"):format(counts.blackjack / hands * 100, counts.split / hands * 100, counts.double / hands * 100, sd))
