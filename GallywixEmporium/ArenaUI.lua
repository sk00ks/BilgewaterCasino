-- Short John Mithril's Gurubashi Brawl: the 5x4, 14-line reel window, gauntlets rising
-- into wild reels and punching the other team, the Glory meters and Champion's Charges
-- of the free spins, the crowd's roar of the chest edition, the three-chest top win,
-- spin modes, buys, paytable and playback. It sits in the shared cabinet built by UI.lua.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.ArenaEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local GRID_W, FRAME_W = H.GRID_W, H.FRAME_W
local floor, min, max, sin, random = math.floor, math.min, math.max, math.sin, math.random

local COLS, ROWS = G.COLS, G.ROWS
local FC, FG = 64, 6
local STEP = FC + FG
local GW, GH = STEP * COLS - FG, STEP * ROWS - FG
local WILD, SCAT, CHEST, FIST_R, FIST_B = G.WILD, G.SCAT, G.CHEST, G.FIST_R, G.FIST_B

local RED = { 1, 0.28, 0.18 }
local BLUE = { 0.35, 0.62, 1 }
local GOLD = { 1, 0.8, 0.3 }
local SAND = { 1, 0.8, 0.5 }
local TEAM_COL = { red = RED, blue = BLUE }
local TEAM_UP = { red = "HORDE", blue = "ALLIANCE" }
local CREST = {
  red = { "Interface\\Icons\\INV_BannerPVP_01", "Interface\\Icons\\Achievement_PVP_H_01", "Interface\\Icons\\INV_Misc_Head_Orc_01" },
  blue = { "Interface\\Icons\\INV_BannerPVP_02", "Interface\\Icons\\Achievement_PVP_A_01", "Interface\\Icons\\INV_Misc_Head_Human_01" },
}
local BONUS_NAME = { "ARENA BRAWL", "GRAND BRAWL" }

local MODE_CYCLE = { base = "hunt", hunt = "haymaker", haymaker = "charge", charge = "base" }
local MODE_LABEL = { base = "NORMAL", hunt = "HUNT", haymaker = "HAYMAKER", charge = "CHARGE" }
local MODE_COL = { base = SAND, hunt = GOLD, haymaker = RED, charge = { 1, 0.45, 1 } }

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end
local function multColor(v)
  if v >= 100 then return { 1, 0.35, 1 } elseif v >= 20 then return { 1, 0.45, 0.15 } end
  return GOLD
end

function UI:ArenaMode()
  local m = ns.db and ns.db.arenaMode
  if m and G.MODES[m] and not G.MODES[m].buy then return m end
  return "base"
end

---------------------------------------------------------------------------
-- Cells
---------------------------------------------------------------------------

local function newCell(parent, c, r)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(FC, FC)
  f:SetPoint("TOPLEFT", (c - 1) * STEP, -(r - 1) * STEP)
  f:SetFrameLevel(parent:GetFrameLevel() + 2)
  local h = CreateFrame("Frame", nil, f)
  h:SetSize(FC, FC)
  h:SetPoint("CENTER")
  f.holder = h
  f.glow = tex(h, "BACKGROUND", "tileglow", "ADD", 1)
  f.glow:SetPoint("CENTER")
  f.glow:SetSize(FC + 18, FC + 18)
  f.glow:Hide()
  f.plate = tex(h, "BORDER", "tile_arena")
  f.plate:SetAllPoints()
  f.icon = tex(h, "ARTWORK")
  f.icon:SetPoint("TOPLEFT", 6, -6)
  f.icon:SetPoint("BOTTOMRIGHT", -6, 6)
  -- a champion's team colours: a stripe along the bottom of the tile
  f.stripe = tex(h, "ARTWORK", nil, nil, 2)
  f.stripe:SetColorTexture(1, 1, 1, 0.9)
  f.stripe:SetPoint("BOTTOMLEFT", 5, 4)
  f.stripe:SetPoint("BOTTOMRIGHT", -5, 4)
  f.stripe:SetHeight(4)
  f.stripe:Hide()
  f.ring = tex(h, "OVERLAY", "glow", "ADD", 2)
  f.ring:SetPoint("CENTER")
  f.ring:SetSize(FC + 10, FC + 10)
  f.ring:Hide()
  f.label = text(h, MORPH, 11, "THICKOUTLINE")
  f.label:SetPoint("BOTTOM", 0, 2)
  f.punch = text(h, MORPH, 20, "THICKOUTLINE")
  f.punch:SetPoint("CENTER", 0, 4)
  f.dim = tex(h, "OVERLAY", nil, nil, 5)
  f.dim:SetColorTexture(0, 0, 0, 0.6)
  f.dim:SetPoint("TOPLEFT", 2, -2)
  f.dim:SetPoint("BOTTOMRIGHT", -2, 2)
  f.dim:Hide()
  f.c, f.r = c, r
  return f
end

local function setOff(cell, dy)
  cell.holder:ClearAllPoints()
  cell.holder:SetPoint("CENTER", cell, "CENTER", 0, dy)
end

local function setSym(cell, sym)
  cell.glow:Hide()
  cell.dim:Hide()
  cell.ring:Hide()
  cell.stripe:Hide()
  cell.label:SetText("")
  cell.punch:SetText("")
  cell.holder:SetScale(1)
  cell.holder:SetAlpha(1)
  cell.plate:SetVertexColor(1, 1, 1)
  cell.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  cell.icon:SetVertexColor(1, 1, 1)
  cell.sym = sym
  if not (sym and G.Symbols[sym]) then cell.icon:SetTexture(nil) return end
  cell.icon:SetTexture(FX.Icon(G.Symbols[sym].icons))
  local team = G.TEAM[sym]
  if sym == WILD then
    cell.label:SetText(colorText(GOLD, "WILD"))
    cell.plate:SetVertexColor(1, 0.9, 0.6)
  elseif sym == SCAT then
    cell.ring:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
    cell.ring:Show()
    cell.label:SetText(colorText(GOLD, "BRAWL"))
  elseif sym == CHEST then
    cell.ring:SetVertexColor(1, 0.9, 0.5)
    cell.ring:Show()
    cell.plate:SetVertexColor(1, 0.85, 0.5)
    cell.label:SetText(colorText({ 1, 0.95, 0.7 }, "CHEST"))
  elseif sym == FIST_R or sym == FIST_B then
    local col = TEAM_COL[team]
    cell.ring:SetVertexColor(col[1], col[2], col[3])
    cell.ring:Show()
    cell.plate:SetVertexColor(col[1] * 0.5 + 0.5, col[2] * 0.5 + 0.5, col[3] * 0.5 + 0.5)
  elseif team then
    local col = TEAM_COL[team]
    cell.stripe:SetVertexColor(col[1], col[2], col[3])
    cell.stripe:Show()
  end
