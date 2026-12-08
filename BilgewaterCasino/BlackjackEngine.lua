-- Undermine Blackjack: game math.
--
-- A modern Vegas shoe game, the rules printed on the felt:
--   6 decks, a fresh shoe every hand. Blackjack pays 6 to 5. Dealer hits soft 17.
--   The dealer peeks under an ace or a ten: a dealer blackjack ends the hand
--   (a player blackjack against it pushes). Double on any first two cards.
--   Split one pair (same rank) once; double after a split is allowed; split aces
--   take one card each, and 21 after a split is not a blackjack. No insurance,
--   no surrender. With perfect basic strategy this returns about 98%
--   (tools/sim_blackjack.lua).
--
-- Fairness (see BLACKJACK_PROPOSAL.md): the player reveals their secret with the
-- bet, the house deals card by card and reveals its seed when the hand is over.
-- A hand is fully decided by the shoe (from seed + secret) and the player's
-- actions, so the actions are the "mode" both sides replay:
--   opt = the actions in order, one letter each: H hit, S stand, D double, P split.
-- Play() is deterministic: same rng stream, same actions, same hand on both clients.
local ADDON, ns = ...
local floor, min = math.floor, math.min

local G = {}
ns.BlackjackEngine = G
G.ID = "blackjack"
G.NAME = "Undermine Blackjack"
ns.RegisterGame(G, {
  name = "Undermine Blackjack", by = "Baron Revilgaz's",
  icon = { "Interface\\Icons\\INV_Misc_Ticket_Tarot_Furies", "Interface\\Icons\\INV_Misc_Coin_02", "Interface\\Icons\\INV_Misc_Coin_01" },
  blurb = "Shoe blackjack at a goblin table, dealt one card at a time. Six decks, blackjack pays 6 to 5, the dealer hits soft 17. Double any two cards, split a pair once.",
  tagline = "Beat the dealer to 21. Hit, stand, double or split.",
  tags = { "table", "blackjack", "21", "twenty-one", "cards", "dealer", "goblin", "undermine", "classic", "vegas" },
  rtp = "98%", volatility = "Low", maxWin = 8, color = { 0.15, 0.55, 0.3 }, modes = true, table = true, dealt = true,
})
G.MAX_WIN_X = 8      -- split, both hands doubled and won: 2 hands x 2 bets x 2
G.DECKS = 6
G.MAX_ACTIONS = 24
G.BJ_PAYS = 1.2      -- 6 to 5

---------------------------------------------------------------------------
-- Cards: 1..52; rank 1 (ace) .. 13 (king), suit 0..3
---------------------------------------------------------------------------
G.RANKS = { "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K" }
G.SUITS = { "s", "h", "d", "c" }
function G.Rank(c) return (c - 1) % 13 + 1 end
function G.Suit(c) return floor((c - 1) / 13) end
function G.Value(c) local r = G.Rank(c) return r == 1 and 11 or min(10, r) end
function G.CardName(c) return G.RANKS[G.Rank(c)] .. G.SUITS[G.Suit(c) + 1] end

-- Hand total; soft when an ace still counts 11.
function G.Total(cards)
  local t, aces = 0, 0
  for _, c in ipairs(cards) do
    local v = G.Value(c)
    t = t + v
    if v == 11 then aces = aces + 1 end
  end
  while t > 21 and aces > 0 do t, aces = t - 10, aces - 1 end
  return t, aces > 0
end
function G.IsBlackjack(cards) return #cards == 2 and (G.Total(cards)) == 21 end

-- A fresh shoe: each draw takes a random card from the ones left (a shuffle, one card at a time).
-- (Fisher-Yates kept sparse: position i holds card (i - 1) % 52 + 1 until a draw moves another card there.)
function G.Shoe(rng)
  local moved, n = {}, 52 * G.DECKS
  return function()
    local j = floor(rng() * n) + 1
    local c = moved[j] or ((j - 1) % 52 + 1)
    moved[j] = moved[n] or ((n - 1) % 52 + 1)
    n = n - 1
    return c
  end
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------

function G.CleanMode(opt)
  opt = tostring(opt or ""):upper():gsub("[^HSDP]", "")
  return opt:sub(1, G.MAX_ACTIONS)
end
-- What the hand has cost, in bets: 1, plus 1 for each double or split.
function G.BuyCost(opt)
  local _, extra = G.CleanMode(opt):gsub("[DP]", "")
  return 1 + extra
end
function G.NewLevels() return {} end

local function legal(hand, nHands)
  local first = #hand.cards == 2 and not hand.acted
  local L = { H = not hand.splitAces, S = true }
  L.D = first and not hand.splitAces
  L.P = first and nHands == 1 and G.Rank(hand.cards[1]) == G.Rank(hand.cards[2])
  return L
end
G.Legal = legal

