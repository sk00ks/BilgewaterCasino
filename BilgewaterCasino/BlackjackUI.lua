-- Undermine Blackjack: the felt, the shoe, the cards, the action buttons and playback.
-- It sits in the shared cabinet built by UI.lua; SPIN deals a hand. Cards arrive one
-- DEAL message at a time (Session.lua); the dealer plays out when the hand settles.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.BlackjackEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local FRAME_W = H.FRAME_W
local floor, min, max, sin, random = math.floor, math.min, math.max, math.sin, math.random

local CW, CHH = 44, 62           -- a card
local FAN = 22                   -- how far each next card sits
local FELT_H = 290
local GOLD = { 1, 0.84, 0.4 }
local WIN = { 0.45, 1, 0.5 }
local LOSE = { 1, 0.4, 0.35 }
local PUSH = { 0.8, 0.85, 1 }
local REDS = { 0.82, 0.1, 0.1 }
local BLACKS = { 0.08, 0.08, 0.1 }
local CHIPC = { 0.95, 0.3, 0.2 }
local PAYC = { 0.25, 0.55, 1 }
local SUIT_TEX = { "suit_s", "suit_h", "suit_d", "suit_c" }

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end

-- what a hand's total reads like: "17", "soft 17", "21", "BUST"
local function totalText(cards)
  if #cards == 0 then return "" end
  local t, soft = G.Total(cards)
  if t > 21 then return colorText(LOSE, "BUST " .. t) end
  if G.IsBlackjack(cards) then return colorText(GOLD, "BLACKJACK") end
  return soft and t < 21 and ("soft " .. t) or tostring(t)
end

---------------------------------------------------------------------------
-- Cards
---------------------------------------------------------------------------

local function newCard(parent)
  local c = CreateFrame("Frame", nil, parent)
  c:SetSize(CW, CHH)
  c.shadow = tex(c, "BACKGROUND", "glow")
  c.shadow:SetPoint("TOPLEFT", -6, 4)
  c.shadow:SetPoint("BOTTOMRIGHT", 8, -8)
  c.shadow:SetVertexColor(0, 0, 0, 0.55)
  c.face = tex(c, "ARTWORK", "card_face")
  c.face:SetAllPoints()
  c.rank = text(c, MORPH, 13, "")
  c.rank:SetPoint("TOPLEFT", 4, -3)
  c.rank:SetShadowOffset(0, 0)
  c.small = tex(c, "OVERLAY", nil, nil, 1)
  c.small:SetSize(10, 10)
  c.small:SetPoint("TOPLEFT", c.rank, "BOTTOMLEFT", 0, -1)
  c.big = tex(c, "OVERLAY", nil, nil, 1)
  c.big:SetSize(22, 22)
  c.big:SetPoint("CENTER", 2, -6)
  c.back = tex(c, "OVERLAY", "card_back", nil, 3)
  c.back:SetAllPoints()
  c.glow = tex(c, "OVERLAY", "tileglow", "ADD", 4)
  c.glow:SetPoint("TOPLEFT", -6, 6)
  c.glow:SetPoint("BOTTOMRIGHT", 6, -6)
  c.glow:Hide()
  c:Hide()
  return c
end

local function setCard(c, card, faceUp)
  c.card = card
  local suit = G.Suit(card) + 1
  local col = (suit == 2 or suit == 3) and REDS or BLACKS
  c.rank:SetText(G.RANKS[G.Rank(card)])
  c.rank:SetTextColor(col[1], col[2], col[3])
  for _, t in ipairs({ c.small, c.big }) do
    t:SetTexture(FX.Tex(SUIT_TEX[suit]))
    t:SetVertexColor(col[1], col[2], col[3])
  end
  c.faceUp = faceUp
  c.back:SetShown(not faceUp)
  c.rank:SetShown(faceUp)
  c.small:SetShown(faceUp)
  c.big:SetShown(faceUp)
end