end

local function randomSym(fs)
  local T = G.Tune
  local w = fs and T.fsW or T.w
  local wild = fs and T.fsWild or T.wild
  local total = wild
  for i = 1, G.NPAY do total = total + w[i] end
  local x = random() * total
  for i = 1, G.NPAY do
    x = x - w[i]
    if x < 0 then return i end
  end
  return WILD
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

local function buildMeter(parent, team)
  local m = CreateFrame("Frame", nil, parent)
  m:SetSize(52, GH)
  local col = TEAM_COL[team]
  m.bg = tex(m, "BACKGROUND", "plaque")
  m.bg:SetAllPoints()
  m.bg:SetVertexColor(col[1] * 0.45, col[2] * 0.45, col[3] * 0.45)
  m.glow = tex(m, "BACKGROUND", "glow", "ADD", 1)
  m.glow:SetPoint("CENTER")
  m.glow:SetSize(110, GH + 60)
  m.glow:SetVertexColor(col[1], col[2], col[3])
  m.glow:SetAlpha(0.2)
  m.crest = tex(m, "ARTWORK")
  m.crest:SetSize(34, 34)
  m.crest:SetPoint("TOP", 0, -8)
  m.crest:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  m.crest:SetTexture(FX.Icon(CREST[team]))
  m.name = text(m, FRIZ, 7, "OUTLINE")
  m.name:SetPoint("TOP", m.crest, "BOTTOM", 0, -3)
  m.name:SetText(colorText(col, TEAM_UP[team]))
  m.cap = text(m, FRIZ, 8, "OUTLINE")
  m.cap:SetPoint("TOP", m.name, "BOTTOM", 0, -8)
  m.cap:SetText("|cffffe0a0GLORY|r")
  m.pips = {}
  for k = 1, 3 do
    local p = CreateFrame("Frame", nil, m)
    p:SetSize(26, 26)
    p:SetPoint("TOP", m.cap, "BOTTOM", 0, -6 - (3 - k) * 30)
    p.ring = tex(p, "ARTWORK", "ui_circlering")
    p.ring:SetAllPoints()
    p.ring:SetVertexColor(col[1], col[2], col[3])
    p.fill = tex(p, "ARTWORK", "ui_circle", nil, 1)
    p.fill:SetPoint("TOPLEFT", 4, -4)
    p.fill:SetPoint("BOTTOMRIGHT", -4, 4)
    p.fill:SetVertexColor(col[1], col[2], col[3])
    p.fill:Hide()
    m.pips[k] = p
  end
  m.level = text(m, MORPH, 13, "THICKOUTLINE")
  m.level:SetPoint("BOTTOM", 0, 26)
  m.lvcap = text(m, FRIZ, 7, "OUTLINE")
  m.lvcap:SetPoint("BOTTOM", 0, 14)
  m.lvcap:SetText("|cffbbbbbbCHARGE AT|r")
  m.team = team
  m:Hide()
  return m
end