-- Play the hand: deal, take the actions in order, then the dealer.
-- finish: true when the hand must end now (resolving it): any hand still waiting stands.
-- Returns the table state:
--   hands = { { cards, bet (1 or 2), done, bust, split, splitAces, result } }, dealer = { cards },
--   at = the hand waiting for an action (nil when the hand is over), legal = that hand's legal actions,
--   used = how many actions were played, phase = "act" or "done", totalX, dealerBJ, playerBJ.
function G.Play(rng, opt, finish)
  local draw = G.Shoe(rng)
  local acts = G.CleanMode(opt)
  local st = { hands = {}, dealer = { cards = {} }, used = 0, totalX = 0 }
  local hand = { cards = {}, bet = 1 }
  st.hands[1] = hand
  -- the deal: player, dealer up, player, dealer hole
  hand.cards[1] = draw()
  st.dealer.cards[1] = draw()
  hand.cards[2] = draw()
  st.dealer.cards[2] = draw()
  local up = G.Value(st.dealer.cards[1])
  st.dealerBJ = G.IsBlackjack(st.dealer.cards)
  st.playerBJ = G.IsBlackjack(hand.cards)
  st.peeked = up == 11 or up == 10

  local function settle()
    st.phase, st.at, st.legal = "done", nil, nil
    local dealer = st.dealer.cards
    if st.dealerBJ and st.peeked then
      hand.result = st.playerBJ and "push" or "lose"
      st.totalX = st.playerBJ and 1 or 0
      return st
    end
    if st.playerBJ then
      hand.result = "blackjack"
      st.totalX = 1 + G.BJ_PAYS
      return st
    end
    -- the dealer draws only if some hand is still alive
    local alive = false
    for _, h in ipairs(st.hands) do if not h.bust then alive = true end end
    if alive then
      while true do
        local t, soft = G.Total(dealer)
        if t > 17 or (t == 17 and not soft) then break end
        dealer[#dealer + 1] = draw()
      end
    end
    local dt = G.Total(dealer)
    st.dealerTotal = dt
    local x = 0
    for _, h in ipairs(st.hands) do
      local pt = G.Total(h.cards)
      if h.bust then h.result = "bust"
      elseif dt > 21 or pt > dt then h.result = "win" x = x + 2 * h.bet
      elseif pt == dt then h.result = "push" x = x + h.bet
      else h.result = "lose" end
    end
    st.totalX = x
    return st
  end

  -- a dealer blackjack (after the peek) or a player blackjack ends it at once
  if (st.dealerBJ and st.peeked) or st.playerBJ then return settle() end

  local k = 1
  local h = 1
  while h <= #st.hands do
    local cur = st.hands[h]
    if #cur.cards < 2 then cur.cards[2] = draw() end      -- a split hand gets its second card now
    if cur.splitAces then cur.done = true end
    if (G.Total(cur.cards)) >= 21 then cur.done = true end
    while not cur.done do
      local a = acts:sub(k, k)
      local L = legal(cur, #st.hands)
      if a == "" then
        if finish then a = "S" else
          st.phase, st.at, st.legal = "act", h, L
          return st
        end
      else
        k = k + 1
        st.used = k - 1
        if not L[a] then a = "S" end                      -- an illegal action stands (the house never sends one)
      end
      if a == "S" then
        cur.done = true
      elseif a == "H" then
        cur.cards[#cur.cards + 1] = draw()
        cur.acted = true
        local t = G.Total(cur.cards)
        if t > 21 then cur.bust, cur.done = true, true elseif t == 21 then cur.done = true end
      elseif a == "D" then
        cur.bet = 2
        cur.cards[#cur.cards + 1] = draw()
        cur.acted, cur.doubled, cur.done = true, true, true
        if G.Total(cur.cards) > 21 then cur.bust = true end
      elseif a == "P" then
        local second = { cards = { cur.cards[2] }, bet = 1, split = true }
        cur.cards[2] = nil
        cur.split = true
        if G.Rank(cur.cards[1]) == 1 then cur.splitAces, second.splitAces = true, true end
        st.hands[2] = second
        cur.cards[2] = draw()
        if cur.splitAces then cur.done = true end
        if (G.Total(cur.cards)) >= 21 then cur.done = true end
      end
    end
    h = h + 1
  end
  return settle()
end

-- The whole hand as a spin (used to settle it): any hand still waiting stands.
function G.Spin(rng, _, _, opt)
  local st = G.Play(rng, opt, true)
  local x = st.totalX
  local steps = {
    { type = "hand", state = st, win = x, actions = G.CleanMode(opt) },
    { type = "done", total = x, capped = false },
  }
  return { steps = steps, totalX = x, capped = false, levels = {} }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end

-- The table as the player may see it mid-hand (the hole card hidden), for the wire:
-- "<hand>;<hand>/<dealer up>/<at>/<legal>" with cards as numbers joined by dots ("|" is the wire's separator).
function G.Visible(st)
  local hs = {}
  for i, h in ipairs(st.hands) do
    local cs = {}
    for j, c in ipairs(h.cards) do cs[j] = tostring(c) end
    hs[i] = table.concat(cs, ".") .. (h.bet == 2 and "x2" or "")
  end
  local L = ""
  if st.legal then for _, a in ipairs({ "H", "S", "D", "P" }) do if st.legal[a] then L = L .. a end end end
  return table.concat(hs, ";") .. "/" .. tostring(st.dealer.cards[1]) .. "/" .. tostring(st.at or 0) .. "/" .. L
end

-- Read a Visible() string back: { hands = { { cards, bet } }, up, at, legal }
function G.ParseVisible(s)
  s = tostring(s or "")
  local hs, up, at, L = s:match("^([^/]*)/(%d+)/(%d+)/([HSDP]*)$")
  if not hs or not hs:match("^[%d.;x]*$") then return nil end
  local v = { hands = {}, up = tonumber(up), at = tonumber(at), legal = {} }
  for part in hs:gmatch("[^;]+") do
    local bet = part:find("x2$") and 2 or 1
    local cards = {}
    for c in part:gsub("x2$", ""):gmatch("%d+") do
      local n = tonumber(c)
      if n < 1 or n > 52 then return nil end
      cards[#cards + 1] = n
    end
    v.hands[#v.hands + 1] = { cards = cards, bet = bet }
  end
  if v.up < 1 or v.up > 52 then return nil end
  for a in L:gmatch(".") do v.legal[a] = true end
  if v.at == 0 then v.at = nil end
  return v
end