-- turn a card over: squeeze it to an edge, swap the side, open it back up
local function flip(c, dur)
  FX.Sound("card_flip")
  FX.Tween(dur / 2, function(k) c:SetWidth(max(1, CW * (1 - k))) end, function()
    setCard(c, c.card, true)
    FX.Tween(dur / 2, function(k) c:SetWidth(max(1, CW * k)) end, function() c:SetWidth(CW) end)
  end)
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

function UI:BuildBlackjack(parent)
  local o = { cards = {}, hands = {}, dealer = {}, free = {} }
  self.blackjack = o
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  o.stage = stage

  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(FRAME_W - 90, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.15, 0.4, 0.22)
  hd.mid = text(hd, MORPH, 12, "OUTLINE")
  hd.mid:SetPoint("CENTER")
  o.header = hd

  local felt = CreateFrame("Frame", nil, stage)
  felt:SetSize(FRAME_W - 70, FELT_H)
  felt:SetPoint("TOP", hd, "BOTTOM", 0, -6)
  o.felt = felt
  o.window = felt
  local trim = tex(felt, "BACKGROUND", nil, nil, -2)
  trim:SetColorTexture(0.75, 0.58, 0.25, 0.9)
  trim:SetPoint("TOPLEFT", -3, 3)
  trim:SetPoint("BOTTOMRIGHT", 3, -3)
  local fbg = tex(felt, "BACKGROUND", "felt", nil, -1)
  fbg:SetVertexColor(0.1, 0.42, 0.22)
  fbg:SetAllPoints()
  local glow = tex(felt, "BACKGROUND", "tileglow", "ADD", 1)
  glow:SetPoint("TOPLEFT", -20, 20)
  glow:SetPoint("BOTTOMRIGHT", 20, -20)
  glow:SetVertexColor(0.3, 1, 0.5)
  o.windowGlow = glow
  -- the rules printed on the felt, like a real table
  o.rule1 = text(felt, MORPH, 13, "OUTLINE")
  o.rule1:SetPoint("CENTER", 0, 6)
  o.rule1:SetText("|cffe8c860BLACKJACK PAYS 6 TO 5|r")
  o.rule1:SetAlpha(0.55)
  o.rule2 = text(felt, FRIZ, 9, "OUTLINE")
  o.rule2:SetPoint("TOP", o.rule1, "BOTTOM", 0, -2)
  o.rule2:SetText("|cffe8c860Dealer must hit soft 17  -  Six decks  -  Double any two  -  Split once|r")
  o.rule2:SetAlpha(0.5)
  -- the shoe, top right
  o.shoe = CreateFrame("Frame", nil, felt)
  o.shoe:SetSize(CW + 8, CHH + 6)
  o.shoe:SetPoint("TOPRIGHT", -14, -12)
  for k = 1, 4 do
    local b = tex(o.shoe, "ARTWORK", "card_back", nil, k)
    b:SetSize(CW, CHH)
    b:SetPoint("TOPLEFT", (k - 1) * 2, -(k - 1) * 1.5)
  end
  -- labels
  o.dealerLabel = text(felt, FRIZ, 10, "OUTLINE")
  o.dealerLabel:SetPoint("TOPLEFT", 16, -10)
  o.dealerLabel:SetText("|cffccccccDEALER|r")
  o.dealerTotal = text(felt, MORPH, 15, "OUTLINE")
  o.dealerTotal:SetPoint("TOPLEFT", o.dealerLabel, "BOTTOMLEFT", 0, -4)
  for h = 1, 2 do
    local hand = { total = text(felt, MORPH, 15, "OUTLINE"), banner = text(felt, MORPH, 18, "THICKOUTLINE") }
    hand.chips = CreateFrame("Frame", nil, felt)
    hand.chips:SetSize(24, 30)
    hand.chips.list = {}
    for k = 1, 4 do
      local c = tex(hand.chips, "OVERLAY", "chip", nil, k)
      c:SetSize(20, 20)
      c:SetPoint("BOTTOM", 0, (k - 1) * 3)
      hand.chips.list[k] = c
    end
    hand.pay = CreateFrame("Frame", nil, felt)
    hand.pay:SetSize(24, 30)
    hand.pay:SetPoint("LEFT", hand.chips, "RIGHT", 2, 0)
    hand.pay.list = {}
    for k = 1, 6 do
      local c = tex(hand.pay, "OVERLAY", "chip", nil, k)
      c:SetSize(20, 20)
      c:SetPoint("BOTTOM", 0, (k - 1) * 3)
      c:SetVertexColor(PAYC[1], PAYC[2], PAYC[3])
      hand.pay.list[k] = c
    end
    hand.pay:Hide()
    hand.chips:Hide()
    o.hands[h] = hand
  end

  -- the actions
  local ctl = CreateFrame("Frame", nil, stage)
  ctl:SetSize(FRAME_W - 70, 30)
  ctl:SetPoint("TOP", felt, "BOTTOM", 0, -8)
  local TINT = { 0.1, 0.35, 0.18 }
  o.btn = {}
  local acts = { { "H", "HIT" }, { "S", "STAND" }, { "D", "DOUBLE" }, { "P", "SPLIT" } }
  for i, a in ipairs(acts) do
    local b = skinButton(ctl, a[2], 104, 26, function() UI:BlackjackAct(a[1]) end, TINT)
    b:SetPoint("LEFT", 12 + (i - 1) * 114, 0)
    o.btn[a[1]] = b
  end

  self:BuildBlackjackPaytable(parent)
  self:BlackjackClear()
  self:RefreshBlackjack(S())