function UI:BuildArena(parent)
  local f = { cells = {}, reelFx = {}, colGlow = {}, gloves = {} }
  self.arena = f
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  f.stage = stage

  -- header: spin mode / buys, or the brawl in play
  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(GRID_W + 40, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.85, 0.5, 0.2)
  hd.mode = skinButton(hd, "NORMAL", 84, 20, function()
    if UI.playing or UI.awaiting or UI.auto > 0 then return end
    ns.db.arenaMode = MODE_CYCLE[UI:ArenaMode()]
    FX.Sound("click")
    UI:Refresh()
  end, { 0.42, 0.2, 0.06 })
  hd.mode:SetPoint("LEFT", 4, 0)
  hd.mode:SetScript("OnEnter", function(bt)
    GameTooltip:SetOwner(bt, "ANCHOR_TOP")
    GameTooltip:AddLine("Spin mode (click to change)", SAND[1], SAND[2], SAND[3])
    GameTooltip:AddLine("|cffffffffNormal|r: 1x your bet.", 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(("|cffffffffBonus Hunt|r: %dx your bet, 5x the chance of the free spins."):format(G.BuyCost("hunt")), 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(("|cffffffffHaymaker spins|r: %dx your bet, at least 3 gauntlets every spin (no Brawl Tokens)."):format(G.BuyCost("haymaker")), 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(("|cffffffffChampion's Charge spins|r: %dx your bet, at least 4 gauntlets every spin (no Brawl Tokens)."):format(G.BuyCost("charge")), 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(("Now: %s per spin."):format(ns.Money(ns.SpinCost("arena", UI:CurrentBet(), false, UI:ArenaMode()))), 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  hd.mode:SetScript("OnLeave", function() GameTooltip:Hide() end)
  hd.mid = text(hd, MORPH, 11, "OUTLINE")
  hd.mid:SetPoint("LEFT", hd.mode, "RIGHT", 6, 0)
  hd.mid:SetPoint("RIGHT", -184, 0)
  if hd.mid.SetWordWrap then hd.mid:SetWordWrap(false) end
  hd.buys = {}
  local function buyButton(opt, label)
    local b = skinButton(hd, ("%s %dx"):format(label, G.BuyCost(opt)), 86, 20, function() UI:AskBuyArena(opt) end, { 0.4, 0.18, 0.05 })
    b:SetScript("OnEnter", function(bt)
      local M = G.MODES[opt]
      GameTooltip:SetOwner(bt, "ANCHOR_TOP")
      GameTooltip:AddLine(M.name, GOLD[1], GOLD[2], GOLD[3])
      GameTooltip:AddLine(("%d free spins. Champion's Charges start at %d gauntlets."):format(G.FREE_SPINS, G.BONUS[M.buy].level), 1, 1, 1, true)
      GameTooltip:AddLine(("%dx your bet: %s."):format(M.cost, ns.Money(M.cost * UI:CurrentBet())), 0.7, 0.7, 0.7, true)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hd.buys[opt] = b
    return b
  end
  buyButton("buy2", "GRAND"):SetPoint("RIGHT", -4, 0)
  buyButton("buy", "BRAWL"):SetPoint("RIGHT", hd.buys.buy2, "LEFT", -4, 0)
  local bi = CreateFrame("Frame", nil, hd)
  bi:SetAllPoints()
  bi:Hide()
  bi.name = text(bi, MORPH, 12, "OUTLINE")
  bi.name:SetPoint("LEFT", 8, 0)
  bi.spins = text(bi, MORPH, 12, "OUTLINE")
  bi.spins:SetPoint("CENTER", 24, 0)
  bi.extra = text(bi, MORPH, 12, "OUTLINE")
  bi.extra:SetPoint("RIGHT", -8, 0)
  hd.bonus = bi
  f.header = hd

  -- the reel window
  local win = CreateFrame("Frame", nil, stage)
  win:SetSize(GW + 16, GH + 16)
  win:SetPoint("TOP", 0, -140)
  f.window = win
  local back = tex(win, "BACKGROUND")
  back:SetColorTexture(0.08, 0.05, 0.02, 1)
  back:SetAllPoints()
  local glow = tex(win, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -26, 26)
  glow:SetPoint("BOTTOMRIGHT", 26, -26)
  glow:SetVertexColor(1, 0.55, 0.2)
  glow:SetAlpha(0.45)
  f.windowGlow = glow
  local frame = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetPoint("TOPLEFT", -4, 4)
  frame:SetPoint("BOTTOMRIGHT", 4, -4)
  if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
  frame:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 })
  frame:SetBackdropBorderColor(0.95, 0.7, 0.35)
  frame:SetFrameLevel(win:GetFrameLevel() + 14)

  local grid = CreateFrame("Frame", nil, win)
  grid:SetSize(GW, GH)
  grid:SetPoint("CENTER")
  grid:SetClipsChildren(true)
  f.grid = grid
  local sand = tex(grid, "BACKGROUND", "reelbg")
  sand:SetAllPoints()
  sand:SetVertexColor(0.55, 0.38, 0.18)
  for c = 1, COLS do
    f.cells[c] = {}
    for r = 1, ROWS do f.cells[c][r] = newCell(grid, c, r) end
    -- a gauntlet's wild reel: a blaze in its team's colour and the reel multiplier
    local rf = CreateFrame("Frame", nil, grid)
    rf:SetSize(FC + 4, GH)
    rf:SetPoint("TOP", grid, "TOPLEFT", (c - 1) * STEP + FC / 2, 0)
    rf:SetFrameLevel(grid:GetFrameLevel() + 7)
    rf.blaze = tex(rf, "ARTWORK", "duelreel", "ADD")
    rf.blaze:SetAllPoints()
    rf.mult = text(rf, MORPH, 24, "THICKOUTLINE")
    rf.mult:SetPoint("CENTER", 0, 0)
    rf.wild = text(rf, MORPH, 11, "THICKOUTLINE")
    rf.wild:SetPoint("TOP", 0, -6)
    rf.wild:SetText(colorText(GOLD, "WILD"))
    rf:Hide()
    f.reelFx[c] = rf
    -- the gauntlet that climbs the reel
    local gl = CreateFrame("Frame", nil, grid)
    gl:SetSize(FC + 6, FC + 6)
    gl:SetFrameLevel(grid:GetFrameLevel() + 9)
    gl.glow = tex(gl, "BACKGROUND", "glow", "ADD")
    gl.glow:SetPoint("CENTER")
    gl.glow:SetSize(FC * 2, FC * 2)
    gl.icon = tex(gl, "ARTWORK")
    gl.icon:SetAllPoints()
    gl.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    gl:Hide()
    f.gloves[c] = gl
    local cg = tex(grid, "BACKGROUND", "glow", "ADD", 1)
    cg:SetSize(FC * 2, GH)
    cg:SetPoint("TOP", grid, "TOPLEFT", (c - 1) * STEP + FC / 2, 0)
    cg:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
    cg:Hide()
    f.colGlow[c] = cg
  end
  local glass = CreateFrame("Frame", nil, win)
  glass:SetAllPoints(grid)
  glass:SetFrameLevel(grid:GetFrameLevel() + 10)
  local gloss = tex(glass, "OVERLAY", "gloss", "ADD", 1)
  gloss:SetAllPoints()
  gloss:SetAlpha(0.3)
  local flash = tex(glass, "OVERLAY", nil, "ADD", 2)
  flash:SetColorTexture(1, 0.85, 0.6, 1)
  flash:SetAllPoints()
  flash:SetAlpha(0)
  f.flash = flash
  -- the crowd's roar / a line's total multiplier, over the middle of the reels
  local big = CreateFrame("Frame", nil, win)
  big:SetSize(240, 70)
  big:SetPoint("CENTER", grid, "CENTER")
  big:SetFrameLevel(grid:GetFrameLevel() + 12)
  big.glow = tex(big, "BACKGROUND", "glow", "ADD")
  big.glow:SetPoint("CENTER")
  big.glow:SetSize(300, 130)
  big.glow:SetVertexColor(1, 0.55, 0.2)
  big.text = text(big, MORPH, 30, "THICKOUTLINE")
  big.text:SetPoint("CENTER")
  big:Hide()
  f.big = big

  -- Glory meters either side of the reels (free spins only)
  f.meters = { red = buildMeter(stage, "red"), blue = buildMeter(stage, "blue") }
  f.meters.red:SetPoint("RIGHT", win, "LEFT", -6, 0)
  f.meters.blue:SetPoint("LEFT", win, "RIGHT", 6, 0)

  self:BuildArenaPaytable(parent)
  for c = 1, COLS do for r = 1, ROWS do setSym(f.cells[c][r], randomSym()) end end
end

function UI:BuildArenaPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_arena")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffff8040GURUBASHI BRAWL PAYTABLE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.42, 0.2, 0.06 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  local head = text(p, FRIZ, 9, "OUTLINE")
  head:SetPoint("TOPRIGHT", -30, -56)
  head:SetText("|cffe0c080IN A ROW ON A LINE:|r|cffaaaaaa    3            4            5|r")
  p.rows = {}
  local y = -70
  for i = 1, G.NPAY do
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(FRAME_W - 90, 18)
    row:SetPoint("TOP", 0, y - (i - 1) * 19)
    row.icon = tex(row, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT", 0, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.icon:SetTexture(FX.Icon(G.Symbols[i].icons))
    row.name = text(row, FRIZ, 9, "OUTLINE")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    local team = G.TEAM[i]
    row.name:SetText(team and (G.Symbols[i].name .. "  " .. colorText(TEAM_COL[team], "(" .. G.TEAM_NAME[team] .. ")")) or G.Symbols[i].name)
    row.cols = {}
    for k = 1, 3 do
      local v = text(row, LEDF, 11, "OUTLINE")
      v:SetPoint("RIGHT", -(3 - k) * 60, 0)
      v:SetWidth(60)
      v:SetJustifyH("RIGHT")
      row.cols[k] = v
    end
    row.sym = i
    p.rows[i] = row
  end
  local rules = text(p, FRIZ, 9, "OUTLINE")
  rules:SetPoint("TOP", 0, y - G.NPAY * 19 - 6)
  rules:SetWidth(FRAME_W - 76)
  rules:SetJustifyH("LEFT")
  rules:SetSpacing(2)
  p.rules = rules
  self:RulesPage(p)
  p:Hide()
  self.arena.paytable = p
end

function UI:ToggleArenaPaytable()
  local p = self.arena.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Line pays for your current bet of " .. ns.Money(bet) .. " (14 lines, left to right)")
  for _, row in ipairs(p.rows) do
    local pay = G.Pays[row.sym]
    for k = 1, 3 do row.cols[k]:SetText(compact(pay[k] * G.Tune.payScale * bet)) end
  end
  p.rules:SetText(UI.RulesText({
    { "HOW IT PAYS", "ffc080", {
      "14 lines on 5 reels of 4, paying left to right from the first reel, 3 or more of a kind.",
      "|cffffd060GURUBASHI IDOL|r is wild. A line of wilds alone pays as the Stormwind Champion.",
      "Champions fight for a side: " .. colorText(RED, "Horde") .. " (Orgrimmar Gladiator, Darkspear Brawler) or " .. colorText(BLUE, "Alliance") .. " (Stormwind Champion, Ironforge Pit Fighter).",
    } },
    { "GAUNTLETS", "ff8040", {
      "A " .. colorText(RED, "Horde") .. " or " .. colorText(BLUE, "Alliance") .. " Gauntlet (one per reel at most) turns its reel wild from where it landed up to the top, but only when that makes it part of a win.",
      "On the way up it punches every champion of the other side and every wild: each punch adds |cffff8040x2 to x200|r to the reel. No punches: x1.",
      "A line through several gauntlet reels adds their multipliers together.",
    } },
    { "SHORT JOHN'S CHEST", "ffe080", {
      "Chests land on reels 1, 3 and 5. All three at once pay the top win, |cffffd06015,000x|r.",
    } },
    { "FREE SPINS", "ffd8a0", {
      ("3 / 4 Brawl Tokens start |cffffd060ARENA BRAWL|r / |cffffd060GRAND BRAWL|r: %d free spins."):format(G.FREE_SPINS),
      "Every punch a side's gauntlet lands is a point of |cffffe0a0GLORY|r for that side. 3 points win a |cffff8040CHAMPION'S CHARGE|r: a respin with at least that many of the side's gauntlets as its level (3 in Arena Brawl, 4 in Grand Brawl, then one more each charge, up to 5). Gauntlets in a charge don't earn Glory.",
      "2 tokens give +2 spins, 3 or more +4.",
      "A chest landing with the tokens starts the |cffffe080CHEST EDITION|r: the crowd's roar multiplies every free spin (and charge) by x2 to x10.",
    } },
    { "MODES AND BUYS", "ffc080", {
      ("Bonus Hunt %dx your bet: 5x the chance of the free spins. Haymaker %dx: 3+ gauntlets every spin. Champion's Charge %dx: 4+ gauntlets every spin (neither has tokens)."):format(G.BuyCost("hunt"), G.BuyCost("haymaker"), G.BuyCost("charge")),
      ("Buy Arena Brawl %dx your bet, Grand Brawl %dx."):format(G.BuyCost("buy"), G.BuyCost("buy2")),
    } },
    UI.RulesNumbers("15,000", "96.2%", "in every mode, bought or not"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

local function setMeter(m, points, level, charged)
  m.level:SetText(colorText(TEAM_COL[m.team], level .. "+"))
  for k = 1, 3 do m.pips[k].fill:SetShown(charged or k <= points) end
end

function UI:RefreshArena(s)
  local f = self.arena
  if not f then return end
  local hd = f.header
  local busy = self.playing or self.awaiting
  local bet = self:CurrentBet()
  local fs = f.fs
  hd.bonus:SetShown(fs ~= nil)
  hd.mode:SetShown(fs == nil)
  hd.mid:SetShown(fs == nil)
  for _, b in pairs(hd.buys) do b:SetShown(fs == nil and (not s or s.role == "player")) end
  for _, m in pairs(f.meters) do m:SetShown(fs ~= nil) end
  if fs then
    hd.bonus.name:SetText(colorText(GOLD, BONUS_NAME[fs.bonus]) .. (fs.chest and ("  " .. colorText({ 1, 0.95, 0.7 }, "CHEST")) or ""))
    if fs.charge then
      hd.bonus.spins:SetText(colorText(TEAM_COL[fs.charge], TEAM_UP[fs.charge] .. " CHARGE"))
    else
      hd.bonus.spins:SetText(("|cffffffffSPIN %d / %d|r"):format(fs.n, fs.n + fs.left))
    end
    hd.bonus.extra:SetText(fs.roar and colorText({ 1, 0.6, 0.2 }, "ROAR x" .. fs.roar) or "")
    return
  end
  local mode = self:ArenaMode()
  hd.mode.text:SetText(MODE_LABEL[mode])
  hd.mode.litColor = MODE_COL[mode]
  hd.mode:SetLit(mode ~= "base")
  hd.mode:SetEnabled(not busy and self.auto == 0)
  hd.mid:SetText(mode == "base" and "|cffaaaaaa15,000x max|r"
    or (colorText(MODE_COL[mode], ("%dx"):format(G.BuyCost(mode))) .. " |cffffffff" .. ns.Money(ns.SpinCost("arena", bet, false, mode)) .. "|r"))
  local ok = s and s.role == "player" and s.seated and s.verified and not s.pending and not busy
    and self.auto == 0 and bet <= ns.GameMaxBet("arena", s.maxBet, s.cap)
  for opt, b in pairs(hd.buys) do b:SetEnabled(ok and s.balance >= G.BuyCost(opt) * bet and true or false) end
end

function UI:AskBuyArena(opt)
  local s = S()
  if not s or s.role ~= "player" or self.playing then return end
  local M = G.MODES[opt]
  local d = StaticPopup_Show("GALLYWIXKETTLES_BUY_ARENA", (M.name:gsub("^Buy ", "")), ns.Money(G.BuyCost(opt) * self:CurrentBet()))
  if d then d.data = opt end
end

StaticPopupDialogs["GALLYWIXKETTLES_BUY_ARENA"] = {
  text = "Buy %s for %s?\n\n10 free spins in the Gurubashi Arena.",
  button1 = "Buy",
  button2 = "Cancel",
  OnAccept = function(self, data) UI:OnSpinClicked(false, true, data or (self and self.data)) end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function hideReels(f)
  for c = 1, COLS do
    f.reelFx[c]:Hide()
    f.gloves[c]:Hide()
  end
end

-- The reels spin: every column scrolls until its result lands.
function UI:ArenaStartReels()
  local f = self.arena
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("")
  f.spinning = true
  f.big:Hide()
  hideReels(f)
  for c = 1, COLS do
    f.colGlow[c]:Hide()
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      cell.glow:Hide()
      cell.dim:Hide()
    end
  end
  f.reelOpts = f.reelOpts or {
    cells = f.cells, cols = COLS, rows = ROWS, step = STEP, setOff = setOff,
    setSym = function(cell, sym) setSym(cell, sym) end,
    rand = function()
      local x = random()
      if x < 0.05 then return random() < 0.5 and FIST_R or FIST_B end
      if x < 0.07 then return SCAT end
      return randomSym(f.fs ~= nil)
    end,
  }
  H.SpinStart(f, f.reelOpts)
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = nil
  FX.Sound("whoosh")
end

function UI:ArenaAbort()
  local f = self.arena
  if not f then return end
  f.spinning = false
  f.fs = nil
  f.big:Hide()
  hideReels(f)
  for _, m in pairs(f.meters) do m:Hide() end
  for c = 1, COLS do
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      setSym(cell, randomSym())
      setOff(cell, 0)
    end
  end
end

function UI:ArenaFrame(dt)
  local f = self.arena
  if not f or not f.stage:IsShown() then return end
  if f.reelOpts then H.SpinFrame(f, dt, f.reelOpts) end
  local t = FX.time or 0
  for c = 1, COLS do
    local rf = f.reelFx[c]
    if rf:IsShown() then rf.blaze:SetAlpha(0.7 + 0.25 * sin(t * 9 + c)) end
    local gl = f.gloves[c]
    if gl:IsShown() then gl.glow:SetAlpha(0.6 + 0.3 * sin(t * 12 + c)) end
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      if cell.ring:IsShown() then cell.ring:SetAlpha(0.45 + 0.3 * sin(t * 5 + c + r)) end
      if cell.glow:IsShown() then cell.glow:SetAlpha(0.55 + 0.45 * sin(t * 8)) end
      H.WinHop(cell, t)
    end
  end
  for _, m in pairs(f.meters) do
    if m:IsShown() then m.glow:SetAlpha((m.hot and 0.55 or 0.18) + 0.12 * sin(t * (m.hot and 10 or 2))) end
  end
  if f.big:IsShown() then f.big.glow:SetAlpha(0.55 + 0.3 * sin(t * 6)) end
  f.windowGlow:SetAlpha(0.38 + 0.1 * sin(t * 1.7))
end

---------------------------------------------------------------------------
-- Playback
---------------------------------------------------------------------------

local function describe(wins, bet)
  local list = {}
  for i = 1, #wins do list[i] = wins[i] end
  table.sort(list, function(a, b) return a.x > b.x end)
  local parts = {}
  for i = 1, min(2, #list) do
    local w = list[i]
    parts[#parts + 1] = ("Line %d: %d x %s%s - %s"):format(w.line, w.n, G.Symbols[w.sym].name,
      w.mult > 1 and (" |cffff8040x" .. w.mult .. "|r") or "", compact(G.Payout(w.x, bet)))
  end
  while #parts > 1 and #table.concat(parts, "   ") > 64 do parts[#parts] = nil end -- one line only
  if #list > #parts then parts[#parts + 1] = ("+%d more"):format(#list - #parts) end
  return table.concat(parts, "   ")
end

local lastRoar = 0
local function crowd()
  local now = GetTime()
  if now - lastRoar > 2 then
    lastRoar = now
    FX.Voice("arena", "roar")
  end
end

function UI:PlayArena(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local f = self.arena

  self.awaiting = false
  self.playing = true
  self.bet = bet
  self.featureHit = false
  self.overlay:Hide()
  if self.bigWin then self.bigWin:Hide() end
  self.overlayActive = false
  FX.rate = 1
  f.fs = nil
  f.big:Hide()
  local mode = res.mode or "base"
  local M = G.MODES[mode] or G.MODES.base
  self.tierBase = (not M.buy and M.cost > 1) and bet * M.cost or nil
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end
  if not f.spinning then self:ArenaStartReels() end

  local running = 0
  local function addRunning(x, dur)
    local from = running
    running = min(G.MAX_WIN_X, running + x)
    if running == from then return end
    FX.CountUp(self.winLED.value, G.Payout(from, bet), G.Payout(running, bet), (dur or 0.4) * pace(), ns.Money, nil, false)
  end

  local steps = res.steps
  local i = 0
  local nextStep
  local grid
  local function cell(c, r) return f.cells[c][r] end

  local function clearMarks()
    for c = 1, COLS do
      for r = 1, ROWS do
        local ce = cell(c, r)
        ce.glow:Hide()
        ce.dim:Hide()
      end
    end
  end

  local function chain(list, done)
    local k = 0
    local function go()
      if token ~= UI.playToken then return end
      k = k + 1
      if list[k] then list[k](go) elseif done then done() end
    end
    go()
  end

  local function flash(a)
    FX.Fade(f.flash, a or 0.5, 0, 0.35)
  end

  local function bigText(s, col, hold, after)
    local big = f.big
    big.text:SetText(colorText(col, s))
    big.glow:SetVertexColor(col[1], col[2], col[3])
    big:SetAlpha(0)
    big:Show()
    FX.Fade(big, 0, 1, 0.15)
    FX.Pop(big, 1.4, 1, 0.3, Ease.outElastic)
    local bx, by = FX.Pos(big)
    FX.Shockwave(bx, by, 170, col[1], col[2], col[3])
    W(hold, function()
      FX.Fade(big, 1, 0, 0.2, function() big:Hide() end)
      if after then after() end
    end)
  end

  ---------------------------------------------------------------- the reels land
  -- base: true on paid spins (tokens and chests can land; anticipation)
  local function land(sp, base, after)
    grid = sp.grid
    hideReels(f)
    local elapsed = GetTime() - (self.spinStarted or GetTime())
    local first = max(0.1, 0.4 - elapsed)
    local tokens, chests = 0, 0
    local function landCol(c)
      H.SpinLand(f, c)
      for r = 1, ROWS do
        local ce = cell(c, r)
        setSym(ce, grid[c][r])
        setOff(ce, GH + FC)
      end
      f.colGlow[c]:Hide()
      if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
      local function landed()
        if token ~= UI.playToken then return end
        FX.Sound("reel_stop")
        H.LandPuff(cell(c, ROWS))
        for rr = 1, ROWS do
          local sym = grid[c][rr]
          local cc = cell(c, rr)
          if sym == SCAT then
            tokens = tokens + 1
            local x, y = FX.Pos(cc)
            FX.Sparkles(x, y, 10, 50, GOLD[1], GOLD[2], GOLD[3])
            FX.Pop(cc.holder, 1.4, 1, 0.35)
            FX.Sound("scatter" .. min(3, tokens))
          elseif sym == CHEST then
            chests = chests + 1
            local x, y = FX.Pos(cc)
            FX.Sparkles(x, y, 12, 55, 1, 0.9, 0.5)
            FX.Shockwave(x, y, 80, 1, 0.9, 0.5)
            FX.Pop(cc.holder, 1.45, 1, 0.35, Ease.outElastic)
            FX.Sound("coin")
          elseif sym == FIST_R or sym == FIST_B then
            FX.Pop(cc.holder, 1.3, 1, 0.3)
            FX.Sound("slam")
          end
        end
        if c == COLS then
          f.spinning = false
          after()
          return
        end
        -- anticipation: one more token starts the free spins; a third chest pays the top win
        local tense = base and (tokens == 2 or (chests == 2 and c >= 3))
        if tense then
          local nc = c + 1
          local cg = f.colGlow[nc]
          cg:SetVertexColor(chests == 2 and 1 or GOLD[1], chests == 2 and 0.95 or GOLD[2], chests == 2 and 0.6 or GOLD[3])
          cg:Show()
          FX.Tween(0.95, function(t) cg:SetAlpha(0.45 + 0.4 * sin(t * 24)) end)
          self.antSound = FX.Sound("anticipation")
          self.status:SetText(chests == 2 and "|cffffe080Short John's eyeing his last chest...|r"
            or "|cffffd060The crowd's on its feet... one more Brawl Token!|r")
          W(0.95, function() landCol(nc) end)
        else
          W(0.07, function() landCol(c + 1) end)
        end
      end
      local done = 0
      for r = ROWS, 1, -1 do
        local ce = cell(c, r)
        local from = GH + FC + (ROWS - r) * 10
        FX.Tween(0.28 * pace(), function(t) setOff(ce, from * (1 - t)) end, function()
          done = done + 1
          if done == ROWS then landed() end
        end, Ease.outBack)
      end
    end
    W(first, function() landCol(1) end)
  end

  ---------------------------------------------------------------- a gauntlet rises
  local function placeGlove(gl, c, row)
    gl:ClearAllPoints()
    gl:SetPoint("CENTER", f.grid, "TOPLEFT", (c - 1) * STEP + FC / 2, -((row - 1) * STEP + FC / 2))
  end

  local function rise(fist, after)
    local c = fist.reel
    local col = TEAM_COL[fist.team]
    local rf, gl = f.reelFx[c], f.gloves[c]
    rf:ClearAllPoints()
    rf:SetPoint("TOP", f.grid, "TOPLEFT", (c - 1) * STEP + FC / 2, 0)
    rf:SetHeight(fist.row * STEP - FG)
    rf.blaze:SetVertexColor(col[1], col[2], col[3])
    rf.mult:SetText("")
    rf:SetAlpha(0)
    rf:Show()
    FX.Fade(rf, 0, 1, 0.2)
    gl.icon:SetTexture(FX.Icon(G.Symbols[G.FIST_OF[fist.team]].icons))
    gl.glow:SetVertexColor(col[1], col[2], col[3])
    placeGlove(gl, c, fist.row)
    gl:Show()
    FX.Pop(gl, 1.5, 1, 0.3, Ease.outElastic)
    cell(c, fist.row).holder:SetAlpha(0.3)
    FX.Sound("whoosh")
    self.status:SetText(colorText(col, TEAM_UP[fist.team] .. " GAUNTLET!"))
    local at, sum, k = fist.row, 0, 0
    local function finish()
      -- the reel is wild now, with its multiplier
      for r = 1, fist.row do
        local ce = cell(c, r)
        setSym(ce, WILD)
        ce.label:SetText("")
        ce.holder:SetAlpha(0.35)
      end
      FX.Fade(gl, 1, 0, 0.2, function() gl:Hide() end)
      rf.mult:SetText(colorText(multColor(fist.mult), "x" .. fist.mult))
      FX.Pop(rf, 1.2, 1, 0.3, Ease.outElastic)
      local x, y = FX.Pos(rf)
      FX.Shockwave(x, y, 120, col[1], col[2], col[3])
      if fist.mult >= 50 then
        FX.Shake(self.content, 5, 0.35)
        crowd()
      end
      W(0.35, after)
    end
    local function nextPunch()
      if token ~= UI.playToken then return end
      k = k + 1
      local p = fist.punches[k]
      local to = p and p.row or 1
      local from = at
      local dur = max(0.08, 0.11 * (from - to))
      local function arrive()
        if token ~= UI.playToken then return end
        at = to
        placeGlove(gl, c, to)
        if not p then finish() return end
        -- the punch
        sum = sum + p.val
        local ce = cell(c, to)
        local pc = multColor(p.val)
        ce.punch:SetText(colorText(pc, "+x" .. p.val))
        FX.Pop(ce.holder, 1.35, 1, 0.25)
        local x, y = FX.Pos(ce)
        FX.Shockwave(x, y, 90, pc[1], pc[2], pc[3])
        FX.Sparkles(x, y, 10, 50, col[1], col[2], col[3])
        FX.Pop(gl, 1.35, 1, 0.2)
        FX.Sound("slam")
        if p.val >= 50 then flash(0.4) crowd() end
        rf.mult:SetText(colorText(multColor(sum), "x" .. sum))
        W(p.val >= 50 and 0.55 or 0.32, nextPunch)
      end
      if from == to then arrive() return end
      FX.Tween(dur * pace(), function(t) placeGlove(gl, c, from + (to - from) * t) end, arrive, Ease.inQuad)
    end
    W(0.25, nextPunch)
  end

  local function fists(sp, after)
    local list = {}
    for _, c in ipairs(sp.fired) do
      local fist = sp.fists[c]
      list[#list + 1] = function(go) rise(fist, go) end
    end
    chain(list, after)
  end

  ---------------------------------------------------------------- line wins
  local function wins(sp, after)
    if #sp.wins == 0 then after() return end
    local hit = {}
    for _, w in ipairs(sp.wins) do
      local line = G.LINES[w.line]
      for c = 1, w.n do hit[c * 10 + line[c]] = true end
    end
    for c = 1, COLS do
      for r = 1, ROWS do
        local ce = cell(c, r)
        if hit[c * 10 + r] then
          ce.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
          ce.glow:Show()
          FX.Pop(ce.holder, 1.15, 1, 0.3)
        else
          ce.dim:Show()
        end
      end
    end
    self.status:SetText(describe(sp.wins, bet))
    FX.Sound(sp.win >= 5 and "win_big" or "win_small")
    if sp.win >= 20 then
      FX.Voice("arena", "bigwin")
      local x, y = FX.Pos(f.window)
      FX.CoinBurst(x, y, min(30, 8 + floor(sp.win / 4)), sp.win >= 100 and 1.3 or 1)
      FX.Shake(self.content, sp.win >= 100 and 6 or 3, 0.3)
    end
    self.lightMode = "win"
    addRunning(sp.win, sp.win >= 5 and 0.9 or 0.5)
    W(sp.win >= 5 and 1.3 or 0.8, function() clearMarks() after() end)
  end

  ---------------------------------------------------------------- one grid, start to end
  local function playGrid(sp, base, after)
    local list = {
      function(go) land(sp, base, go) end,
      function(go) fists(sp, go) end,
      function(go) wins(sp, go) end,
    }
    chain(list, after)
  end

  local function markSyms(sym, col)
    for c = 1, COLS do
      for r = 1, ROWS do
        if grid[c][r] == sym then
          local ce = cell(c, r)
          ce.glow:SetVertexColor(col[1], col[2], col[3])
          ce.glow:Show()
          FX.Pop(ce.holder, 1.5, 1, 0.45, Ease.outElastic)
          local x, y = FX.Pos(ce)
          FX.Sparkles(x, y, 12, 50, col[1], col[2], col[3])
          FX.Shockwave(x, y, 90, col[1], col[2], col[3])
        end
      end
    end
  end

  ---------------------------------------------------------------- a paid spin
  local function spin(sp)
    local list = {
      function(go) playGrid(sp, M.fists == nil, go) end,
    }
    if sp.trigger then
      list[#list + 1] = function(go)
        markSyms(SCAT, GOLD)
        if sp.chestBonus then markSyms(CHEST, { 1, 0.95, 0.6 }) end
        FX.Sound("feature")
        FX.Shake(self.content, 4, 0.3)
        crowd()
        self.status:SetText(colorText(GOLD, BONUS_NAME[sp.trigger] .. "!") .. (sp.chestBonus and ("  " .. colorText({ 1, 0.95, 0.7 }, "CHEST EDITION")) or ""))
        W(1.5, function() clearMarks() go() end)
      end
    end
    chain(list, nextStep)
  end

  ---------------------------------------------------------------- three chests
  local function jackpot(st)
    self.featureHit = true
    markSyms(CHEST, { 1, 0.95, 0.6 })
    FX.Sound("jackpot")
    FX.Voice("arena", "feature", true)
    flash(0.8)
    FX.Shake(self.content, 8, 0.6)
    W(1.2, function()
      clearMarks()
      self:ShowOverlay("SHORT JOHN'S CHESTS", "", { 1, 0.85, 0.4 }, "three chests pay the top win")
      self.coinFountain = 40
      FX.CountUp(self.overlay.sub, 0, G.Payout(st.pay, bet), 2.2 * pace(), ns.Money)
      addRunning(st.pay, 2.2)
      W(3.6, function() self:HideOverlay(nextStep) end)
    end)
  end

  ---------------------------------------------------------------- the free spins
  local function bonus(st)
    self.featureHit = true
    self.lightMode = "feature"
    clearMarks()
    local fs = { bonus = st.bonus, chest = st.chest, n = 0, left = G.FREE_SPINS }
    f.fs = fs
    local lv = G.BONUS[st.bonus].level
    setMeter(f.meters.red, 0, lv)
    setMeter(f.meters.blue, 0, lv)
    f.meters.red.hot, f.meters.blue.hot = false, false
    self:Tint(1.1, 0.85, 0.65, { 1, 0.6, 0.25 })
    FX.Sound("freespins")
    W(0.3, function() FX.Voice("arena", "feature") end)
    crowd()
    FX.Shake(self.content, 6, 0.4)
    local hint = st.chest and "chest edition: the crowd's roar multiplies every spin"
      or ("3 Glory wins a Champion's Charge with %d+ gauntlets"):format(lv)
    self:ShowOverlay(BONUS_NAME[st.bonus], ("|cffffffff%d FREE SPINS|r"):format(G.FREE_SPINS), GOLD, hint)
    self:RefreshArena(S())
    local list = {}
    local total = 0
    for k, sp in ipairs(st.spins) do
      if sp.kind == "charge" then
        list[#list + 1] = function(go)
          -- the charge: an announcement, then a respin with the side's gauntlets
          fs.charge = sp.team
          fs.roar = nil
          local col = TEAM_COL[sp.team]
          local m = f.meters[sp.team]
          m.hot = false
          setMeter(m, sp.points[sp.team], sp.level[sp.team])
          FX.Sound("feature")
          FX.Voice("arena", "feature")
          flash(0.5)
          FX.Shake(self.content, 5, 0.35)
          self:ShowOverlay(TEAM_UP[sp.team] .. " CHARGE", colorText(col, ("%d+ GAUNTLETS"):format(sp.guaranteed)), col, "a respin; these gauntlets earn no Glory")
          self:RefreshArena(S())
          W(1.8, function()
            self:HideOverlay(function()
              self:ArenaStartReels()
              W(0.45, go)
            end)
          end)
        end
      else
        list[#list + 1] = function(go)
          fs.charge = nil
          fs.roar = nil
          fs.n = fs.n + 1
          fs.left = sp.left - sp.extra
          self:RefreshArena(S())
          self:ArenaStartReels()
          W(0.45, go)
        end
      end
      list[#list + 1] = function(go) playGrid(sp, false, go) end
      if sp.roar and sp.win > 0 then
        list[#list + 1] = function(go)
          fs.roar = sp.roar
          self:RefreshArena(S())
          crowd()
          FX.Sound("win_big")
          self.status:SetText(("|cffff9040THE CROWD ROARS x%d|r  %s  =  |cffffffff%s|r"):format(sp.roar,
            ns.Money(G.Payout(sp.win, bet)), ns.Money(G.Payout(sp.pay, bet))))
          addRunning(sp.pay - sp.win, 0.8)
          bigText("ROAR x" .. sp.roar, { 1, 0.6, 0.2 }, 1.0, go)
        end
      end
      list[#list + 1] = function(go)
        total = total + sp.pay
        -- Glory: the punches this spin landed fill the meters
        local seq = {}
        if sp.kind == "free" then
          -- the charges this spin won, by side: the first one's gauntlet count
          local charges = {}
          local j = k + 1
          while st.spins[j] and st.spins[j].kind == "charge" do
            local ch = st.spins[j]
            charges[ch.team] = charges[ch.team] or ch.guaranteed
            j = j + 1
          end
          for _, team in ipairs(G.TEAMS) do
            local m = f.meters[team]
            if (sp.glory[team] or 0) > 0 then
              seq[#seq + 1] = function(g2)
                local x, y = FX.Pos(m)
                local col = TEAM_COL[team]
                FX.Sparkles(x, y, 10, 40, col[1], col[2], col[3])
                FX.Sound("gem_lock")
                if charges[team] then
                  -- full: the charge is coming
                  setMeter(m, 3, charges[team], true)
                  m.hot = true
                  FX.Pop(m, 1.15, 1, 0.3)
                  self.status:SetText(colorText(col, TEAM_UP[team] .. " GLORY! A CHAMPION'S CHARGE!"))
                else
                  setMeter(m, sp.points[team], sp.level[team])
                end
                W(charges[team] and 0.7 or 0.35, g2)
              end
            end
          end
        end
        if (sp.extra or 0) > 0 then
          seq[#seq + 1] = function(g2)
            markSyms(SCAT, GOLD)
            FX.Sound("freespins")
            crowd()
            fs.left = sp.left
            self:ShowOverlay(("+%d FREE SPINS"):format(sp.extra), "", GOLD, "the brawl goes on")
            self:RefreshArena(S())
            W(1.8, function() clearMarks() self:HideOverlay(function() W(0.15, g2) end) end)
          end
        end
        chain(seq, go)
      end
    end
    -- the end
    list[#list + 1] = function(go)
      FX.Sound("collect")
      W(0.4, function() FX.Voice("arena", "bigwin") end)
      self:ShowOverlay(BONUS_NAME[st.bonus], "", GOLD, ("%d free spins%s"):format(fs.n, st.chest and ", chest edition" or ""))
      self.coinFountain = 20
      FX.CountUp(self.overlay.sub, 0, G.Payout(st.pay, bet), 1.6 * pace(), ns.Money)
      W(3.2, function()
        self:HideOverlay(function()
          f.fs = nil
          hideReels(f)
          self:Tint(1, 1, 1, nil)
          self:RefreshArena(S())
          go()
        end)
      end)
    end
    W(3.0, function()
      self:HideOverlay()
      W(0.3, function() chain(list, nextStep) end)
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
      spin(st)
    elseif t == "chests" then
      jackpot(st)
    elseif t == "bought" then
      self.status:SetText(colorText(GOLD, BONUS_NAME[st.bonus] .. " bought"))
      W(0.6, nextStep)
    elseif t == "bonus" then
      bonus(st)
    elseif t == "done" then
      f.spinning = false
      if st.capped then self.status:SetText("|cffffd100MAX WIN - 15,000x|r") end
      self:FinishPlay(st, bet, win, s, balanceBefore, balanceAfter, W)
    else
      nextStep()
    end
  end
  nextStep()
end
