-- Drek'thar's Spirit Wolves (Wolf Run Eclipse rules): the machine's reel window,
-- the four moon meters, the Spirit Wheel, paytable and spin playback. It sits in
-- the shared cabinet built by UI.lua and swaps in when the game is picked.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.WolfEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton, tooltip = H.tex, H.text, H.compact, H.skinButton, H.tooltip
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local CELL, GAP, SYM_H, GRID_W, FRAME_W = H.CELL, H.GAP, H.SYM_H, H.GRID_W, H.FRAME_W
local floor, min, max, sin, cos, pi, random = math.floor, math.min, math.max, math.sin, math.cos, math.pi, math.random

local ROWS = G.ROWS
local VIS = SYM_H * ROWS - GAP
local WILD, SCAT, WHEEL = G.WILD, G.SCAT, G.WHEEL
local ICE = { 0.35, 0.65, 1 }
local TOTEM = { 0.55, 0.9, 0.7 }
local WHEELC = { 0.8, 0.6, 1 }
local GRANDC = { 1, 0.25, 0.1 }

local function hex(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function col(c, s) return "|cff" .. hex(c) .. s .. "|r" end

---------------------------------------------------------------------------
-- Cells
---------------------------------------------------------------------------

local function setWolfCell(c, e)
  H.clearDecor(c)
  local sym = e.sym
  c.sym, c.val = sym, e.val
  c.icon:SetTexture(FX.Icon(G.Symbols[sym].icons))
  c.icon:SetVertexColor(1, 1, 1)
  c.icon:SetDesaturated(false)
  c.icon:SetAlpha(1)
  c.plate:SetVertexColor(1, 1, 1)
  c.plate:SetAlpha(1)
  c.value:SetText("")
  c.label:SetText("")
  c.fire:Hide()
  local m = G.METER_OF[sym]
  if sym == WILD then
    c.plate:SetVertexColor(1, 0.85, 0.4)
    c.fire:SetVertexColor(ICE[1], ICE[2], ICE[3])
    c.fire:Show()
    c.label:SetText("|cffffd100WILD|r")
  elseif sym == SCAT then
    c.plate:SetVertexColor(TOTEM[1], TOTEM[2], TOTEM[3])
    c.fire:SetVertexColor(TOTEM[1], TOTEM[2], TOTEM[3])
    c.fire:Show()
    c.label:SetText("|cff8cffb0TOTEM|r")
  elseif m then
    local k = m.color
    c.plate:SetVertexColor(k[1], k[2], k[3])
    c.fire:SetVertexColor(k[1], k[2], k[3])
    c.fire:Show()
    c.label:SetText(col(k, m.name))
  elseif sym == WHEEL then
    c.plate:SetVertexColor(WHEELC[1], WHEELC[2], WHEELC[3])
    c.fire:SetVertexColor(WHEELC[1], WHEELC[2], WHEELC[3])
    c.fire:Show()
    c.label:SetText(col(WHEELC, "WHEEL"))
  end
end

local function stripsNow()
  local w = UI.wolf
  if w and w.fs and not w.fs.plain then return G.Strips.fs end
  return G.Strips.base
end

-- While spinning, reels 2-3 show the odd totem and reel 4 the odd moon.
local DECO = { [2] = { SCAT }, [3] = { SCAT }, [4] = { G.MINI, G.MINOR, G.MAJOR, WHEEL } }
local WOLF_REEL = {
  rows = ROWS,
  entry = function(r, k)
    local d = DECO[r]
    if d and not (UI.wolf and UI.wolf.fs and r == 4) and k % 9 == 0 then return { sym = d[(floor(k / 9) % #d) + 1] } end
    local strip = stripsNow()[r]
    return { sym = strip[((-k) % #strip) + 1] }
  end,
  set = setWolfCell,
}

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

local function wheelLabel(res)
  if res == "GRAND" then return col(GRANDC, "GRAND") .. "\n|cffffffff5000x|r" end
  local m = G.METERS[res:lower()]
  if m then return col(m.color, m.name) .. "\n|cffffffffSPINS|r" end
  local k = tonumber(res:match("FS5_(%d)")) or 0
  if k == 0 then return "|cffffffff5 FREE\nSPINS|r" end
  return ("|cffffffff5 SPINS|r\n|cffffd100+%d WILD|r"):format(k)
end

function UI:BuildWolf(parent)
  local w = { reels = {}, meters = {} }
  self.wolf = w
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  w.stage = stage

  -- header: the four moon meters / free-spin counter, and the wheel buy
  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(GRID_W + 40, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.45, 0.62, 0.9)
  for k, m in ipairs(G.METERS) do
    local f = CreateFrame("Frame", nil, hd)
    f:SetSize(74, 22)
    f:SetPoint("LEFT", 6 + (k - 1) * 76, 0)
    f.glow = tex(f, "BACKGROUND", "glow", "ADD")
    f.glow:SetPoint("CENTER")
    f.glow:SetSize(90, 40)
    f.glow:SetVertexColor(m.color[1], m.color[2], m.color[3])
    f.glow:SetAlpha(0.18)
    f.text = text(f, MORPH, 11, "OUTLINE")
    f.text:SetPoint("CENTER")
    f.m = m
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(b)
      GameTooltip:SetOwner(b, "ANCHOR_TOP")
      GameTooltip:AddLine(G.Symbols[m.sym].name .. " meter", m.color[1], m.color[2], m.color[3])
      GameTooltip:AddLine(("Every %s on reel 4 adds a free spin (up to %d). A totem on reels 2 and 3 with it plays them all, then the meter resets to %d. Kept per bet size."):format(
        G.Symbols[m.sym].name, G.METER_MAX, m.start), 1, 1, 1, true)
      GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    w.meters[k] = f
    w.meters[m.key] = f
  end
  hd.mid = text(hd, MORPH, 12, "OUTLINE")
  hd.mid:SetPoint("CENTER", -52, 0)
  hd.buy = skinButton(hd, "BUY WHEEL", 104, 20, function() UI:AskBuyWolf() end, { 0.25, 0.42, 0.75 })
  hd.buy:SetPoint("RIGHT", -4, 0)
  hd.buy:SetScript("OnEnter", function(b)
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    GameTooltip:AddLine("Buy a Spirit Wheel spin", 0.75, 0.9, 1)
    GameTooltip:AddLine(("One spin of the wheel (a meter's free spins, wild-stacked spins or the 5,000x Grand) for %dx your bet (%s)."):format(
      G.BUY_COST, ns.Money(G.BUY_COST * UI:CurrentBet())), 1, 1, 1, true)
    GameTooltip:Show()
  end)
  hd.buy:SetScript("OnLeave", function() GameTooltip:Hide() end)
  w.header = hd

  -- reel window
  local win = CreateFrame("Frame", nil, stage)
  win:SetSize(GRID_W + 20, VIS + 20)
  win:SetPoint("TOP", 0, -136)
  w.window = win
  local back = tex(win, "BACKGROUND")
  back:SetColorTexture(0.01, 0.015, 0.03, 1)
  back:SetAllPoints()
  local glow = tex(win, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -26, 26)
  glow:SetPoint("BOTTOMRIGHT", 26, -26)
  glow:SetVertexColor(ICE[1], ICE[2], ICE[3])
  glow:SetAlpha(0.55)
  w.windowGlow = glow
  local frame = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetPoint("TOPLEFT", -4, 4)
  frame:SetPoint("BOTTOMRIGHT", 4, -4)
  if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
  frame:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 })
  frame:SetFrameLevel(win:GetFrameLevel() + 12)

  local grid = CreateFrame("Frame", nil, win)
  grid:SetSize(GRID_W, VIS)
  grid:SetPoint("CENTER")
  w.grid = grid
  for r = 1, 5 do
    local reel = H.newReel(grid, r, WOLF_REEL)
    w.reels[r] = reel
    reel.antGlow:SetVertexColor(ICE[1], ICE[2], ICE[3])
    reel.bg:SetVertexColor(0.55, 0.72, 1)
    for i = 1, #reel.slots do reel.slots[i].plate:SetTexture(FX.Tex("tile_wolf")) end
  end

  local glass = CreateFrame("Frame", nil, win)
  glass:SetAllPoints(grid)
  glass:SetFrameLevel(grid:GetFrameLevel() + 8)
  local shade = tex(glass, "OVERLAY", "shade", nil, 0)
  shade:SetAllPoints()
  shade:SetAlpha(0.7)
  local gloss = tex(glass, "OVERLAY", "gloss", "ADD", 1)
  gloss:SetAllPoints()

  self:BuildWolfWheel(stage, win)
  self:BuildWolfPaytable(parent)

  -- starting screen
  for r = 1, 5 do
    local strip = G.Strips.base[r]
    local stop = floor(random() * #strip)
    local rows = {}
    for row = 1, ROWS do rows[row] = strip[(stop + row - 1) % #strip + 1] end
    w.reels[r]:SetRows(rows)
  end
end

function UI:BuildWolfWheel(parent, win)
  local w = CreateFrame("Frame", nil, parent)
  w:SetPoint("TOPLEFT", win, "TOPLEFT", -16, 40)
  w:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 16, -20)
  w:SetFrameLevel(win:GetFrameLevel() + 45)
  w:EnableMouse(true)
  w.dark = tex(w, "BACKGROUND")
  w.dark:SetColorTexture(0, 0.01, 0.04, 0.85)
  w.dark:SetAllPoints()
  w.rays = tex(w, "BORDER", "rays", "ADD")
  w.rays:SetSize(460, 460)
  w.rays:SetPoint("CENTER", 0, -6)
  w.rays:SetVertexColor(WHEELC[1], WHEELC[2], WHEELC[3])
  w.rays:SetAlpha(0.5)
  local R = 132
  w.R = R
  w.disc = tex(w, "ARTWORK", "glow", "ADD")
  w.disc:SetSize(R * 2.6, R * 2.6)
  w.disc:SetPoint("CENTER", 0, -6)
  w.disc:SetVertexColor(0.3, 0.45, 1)
  w.disc:SetAlpha(0.5)
  w.ring = tex(w, "ARTWORK", "ring", "ADD", 1)
  w.ring:SetSize(R * 2.5, R * 2.5)
  w.ring:SetPoint("CENTER", 0, -6)
  w.ring:SetVertexColor(0.7, 0.85, 1)
  w.hub = tex(w, "ARTWORK", nil, nil, 2)
  w.hub:SetSize(62, 62)
  w.hub:SetPoint("CENTER", 0, -6)
  w.hub:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  w.hub:SetTexture(FX.Icon(G.Symbols[WILD].icons))
  w.slots = {}
  for k = 1, #G.WHEEL_SLOTS do
    local s = CreateFrame("Frame", nil, w)
    s:SetSize(64, 44)
    s.bulb = tex(s, "BACKGROUND", "glow", "ADD")
    s.bulb:SetPoint("CENTER")
    s.bulb:SetSize(70, 70)
    s.bulb:SetVertexColor(0.5, 0.7, 1)
    s.bulb:SetAlpha(0.15)
    s.text = text(s, MORPH, 11, "OUTLINE")
    s.text:SetPoint("CENTER")
    s.text:SetText(wheelLabel(G.WHEEL_SLOTS[k]))
    w.slots[k] = s
  end
  w.pointer = tex(w, "OVERLAY", "bulb", nil, 3)
  w.pointer:SetSize(22, 22)
  w.pointer:SetPoint("CENTER", w, "CENTER", 0, -6 + R + 30)
  w.pointerGlow = tex(w, "OVERLAY", "glow", "ADD", 2)
  w.pointerGlow:SetSize(70, 70)
  w.pointerGlow:SetPoint("CENTER", w.pointer, "CENTER")
  w.pointerGlow:SetVertexColor(0.7, 0.85, 1)
  w.title = text(w, MORPH, 20, "THICKOUTLINE")
  w.title:SetPoint("TOP", 0, -8)
  w.title:SetText("|cffc0e8ffTHE SPIRIT WHEEL|r")
  w.angle = 0
  w:Hide()
  self.wolf.wheel = w
  self:LayoutWolfWheel()
end

function UI:LayoutWolfWheel()
  local w = self.wolf.wheel
  local n = #w.slots
  local step = 2 * pi / n
  local top = floor(((-w.angle / step) % n) + 0.5) % n + 1
  for k = 1, n do
    local a = w.angle + (k - 1) * step
    local s = w.slots[k]
    s:ClearAllPoints()
    s:SetPoint("CENTER", w, "CENTER", w.R * sin(a), -6 + w.R * cos(a))
    s.bulb:SetAlpha(k == top and 0.9 or 0.15)
  end
  return top
end

function UI:BuildWolfPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_wolf")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffd8f0ffSPIRIT WOLVES PAYTABLE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.5, 0.12, 0.1 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  p.rows = {}
  local y = -52
  for i, s in ipairs(G.PAYING) do
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(FRAME_W - 90, 20)
    row:SetPoint("TOP", 0, y - (i - 1) * 20)
    row.icon = tex(row, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 0, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.icon:SetTexture(FX.Icon(G.Symbols[s].icons))
    row.name = text(row, FRIZ, 10, "OUTLINE")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    row.name:SetText(G.Symbols[s].name)
    row.pays = text(row, LEDF, 12, "OUTLINE")
    row.pays:SetPoint("RIGHT", 0, 0)
    row.sym = s
    p.rows[i] = row
  end
  local rules = text(p, FRIZ, 9, "OUTLINE")
  p.rules = rules
  rules:SetPoint("TOP", 0, y - #G.PAYING * 20 - 4)
  rules:SetWidth(FRAME_W - 80)
  rules:SetJustifyH("LEFT")
  rules:SetSpacing(2)
  rules:SetText(UI.RulesText({
    { "HOW IT PAYS", "c0e8ff", {
      "40 lines, paying left to right. The table shows the pay per line at your bet.",
      "Every symbol lands in tall stacks.",
      "|cffffd100HOWLING WOLF|r is wild and stands in for every paying symbol.",
    } },
    { "MOON METERS", "8cd9ff", {
      "|cff8cd9ffCrescent|r, |cff80ff99Half|r, |cffffd133Full|r and |cffff4d40Blood|r Moons land on reel 4. Each one adds a free spin to its meter.",
      ("The meters start at MINI %d, MINOR %d, MAJOR %d and MEGA %d, and fill up to %d."):format(G.METERS[1].start, G.METERS[2].start, G.METERS[3].start, G.METERS[4].start, G.METER_MAX),
      "The meters are kept for each bet size: change your bet and come back, and they're where you left them.",
    } },
    { "FREE SPINS", "8cffb0", {
      "|cff8cffb0SPIRIT TOTEMS|r land on reels 2 and 3.",
      "A totem on reel 2 AND reel 3, with a moon on reel 4, plays that meter as free spins with 1-3 guaranteed wild reels. Then that meter resets.",
      ("In the free spins, totems on reels 2 and 3 with a full wild reel 4 add %d spins (up to %d)."):format(G.RETRIGGER, G.MAX_FREE_SPINS),
    } },
    { "SPIRIT WHEEL", "cc99ff", {
      "Totems on reels 2 and 3 with the Spirit Wheel on reel 4 spin it.",
      "It lands on a meter's free spins, 5 free spins with 0-3 wild reels each, or the |cffff4020GRAND: 5,000x|r.",
      ("BUY WHEEL: one wheel spin for %dx your bet."):format(G.BUY_COST),
    } },
    UI.RulesNumbers("5,000", "96.5%"),
  }))
  self:RulesPage(p)
  p:Hide()
  self.wolf.paytable = p
end

function UI:ToggleWolfPaytable()
  local p = self.wolf.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Line pays for your current bet of " .. ns.Money(bet) .. " (3 / 4 / 5: how many in a row on a line, from the left)")
  for _, row in ipairs(p.rows) do
    local s = row.sym
    row.pays:SetText(("3: %s    4: %s    5: %s"):format(compact(G.Pays(s, 3) * bet), compact(G.Pays(s, 4) * bet), compact(G.Pays(s, 5) * bet)))
  end
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

-- The meters for this bet as the session knows them.
local function storedLevels(s, bet)
  local lv = s and s.levels and s.levels[ns.LevelsKey(G.ID, bet)]
  return lv or G.NewLevels()
end

local function showMeters(w, lv)
  for _, f in ipairs(w.meters) do
    local v = lv[f.m.key] or f.m.start
    f.text:SetText(col(f.m.color, f.m.name) .. " |cffffffff" .. v .. "|r")
  end
end

function UI:RefreshWolf(s)
  local w = self.wolf
  if not w then return end
  local hd = w.header
  local bet = self:CurrentBet()
  if w.fs then
    for _, f in ipairs(w.meters) do f:Hide() end
    local tag = w.fs.meter and col(G.METERS[w.fs.meter].color, G.METERS[w.fs.meter].name) or "|cffc0e8ffWHEEL|r"
    hd.mid:SetText(("%s  |cffffffffFREE SPIN %d / %d|r"):format(tag, w.fs.n, w.fs.total))
  else
    hd.mid:SetText("")
    for _, f in ipairs(w.meters) do f:Show() end
    showMeters(w, (self.playing and w.shown) or storedLevels(s or S(), bet))
  end
  hd.buy.text:SetText(("BUY %dx"):format(G.BUY_COST))
  local ok = s and s.role == "player" and s.seated and s.verified and not s.pending and not self.playing and not self.awaiting
    and self.auto == 0 and s.balance >= G.BUY_COST * bet
  hd.buy:SetEnabled(ok and true or false)
  hd.buy:SetShown(not s or s.role == "player")
end

function UI:AskBuyWolf()
  local s = S()
  if not s or s.role ~= "player" or self.playing then return end
  local bet = self:CurrentBet()
  local dialog = StaticPopup_Show("BILGEWATERCASINO_BUY", ns.Money(G.BUY_COST * bet))
  if dialog then dialog.data = bet end
end

StaticPopupDialogs["BILGEWATERCASINO_BUY"] = {
  text = "Buy a spin of Drek'thar's Spirit Wheel for %s?\n\nA meter's free spins, wild-stacked spins or the 5,000x Grand.",
  button1 = "Buy",
  button2 = "Cancel",
  OnAccept = function() UI:OnSpinClicked(false, true) end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

function UI:WolfStartReels()
  local w = self.wolf
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("")
  for r = 1, 5 do w.reels[r]:Start((r - 1) * 0.05) end
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = FX.Sound("reel_loop")
end

local function randomRows(r)
  local strip = G.Strips.base[r]
  local stop = floor(random() * #strip)
  local rows = {}
  for row = 1, ROWS do rows[row] = strip[(stop + row - 1) % #strip + 1] end
  return rows
end

function UI:WolfAbort()
  local w = self.wolf
  if not w then return end
  if w.wheel then w.wheel:Hide() end
  for r = 1, 5 do
    local reel = w.reels[r]
    if reel.state == "spin" or reel.state == "windup" then reel:Land(randomRows(r), nil, nil, 3) end
  end
end

function UI:WolfFrame(dt)
  local w = self.wolf
  if not w or not w.stage:IsShown() then return end
  local t = FX.time or 0
  local fl = 0.55 + 0.2 * sin(t * 11) + 0.1 * sin(t * 23)
  for r = 1, 5 do
    local reel = w.reels[r]
    reel:Update(dt)
    for i = 1, #reel.slots do
      local c = reel.slots[i]
      if c:IsShown() then
        if c.fire:IsShown() then c.fire:SetAlpha(fl) end
        if c.glow:IsShown() then c.glow:SetAlpha(0.55 + 0.45 * sin(t * 8)) end
      end
    end
  end
  for k, f in ipairs(w.meters) do f.glow:SetAlpha(0.14 + 0.08 * sin(t * 2 + k)) end
  if w.wheel:IsShown() then w.wheel.rays:SetRotation(t * 0.4) end
  w.windowGlow:SetAlpha(0.45 + 0.12 * sin(t * 2.5))
end

---------------------------------------------------------------------------
-- Playback
---------------------------------------------------------------------------

local function describe(wins, bet)
  local groups, order = {}, {}
  for i = 1, #wins do
    local wn = wins[i]
    local key = wn.sym * 10 + wn.n
    local g = groups[key]
    if not g then
      g = { sym = wn.sym, n = wn.n, lines = 0, x = 0 }
      groups[key] = g
      order[#order + 1] = g
    end
    g.lines = g.lines + 1
    g.x = g.x + wn.x
  end
  table.sort(order, function(a, b) return a.x > b.x end)
  local parts = {}
  for i = 1, min(2, #order) do
    local g = order[i]
    parts[#parts + 1] = ("%d x %s%s - %s"):format(g.n, G.Symbols[g.sym].name,
      g.lines > 1 and (" on " .. g.lines .. " lines") or "", compact(G.Payout(g.x, bet)))
  end
  while #parts > 1 and #table.concat(parts, "   ") > 64 do parts[#parts] = nil end -- one line only
  if #order > #parts then parts[#parts + 1] = ("+%d more"):format(#order - #parts) end
  return table.concat(parts, "   ")
end

function UI:PlayWolf(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local w = self.wolf

  self.awaiting = false
  self.playing = true
  self.bet = bet
  self.featureHit = false
  self.overlay:Hide()
  if self.bigWin then self.bigWin:Hide() end
  self.overlayActive = false
  FX.rate = 1
  w.fs = nil
  w.wheel:Hide()
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  -- the meters as they stood before this spin: the session has already stored the new ones
  -- so work back from the result: a meter that paid held its spins, a moon added one
  w.shown = {}
  local final = res.steps[#res.steps].levels or G.NewLevels()
  for _, m in ipairs(G.METERS) do w.shown[m.key] = final[m.key] or m.start end
  for _, st in ipairs(res.steps) do
    if st.type == "fs_start" and st.meter then w.shown[st.meter] = st.spins end
  end
  local st1 = res.steps[1]
  local m1 = st1 and st1.type == "spin" and st1.moon and G.METER_OF[st1.moon.sym]
  if m1 then w.shown[m1.key] = max(m1.start, w.shown[m1.key] - 1) end
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end

  local anySpinning = false
  for r = 1, 5 do local st = w.reels[r].state if st == "spin" or st == "windup" then anySpinning = true end end
  if not anySpinning and not res.bought then
    FX.Sound("spin_start")
    self:WolfStartReels()
  end

  local running = 0
  local function addRunning(x, dur)
    local from = running
    running = running + x
    FX.CountUp(self.winLED.value, G.Payout(from, bet), G.Payout(running, bet), (dur or 0.4) * pace(), ns.Money, nil, false)
  end

  local steps = res.steps
  local i = 0
  local nextStep

  local function chain(list, done)
    local k = 0
    local function go()
      if token ~= UI.playToken then return end
      k = k + 1
      if list[k] then list[k](go) elseif done then done() end
    end
    go()
  end

  local function cell(r, row) return w.reels[r].rowCell[row] end

  local function clearMarks()
    for r = 1, 5 do
      for row = 1, ROWS do
        local c = cell(r, row)
        if c then c.glow:Hide() c.dim:Hide() end
      end
    end
  end

  local function setMeter(key, v, flash)
    w.shown[key] = v
    showMeters(w, w.shown)
    if flash then
      local f = w.meters[key]
      FX.Pop(f, 1.5, 1, 0.4, Ease.outElastic)
      local x, y = FX.Pos(f)
      local c = f.m.color
      FX.Sparkles(x, y, 10, 40, c[1], c[2], c[3])
    end
  end

  ---------------------------------------------------------------- landing
  local function landGrid(st, after)
    local g = st.grid
    local seen2, seen3 = false, false
    for row = 1, ROWS do
      if g[2][row] == SCAT then seen2 = true end
      if g[3][row] == SCAT then seen3 = true end
    end
    local antic4 = seen2 and seen3
    local elapsed = GetTime() - (self.spinStarted or GetTime())
    local first = max(0.15, 0.55 - elapsed)
    local totemsSeen, howled = 0, false
    local stacked = {}
    for _, r in ipairs(st.stacks or {}) do stacked[r] = true end
    local function landAt(r)
      local reel = w.reels[r]
      reel.antGlow:Hide()
      if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
      local rows = { g[r][1], g[r][2], g[r][3], g[r][4] }
      reel:Land(rows, nil, function()
        if token ~= UI.playToken then return end
        FX.Sound("reel_stop")
        H.LandPuff(reel.clip)
        local wildCount, hasTotem = 0, false
        for row = 1, ROWS do
          local c = cell(r, row)
          local sy = rows[row]
          local x, y = FX.Pos(c)
          if sy == SCAT then
            hasTotem = true
            FX.Shockwave(x, y, 80, TOTEM[1], TOTEM[2], TOTEM[3])
            FX.Sparkles(x, y, 10, 50, TOTEM[1], TOTEM[2], TOTEM[3])
            FX.Pop(c.holder, 1.35, 1, 0.35)
          elseif sy == WILD then
            wildCount = wildCount + 1
            FX.Sparkles(x, y, 4, 40, 0.6, 0.85, 1)
          elseif G.METER_OF[sy] or sy == WHEEL then
            local k = G.METER_OF[sy] and G.METER_OF[sy].color or WHEELC
            FX.Shockwave(x, y, 90, k[1], k[2], k[3])
            FX.Pop(c.holder, 1.4, 1, 0.4)
            FX.Sound("drum")
            local m = G.METER_OF[sy]
            if m and st.type == "spin" then
              -- the moon's light flies up into its meter
              local target = w.meters[m.key]
              self:FlyCoin(c, target, 0.1, function()
                FX.Sound("candle")
                setMeter(m.key, min(G.METER_MAX, (w.shown[m.key] or m.start) + 1), true)
              end, m.color)
            end
          end
        end
        if hasTotem then
          totemsSeen = totemsSeen + 1
          FX.Sound("scatter" .. min(3, totemsSeen))
        end
        if stacked[r] then
          -- a guaranteed stack: the spirit wolves sweep the reel
          FX.Sound("nudge")
          FX.Pop(reel.clip, 1.06, 1, 0.35)
          local x, y = FX.Pos(reel.clip)
          FX.Shockwave(x, y, 150, ICE[1], ICE[2], ICE[3])
          FX.Sparkles(x, y, 16, 90, 0.7, 0.9, 1)
          if not howled then howled = true FX.Voice("wolves", "howl") end
        elseif wildCount == ROWS then
          FX.Sound("nudge")
          FX.Pop(reel.clip, 1.04, 1, 0.3)
          local x, y = FX.Pos(reel.clip)
          FX.Shockwave(x, y, 120, ICE[1], ICE[2], ICE[3])
          if not howled then howled = true FX.Voice("wolves", "howl") end
        end
        if r == 5 then
          FX.StopSound(self.loopSound)
          self.loopSound = nil
          W(0.25, after)
        elseif r == 3 and antic4 then
          local nr = w.reels[4]
          nr.antGlow:Show()
          FX.Tween(1.3, function(t) nr.antGlow:SetAlpha(0.5 + 0.5 * sin(t * 30)) end)
          self.antSound = FX.Sound("anticipation")
          self.status:SetText(w.fs and "|cffc0e8ffTwo totems... a full wild reel 4 adds 10 spins!|r"
            or "|cffc0e8ffTwo Spirit Totems... the moon decides!|r")
          W(1.3, function() landAt(4) end)
        else
          W(0.2, function() landAt(r + 1) end)
        end
      end, 4)
    end
    W(first, function() landAt(1) end)
  end

  -- a bought wheel starts with the reels idle or spinning: stop them anywhere
  local function settle(after)
    local spinning = {}
    for r = 1, 5 do
      local st = w.reels[r].state
      if st == "spin" or st == "windup" then spinning[#spinning + 1] = r end
    end
    if #spinning == 0 then return after() end
    local done = 0
    for k = 1, #spinning do
      local r = spinning[k]
      W(0.25 + (k - 1) * 0.1, function()
        w.reels[r]:Land(randomRows(r), nil, function()
          FX.Sound("reel_stop")
          done = done + 1
          if done == #spinning then
            FX.StopSound(self.loopSound)
            self.loopSound = nil
            W(0.2, after)
          end
        end, 3)
      end)
    end
  end

  ---------------------------------------------------------------- presenting a spin
  local function present(st, after)
    local list = {}
    if st.win > 0 then
      list[#list + 1] = function(go)
        local hit = {}
        for k = 1, #st.wins do
          local wn = st.wins[k]
          local line = G.LINES[wn.line]
          for r = 1, wn.n do hit[r * 10 + line[r]] = true end
        end
        for r = 1, 5 do
          for row = 1, ROWS do
            local c = cell(r, row)
            if c then
              if hit[r * 10 + row] then
                c.glow:SetVertexColor(0.6, 0.85, 1)
                c.glow:Show()
                FX.Pop(c.holder, 1.2, 1, 0.3)
                if random() < 0.4 then
                  local x, y = FX.Pos(c)
                  FX.CoinBurst(x, y, 2, 0.5)
                end
              else
                c.dim:Show()
              end
            end
          end
        end
        self.status:SetText(describe(st.wins, bet))
        FX.Sound(st.win >= 5 and "win_big" or "win_small")
        self.lightMode = "win"
        addRunning(st.win, 0.6)
        W(st.win >= 5 and 1.4 or (w.fs and 0.8 or 0.9), function() clearMarks() go() end)
      end
    end
    if st.type == "spin" and st.trigger then
      list[#list + 1] = function(go)
        for _, t in ipairs(st.totems) do
          local c = cell(t.r, t.row)
          c.glow:SetVertexColor(TOTEM[1], TOTEM[2], TOTEM[3])
          c.glow:Show()
          FX.Pop(c.holder, 1.5, 1, 0.45, Ease.outElastic)
          local x, y = FX.Pos(c)
          FX.Sparkles(x, y, 14, 70, TOTEM[1], TOTEM[2], TOTEM[3])
        end
        local mc = cell(4, st.moon.row)
        local m = G.METER_OF[st.moon.sym]
        local k = m and m.color or WHEELC
        mc.glow:SetVertexColor(k[1], k[2], k[3])
        mc.glow:Show()
        FX.Pop(mc.holder, 1.7, 1, 0.5, Ease.outElastic)
        local x, y = FX.Pos(mc)
        FX.Shockwave(x, y, 160, k[1], k[2], k[3])
        FX.Sound("feature")
        FX.Voice("wolves", "howl")
        if m then
          self.status:SetText(col(m.color, ("THE %s MOON RISES!"):format(m.name)))
          local f = w.meters[m.key]
          FX.Tween(1.2, function(t) f.glow:SetAlpha(0.3 + 0.6 * math.abs(sin(t * 18))) end)
        else
          self.status:SetText(col(WHEELC, "THE SPIRIT WHEEL TURNS!"))
        end
        W(1.5, function() clearMarks() go() end)
      end
    end
    if st.retrigger and st.retrigger > 0 then
      list[#list + 1] = function(go)
        w.fs.total = w.fs.total + st.retrigger
        FX.Sound("freespins")
        FX.Voice("wolves", "howl")
        self:ShowOverlay("+" .. st.retrigger .. " FREE SPINS", "|cffffffffthe pack runs on|r", ICE)
        self:RefreshWolf(S())
        W(1.8, function() self:HideOverlay() clearMarks() go() end)
      end
    end
    chain(list, after)
  end

  ---------------------------------------------------------------- the wheel
  local function wheelSpin(st)
    local wh = w.wheel
    local function go()
      wh:SetAlpha(0)
      wh:Show()
      FX.Fade(wh, 0, 1, 0.3)
      self.status:SetText("")
      self.lightMode = "feature"
      self.featureHit = true
      FX.Sound("feature")
      local count = #wh.slots
      local step = 2 * pi / count
      local desired = (-(st.slot - 1) * step) % (2 * pi)
      local a0 = wh.angle
      local target = a0 + 2 * pi * 4 + ((desired - a0) % (2 * pi))
      local nudge = random() < 0.3 -- presentation only
      local stopAt = nudge and (target - step) or target
      local lastTop = self:LayoutWolfWheel()
      W(0.6, function()
        FX.Tween(4.2 * pace(), function(t)
          wh.angle = a0 + (stopAt - a0) * t
          local top = self:LayoutWolfWheel()
          if top ~= lastTop then lastTop = top FX.Sound("click") end
        end, function()
          local function landed()
            wh.angle = target
            self:LayoutWolfWheel()
            local sl = wh.slots[st.slot]
            FX.Pop(sl, 1.8, 1, 0.5, Ease.outElastic)
            local x, y = FX.Pos(sl)
            FX.Sparkles(x, y, 20, 60, 0.7, 0.85, 1)
            FX.Shockwave(x, y, 120, 0.6, 0.8, 1)
            FX.Sound(st.result == "GRAND" and "jackpot" or "freespins")
            W(1.3, function()
              FX.Fade(wh, 1, 0, 0.3, function() wh:Hide() end)
              nextStep()
            end)
          end
          if nudge then
            W(0.5, function()
              FX.Sound("nudge")
              self.status:SetText("|cffc0e8ffA spirit wolf paws at the wheel...|r")
              local a1 = wh.angle
              FX.Tween(0.55, function(t) wh.angle = a1 + (target - a1) * t self:LayoutWolfWheel() end, landed, Ease.outBack)
            end)
          else
            landed()
          end
        end, Ease.outCubic)
      end)
    end
    go()
  end

  local function grand(st)
    FX.Shake(self.content, 12, 0.8)
    FX.Voice("wolves", "bigwin", true)
    self:ShowOverlay("GRAND!", ns.Money(G.Payout(st.win, bet)), GRANDC, "5,000x your bet")
    self.coinFountain = 60
    addRunning(st.win, 1.4)
    W(3.4, function() self:HideOverlay() W(0.3, nextStep) end)
  end

  ---------------------------------------------------------------- free spins
  local function fsStart(st)
    self.featureHit = true
    self.lightMode = "feature"
    clearMarks()
    local m = st.meter and G.METERS[st.meter]
    w.fs = { n = 0, total = st.spins, meter = st.meter, plain = st.plain }
    if st.levels then
      for _, mm in ipairs(G.METERS) do w.shown[mm.key] = st.levels[mm.key] end
    end
    self:Tint(0.75, 0.9, 1.25, ICE)
    FX.Sound("freespins")
    W(0.3, function() FX.Voice("wolves", "howl") end)
    W(1.2, function() FX.Voice("wolves", "feature") end)
    FX.Shake(self.content, m and m.key == "mega" and 10 or 6, 0.5)
    local title, sub, hint
    if m then
      title = ("%s MOON HUNT"):format(m.name)
      sub = ("|cffffffff%d FREE SPINS|r"):format(st.spins)
      hint = "1-3 guaranteed wild reels every spin"
    else
      title = "SPIRIT HUNT"
      sub = "|cffffffff5 FREE SPINS|r"
      hint = (st.stacks or 0) > 0 and ("%d wild reel%s every spin"):format(st.stacks, st.stacks > 1 and "s" or "") or "the standard five"
    end
    self:ShowOverlay(title, sub, m and m.color or ICE, hint)
    self:RefreshWolf(S())
    W(3.0, function() self:HideOverlay() W(0.3, nextStep) end)
  end

  local function fsSpin(st)
    w.fs.n = st.n
    w.fs.total = st.n + st.left - (st.retrigger or 0)
    self:RefreshWolf(S())
    FX.Sound("spin_start")
    self:WolfStartReels()
    landGrid(st, function() present(st, nextStep) end)
  end

  local function fsEnd(st)
    FX.Sound("collect")
    W(0.4, function() FX.Voice("wolves", "howl") end)
    self:ShowOverlay("SPIRIT HUNT WIN", "", ICE, ("%d free spins"):format(st.spins))
    self.coinFountain = 20
    FX.CountUp(self.overlay.sub, 0, G.Payout(st.total, bet), 1.6 * pace(), ns.Money)
    W(3.2, function()
      self:HideOverlay(function()
        w.fs = nil
        self:Tint(1, 1, 1, nil)
        self:RefreshWolf(S())
        nextStep()
      end)
    end)
  end

  ---------------------------------------------------------------- dispatcher
  nextStep = function()
    if token ~= UI.playToken then return end
    i = i + 1
    local st = steps[i]
    if not st then return end
    local t = st.type
    if t == "spin" then
      landGrid(st, function() present(st, nextStep) end)
    elseif t == "bought" then
      settle(function() self.status:SetText("|cffc0e8ffThe Spirit Wheel, bought|r") W(0.4, nextStep) end)
    elseif t == "wheel" then
      wheelSpin(st)
    elseif t == "grand" then
      grand(st)
    elseif t == "fs_start" then
      fsStart(st)
    elseif t == "fs_spin" then
      fsSpin(st)
    elseif t == "fs_end" then
      fsEnd(st)
    elseif t == "done" then


      if st.levels then for _, m in ipairs(G.METERS) do w.shown[m.key] = st.levels[m.key] end end
      showMeters(w, w.shown)
      self:FinishPlay(st, bet, win, s, balanceBefore, balanceAfter, W)
    else
      nextStep()
    end
  end
  nextStep()
end