end

function UI:BuildBlackjackPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_blackjack")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cff60e080UNDERMINE BLACKJACK|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.1, 0.35, 0.18 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  local rows = { { "Blackjack (an ace and a ten-card, first two cards)", "6 to 5", 2.2 },
    { "Beat the dealer, or the dealer busts", "1 to 1", 2 }, { "Tie with the dealer", "push", 1 },
    { "Double down win (two bets down)", "1 to 1 on both", 4 } }
  p.rows = {}
  for i, r in ipairs(rows) do
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(FRAME_W - 110, 18)
    row:SetPoint("TOP", 0, -56 - (i - 1) * 20)
    row.name = text(row, FRIZ, 10, "OUTLINE")
    row.name:SetPoint("LEFT")
    row.name:SetText(r[1])
    row.pays = text(row, LEDF, 12, "OUTLINE")
    row.pays:SetPoint("RIGHT")
    row.label, row.x = r[2], r[3]
    p.rows[i] = row
  end
  local rules = text(p, FRIZ, 9, "OUTLINE")
  rules:SetPoint("TOP", 0, -56 - #rows * 20 - 8)
  rules:SetWidth(FRAME_W - 80)
  rules:SetJustifyH("LEFT")
  rules:SetSpacing(2)
  p.rules = rules
  self:RulesPage(p)
  p:Hide()
  self.blackjack.paytable = p
end

function UI:ToggleBlackjackPaytable()
  local p = self.blackjack.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("What comes back for a bet of " .. ns.Money(bet) .. " (your bet included)")
  for _, row in ipairs(p.rows) do row.pays:SetText(("%s   %s"):format(row.label, compact(row.x * bet))) end
  p.rules:SetText(UI.RulesText({
    { "HOW IT PLAYS", "60e080", {
      "SPIN deals: two cards to you, one up and one down to the dealer. Get closer to 21 than the dealer without going over. Picture cards count 10, an ace 1 or 11.",
      "HIT takes a card, STAND keeps your total, DOUBLE puts down a second bet for exactly one more card, SPLIT turns a pair into two hands (a second bet). One split per hand; split aces get one card each.",
      "The dealer peeks under an ace or a ten for blackjack, then draws to 17 and hits a soft 17. No insurance, no surrender.",
    } },
    { "FAIR DEALING", "ffd060", {
      "Your secret goes out with the bet; the house's seed was fixed in its chain before that. The house deals card by card and shows its seed when the hand is over, and your client checks every card it was shown.",
    } },
    UI.RulesNumbers("8", "about 98%", "perfect basic strategy"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

function UI:BlackjackMode() return "" end

-- where a card sits: the dealer's row up top, one or two hands below
local function slot(o, who, i, nHands)
  if who == 0 then return 130 + (i - 1) * FAN, -22 end
  local baseX = nHands == 1 and 170 or (who == 1 and 60 or 270)
  return baseX + (i - 1) * FAN, -168 - (i - 1) * 3
end

local function placeLabels(o, nHands)
  for h, hand in ipairs(o.hands) do
    local x, y = slot(o, h, 1, nHands)
    hand.total:ClearAllPoints()
    hand.total:SetPoint("TOPLEFT", o.felt, "TOPLEFT", x, y + 18)
    hand.banner:ClearAllPoints()
    hand.banner:SetPoint("CENTER", o.felt, "TOPLEFT", x + 40, y - CHH / 2)
    hand.chips:ClearAllPoints()
    hand.chips:SetPoint("TOPLEFT", o.felt, "TOPLEFT", x + 6, y - CHH - 12)
  end
end

function UI:BlackjackClear()
  local o = self.blackjack
  for _, c in ipairs(o.cards) do c:Hide() c.glow:Hide() o.free[#o.free + 1] = c end
  o.cards, o.dealer, o.handCards, o.nHands = {}, {}, { {}, {} }, 1
  o.dealerTotal:SetText("")
  for _, hand in ipairs(o.hands) do
    hand.total:SetText("")
    hand.banner:SetText("")
    hand.pay:Hide()
    hand.chips:Hide()
  end
  o.queue = 0
  placeLabels(o, 1)
end

function UI:RefreshBlackjack(s)
  local o = self.blackjack
  if not o then return end
  o.header.mid:SetText("|cffd0ffd8BLACKJACK PAYS 6 TO 5|r  |cffaaaaaadealer hits soft 17|r")
  local p = s and s.pending
  local v = p and p.dealt and p.table
  local can = v and v.at and not p.acting and not p.seed
  for a, b in pairs(o.btn) do
    local ok = can and v.legal[a] or false
    if ok and (a == "D" or a == "P") and s.balance < p.cost + p.bet then ok = false end
    b:SetEnabled(ok and true or false)
    b:SetLit(ok and a == "S")
  end
  -- which hand is being played
  for h, hand in ipairs(o.hands) do
    local live = v and v.at == h and #v.hands > 1
    for _, c in ipairs(o.handCards[h] or {}) do c.glow:SetShown(live or false) end
  end
end

function UI:BlackjackAct(a)
  local ok, err = ns.DealtAct(a)
  if not ok then
    if err then self.status:SetText("|cffff8080" .. err .. "|r") end
    return
  end
  local o = self.blackjack
  if a == "D" or a == "P" then
    FX.Sound("chip")
    for h = 1, 2 do if o.hands[h].chips:IsShown() then FX.Pop(o.hands[h].chips, 1.4, 1, 0.25, Ease.outBack) end end
  end
  self.status:SetText(({ H = "Hit...", S = "Stand.", D = "Double down!", P = "Split!" })[a])
  self:RefreshBlackjack(S())
end

---------------------------------------------------------------------------
-- Dealing
---------------------------------------------------------------------------

-- a card from the shoe to its slot (faceUp shows it on arrival); queued so cards come one at a time
function UI:BlackjackDealCard(card, who, i, faceUp)
  local o = self.blackjack
  local c = table.remove(o.free) or newCard(o.felt)
  o.cards[#o.cards + 1] = c
  c:SetFrameLevel(o.felt:GetFrameLevel() + 5 + i + (who == 0 and 0 or 10))
  setCard(c, card, false)
  c:SetWidth(CW)
  c.who, c.i = who, i
  if who == 0 then o.dealer[i] = c else o.handCards[who][i] = c end
  local tx, ty = slot(o, who, i, o.nHands)
  local sx, sy = (FRAME_W - 70) - 14 - CW / 2 - 4, -12 - CHH / 2
  local delay = o.queue * 0.28 * pace()
  o.queue = o.queue + 1
  c:Hide()
  FX.Wait(delay, function()
    if c.who ~= who or c.i ~= i then return end
    c:Show()
    FX.Sound("card_deal")
    FX.Tween(0.24 * pace(), function(k)
      c:ClearAllPoints()
      c:SetPoint("TOPLEFT", o.felt, "TOPLEFT", sx + (tx - sx) * k - CW / 2 + CW / 2, sy + (ty + CHH / 2 - sy) * k - CHH / 2 + CHH / 2)
    end, function()
      c:ClearAllPoints()
      c:SetPoint("TOPLEFT", o.felt, "TOPLEFT", tx, ty)
      if faceUp then flip(c, 0.14 * pace()) end
      o.queue = max(0, o.queue - 1)
    end, Ease.outCubic)
  end)
  return c
end

local function moveCard(o, c, who, i)
  c.who, c.i = who, i
  local tx, ty = slot(o, who, i, o.nHands)
  c:ClearAllPoints()
  c:SetPoint("TOPLEFT", o.felt, "TOPLEFT", tx, ty)
  FX.Pop(c, 1.12, 1, 0.2)
end

-- the house showed the table after our actions: deal what's new
function UI:BlackjackDealt(p, v)
  local o = self.blackjack
  if not o then return end
  if self.game ~= "blackjack" then self:SetGame("blackjack") end
  -- a split: the second card moves over to start the second hand
  if #v.hands == 2 and o.nHands == 1 then
    o.nHands = 2
    local moved = o.handCards[1][2]
    o.handCards[1][2] = nil
    if moved then o.handCards[2][1] = moved end
    for _, c in ipairs(o.handCards[1]) do moveCard(o, c, 1, c.i) end
    if moved then moveCard(o, moved, 2, 1) end
    placeLabels(o, 2)
    o.hands[2].chips:Show()
    FX.Sound("chips_sweep")
  end
  if #o.dealer == 0 then
    o.queue = 0
    o.hands[1].chips:Show()
    FX.Pop(o.hands[1].chips, 1.8, 1, 0.3, Ease.outBounce)
    FX.Sound("chip")
    -- the deal: you, dealer up, you, dealer hole
    local h1 = v.hands[1].cards
    self:BlackjackDealCard(h1[1], 1, 1, true)
    self:BlackjackDealCard(v.up, 0, 1, true)
    self:BlackjackDealCard(h1[2], 1, 2, true)
    o.hole = self:BlackjackDealCard(v.up, 0, 2, false)   -- the hole card's face is unknown until the seed
  end
  for h, hv in ipairs(v.hands) do
    for i, card in ipairs(hv.cards) do
      if not o.handCards[h][i] then self:BlackjackDealCard(card, h, i, true) end
    end
    -- a double: the third card goes in sideways, the chips double
    if hv.bet == 2 and not o.hands[h].doubled then
      o.hands[h].doubled = true
      for k = 3, 4 do o.hands[h].chips.list[k]:Show() end
      local last = o.handCards[h][#hv.cards]
      if last then FX.Wait(0.35 * pace(), function() last.big:SetRotation(1.57) end) end
    end
  end
  -- totals, once the cards are down
  FX.Wait((o.queue + 1) * 0.28 * pace(), function()
    for h, hv in ipairs(v.hands) do o.hands[h].total:SetText(totalText(hv.cards)) end
    o.dealerTotal:SetText(tostring(G.Value(v.up)) .. (G.Value(v.up) == 11 and " / 1" or ""))
    if v.at then
      local t = G.Total(v.hands[v.at].cards)
      self.status:SetText(#v.hands > 1 and ("|cffd0ffd8Hand " .. v.at .. ":|r " .. t .. " - your move") or ("|cffd0ffd8" .. t .. "|r - hit or stand?"))
    end
    self:RefreshBlackjack(S())
  end)
end

function UI:BlackjackStartReels()
  local o = self.blackjack
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("|cffd0ffd8Shuffling up...|r")
  self:BlackjackClear()
  for _, hand in ipairs(o.hands) do
    hand.doubled = false
    for k = 1, 4 do hand.chips.list[k]:SetVertexColor(CHIPC[1], CHIPC[2], CHIPC[3]) hand.chips.list[k]:SetShown(k <= 2) end
  end
  self.spinStarted = GetTime()
  FX.Sound("chip")
end

function UI:BlackjackAbort()
  local o = self.blackjack
  if not o then return end
  self:BlackjackClear()
end

function UI:BlackjackFrame(dt)
  local o = self.blackjack
  if not o or not o.stage:IsShown() then return end
  local t = FX.time or 0
  o.windowGlow:SetAlpha(0.22 + 0.08 * sin(t * 2))
  for h = 1, 2 do
    for _, c in ipairs(o.handCards and o.handCards[h] or {}) do
      if c.glow:IsShown() then c.glow:SetAlpha(0.35 + 0.3 * sin(t * 5)) end
    end
  end
end

---------------------------------------------------------------------------
-- Playback: the hand is settled; turn the hole card, the dealer draws, pay out
---------------------------------------------------------------------------

function UI:PlayBlackjack(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local o = self.blackjack

  self.awaiting = false
  self.playing = true
  self.bet = bet
  self.featureHit = false
  self.overlay:Hide()
  if self.bigWin then self.bigWin:Hide() end
  self.overlayActive = false
  FX.rate = 1
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end
  for _, b in pairs(o.btn) do b:SetEnabled(false) b:SetLit(false) end

  local st = res.steps[1].state
  -- the house's view (or a replay): make sure every player card is on the table
  if #o.dealer == 0 then
    o.nHands = #st.hands
    placeLabels(o, o.nHands)
    local h1 = st.hands[1].cards
    o.queue = 0
    o.hands[1].chips:Show()
    if st.hands[1].split then
      self:BlackjackDealCard(h1[1], 1, 1, true)
      self:BlackjackDealCard(st.dealer.cards[1], 0, 1, true)
      self:BlackjackDealCard(st.hands[2].cards[1], 2, 1, true)
      o.hands[2].chips:Show()
    else
      self:BlackjackDealCard(h1[1], 1, 1, true)
      self:BlackjackDealCard(st.dealer.cards[1], 0, 1, true)
      self:BlackjackDealCard(h1[2], 1, 2, true)
    end
    o.hole = self:BlackjackDealCard(st.dealer.cards[2], 0, 2, false)
  end
  for h, hand in ipairs(st.hands) do
    for i, card in ipairs(hand.cards) do
      if not o.handCards[h][i] then self:BlackjackDealCard(card, h, i, true) end
    end
    o.hands[h].total:SetText(totalText(hand.cards))
  end
  local wait = (o.queue + 1) * 0.28

  -- the hole card turns over, then the dealer draws
  W(wait, function()
    local hole = o.dealer[2]
    if hole then
      setCard(hole, st.dealer.cards[2], false)
      flip(hole, 0.22 * pace())
    end
    local dc = st.dealer.cards
    local function dealerTotal(k)
      local cards = {}
      for i = 1, k do cards[i] = dc[i] end
      o.dealerTotal:SetText(totalText(cards))
    end
    W(0.35, function() dealerTotal(2) end)
    local extra = #dc - 2
    -- the dealer must draw against a live hand: the table holds its breath
    local alive = false
    for _, hand in ipairs(st.hands) do if hand.result ~= "bust" then alive = true end end
    if extra > 0 and alive then W(0.4, function() FX.Sound("anticipation") end) end
    for i = 3, #dc do
      W(0.35 + (i - 2) * 0.55, function()
        o.queue = 0
        if alive and G.Total({ dc[1], dc[2] }) >= 12 then FX.Sound("heartbeat") end
        self:BlackjackDealCard(dc[i], 0, i, true)
        W(0.4, function() dealerTotal(i) end)
      end)
    end
    -- results
    W(0.6 + extra * 0.55 + 0.3, function()
      local totalWin = G.Payout(st.totalX, bet)
      local best
      for h, hand in ipairs(st.hands) do
        local ui = o.hands[h]
        local r = hand.result
        local label, col = ({ win = "WIN", push = "PUSH", lose = "LOSE", bust = "BUST", blackjack = "BLACKJACK!" })[r] or "", LOSE
        if r == "win" or r == "blackjack" then col = r == "blackjack" and GOLD or WIN elseif r == "push" then col = PUSH end
        ui.banner:SetText(colorText(col, label))
        FX.Pop(ui.chips, 1.3, 1, 0.3, Ease.outBack)
        if r == "win" or r == "blackjack" then
          -- the house pays alongside: blue chips stack up
          local nPay = r == "blackjack" and 4 or hand.bet * 2
          for k = 1, 6 do ui.pay.list[k]:SetShown(k <= nPay) end
          ui.pay:Show()
          FX.Pop(ui.pay, 1.8, 1, 0.35, Ease.outBounce)
          local x, y = FX.Pos(ui.pay)
          FX.CoinBurst(x, y, r == "blackjack" and 16 or 8, r == "blackjack" and 1.1 or 0.7)
          for _, c in ipairs(o.handCards[h]) do c.glow:Show() end
        elseif r == "lose" or r == "bust" then
          FX.Fade(ui.chips, 1, 0.25, 0.4)
        end
        best = best or r
        if r == "blackjack" then best = r end
      end
      if win > 0 then
        FX.Sound(st.totalX >= 4 and "win_big" or "win_small")
        FX.Sound("chips_win")
        self.lightMode = "win"
        FX.CountUp(self.winLED.value, 0, totalWin, 0.6 * pace(), ns.Money, nil, false)
      end
      if best == "blackjack" then
        self.featureHit = true
        FX.Voice("blackjack", "feature")
        FX.Shake(self.content, 5, 0.4)
        self:ShowOverlay("BLACKJACK!", colorText(GOLD, "PAYS 6 TO 5"), GOLD)
        W(1.8, function() self:HideOverlay() end)
      elseif st.dealerBJ and st.peeked then
        self.status:SetText("|cffff8080Dealer has blackjack.|r")
        FX.Voice("blackjack", "lose")
      elseif win == 0 then
        FX.Sound("chips_sweep")
        if random() < 0.25 then FX.Voice("blackjack", "lose") end
      end
      if not (st.dealerBJ and st.peeked) then
        local dt = G.Total(st.dealer.cards)
        local parts = {}
        for h, hand in ipairs(st.hands) do parts[h] = (#st.hands > 1 and ("Hand " .. h .. " ") or "") .. (({ win = "wins", push = "pushes", lose = "loses", bust = "busts", blackjack = "blackjack!" })[hand.result] or "") end
        self.status:SetText(("Dealer %s - %s%s"):format(dt > 21 and colorText(WIN, "busts") or ("has " .. dt), table.concat(parts, ", "),
          win > 0 and ("  " .. compact(totalWin)) or ""))
      end
      W(best == "blackjack" and 2.2 or 1.2, function()
        self:FinishPlay(res.steps[2], bet, win, s, balanceBefore, balanceAfter, W)
      end)
    end)
  end)
end

ns.On("DEALT", function(p, v) UI:BlackjackDealt(p, v) end)
ns.On("DEALT_ACT", function() UI:RefreshBlackjack(S()) end)
