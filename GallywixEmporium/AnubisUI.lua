-- Ahn'Qiraj's Hand of the Anubisath: the 5x6 cluster-pays grid with cascades, the
-- Red / Blue Soul Orbs and their growing multipliers, the Underworld (column
-- multipliers woken by Green Orbs, Anubisath Skulls), the Judgment hold-and-win
-- (skulls, ice blocks, crushers), the two buys, paytable and playback.
-- It sits in the shared cabinet built by UI.lua.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.AnubisEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local GRID_W, FRAME_W = H.GRID_W, H.FRAME_W
local floor, min, max, sin, random = math.floor, math.min, math.max, math.sin, math.random

local COLS, ROWS = G.COLS, G.ROWS
local FC, FG = 42, 4
local STEP = FC + FG
local GW, GH = STEP * COLS - FG, STEP * ROWS - FG
local MH = 28 -- the column multiplier strip
local RED, BLUE, SCAT, SKULL, GREEN = G.RED, G.BLUE, G.SCAT, G.SKULL, G.GREEN

local SAND = { 1, 0.82, 0.45 }
local GOLD = { 1, 0.82, 0.3 }
local REDC = { 1, 0.3, 0.25 }
local BLUEC = { 0.35, 0.65, 1 }
local GREENC = { 0.4, 1, 0.45 }
local VOID = { 0.75, 0.45, 1 }
local FROST = { 0.6, 0.9, 1 }
local BONE = { 0.95, 0.9, 0.75 }
local JCOL = {
  skull = BONE, eskull = VOID, anubis = GOLD, eanubis = VOID, ice = FROST, crusher = { 1, 0.55, 0.3 },
}

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end
local function money(x, bet) return compact(G.Payout(x, bet)) end
local function fmtM(x)
  if x >= 1000 then return compact(floor(x)) .. "x" end
  if x == floor(x) then return floor(x) .. "x" end
  return ("%.1fx"):format(x)
end

---------------------------------------------------------------------------
-- Cells
---------------------------------------------------------------------------

local function newCell(parent, c, r)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(FC, FC)
  f:SetPoint("TOPLEFT", (c - 1) * STEP, -(r - 1) * STEP)
  f:SetFrameLevel(parent:GetFrameLevel() + 3)
  local h = CreateFrame("Frame", nil, f)
  h:SetSize(FC, FC)
  h:SetPoint("CENTER")
  f.holder = h
  f.glow = tex(h, "BACKGROUND", "tileglow", "ADD", 1)
  f.glow:SetPoint("CENTER")
  f.glow:SetSize(FC + 14, FC + 14)
  f.glow:Hide()
  f.icon = tex(h, "ARTWORK")
  f.icon:SetPoint("TOPLEFT", 4, -4)
  f.icon:SetPoint("BOTTOMRIGHT", -4, 4)
  f.fire = tex(h, "ARTWORK", "glow", "ADD", 2)
  f.fire:SetPoint("CENTER")
  f.fire:SetSize(FC + 14, FC + 14)
  f.fire:Hide()
  f.ice = tex(h, "OVERLAY", "tileglow", "ADD", 3)
  f.ice:SetPoint("CENTER")
  f.ice:SetSize(FC + 6, FC + 6)
  f.ice:SetVertexColor(FROST[1], FROST[2], FROST[3])
  f.ice:Hide()
  f.dim = tex(h, "OVERLAY", nil, nil, 5)
  f.dim:SetColorTexture(0, 0, 0, 0.62)
  f.dim:SetPoint("TOPLEFT", 2, -2)
  f.dim:SetPoint("BOTTOMRIGHT", -2, 2)
  f.dim:Hide()
  f.value = text(h, MORPH, 13, "THICKOUTLINE")
  f.value:SetPoint("BOTTOM", 0, 0)
  f.tag = text(h, FRIZ, 7, "OUTLINE")
  f.tag:SetPoint("TOP", 0, 0)
  f.c, f.r = c, r
  return f
end

local function setOff(cell, dy)
  cell.holder:ClearAllPoints()
  cell.holder:SetPoint("CENTER", cell, "CENTER", 0, dy)
end

local function reset(cell)
  if cell.fade then FX.Cancel(cell.fade) cell.fade = nil end
  cell.glow:Hide()
  cell.dim:Hide()
  cell.fire:Hide()
  cell.ice:Hide()
  cell.holder:SetScale(1)
  cell.holder:SetAlpha(1)
  cell.icon:SetAlpha(1)
  cell.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  cell.icon:SetVertexColor(1, 1, 1)
  cell.icon:SetRotation(0)
  cell.value:SetText("")
  cell.tag:SetText("")
  cell.judge = nil
end

local function orbText(sym, m)
  return colorText(sym == RED and REDC or BLUEC, "x" .. m)
end

local function setSym(cell, sym, mult)
  reset(cell)
  cell.sym = sym
  if sym and G.Symbols[sym] then
    cell.icon:SetTexture(FX.Icon(G.Symbols[sym].icons))
    if sym == RED or sym == BLUE then
      local col = sym == RED and REDC or BLUEC
      cell.fire:SetVertexColor(col[1], col[2], col[3])
      cell.fire:Show()
      cell.value:SetText(orbText(sym, mult or 1))
    elseif sym == SCAT then
      cell.fire:SetVertexColor(SAND[1], SAND[2], SAND[3])
      cell.fire:Show()
    elseif sym == SKULL then
      cell.fire:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
      cell.fire:Show()
    elseif sym == GREEN then
      cell.fire:SetVertexColor(GREENC[1], GREENC[2], GREENC[3])
      cell.fire:Show()
    end
  else
    cell.icon:SetTexture(nil)
  end
end

-- a Judgment cell: blank, or a skull / anubisath skull / ice block / crusher
local function setJudge(cell, kind, val)
  reset(cell)
  cell.sym = nil
  if not kind then
    cell.icon:SetTexture(nil)
    return
  end
  local base = (kind == "eskull" and "skull") or (kind == "eanubis" and "anubis") or kind
  cell.icon:SetTexture(FX.Icon(G.JudgeSyms[base].icons))
  local col = JCOL[kind]
  if kind == "skull" or kind == "eskull" then
    cell.value:SetText(colorText(col, "+" .. val))
  elseif kind == "anubis" or kind == "eanubis" then
    cell.value:SetText(colorText(col, "x" .. val))
  else
    cell.value:SetText(val > 0 and colorText(col, fmtM(val)) or "")
    cell.ice:SetShown(kind == "ice")
  end
  if kind == "eskull" or kind == "eanubis" then
    cell.fire:SetVertexColor(VOID[1], VOID[2], VOID[3])
    cell.fire:Show()
    cell.tag:SetText(colorText(VOID, "EPIC"))
  elseif kind == "crusher" then
    cell.fire:SetVertexColor(col[1], col[2], col[3])
    cell.fire:Show()
  end
  cell.judge = kind
end

local function randomSym()
  local w = G.Tune.w
  local total = 0
  for i = 1, G.NPAY do total = total + w[i] end
  local x = random() * total
  for i = 1, G.NPAY do
    x = x - w[i]
    if x < 0 then return i end
  end
  return G.NPAY
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

-- the column strip: values and which columns are awake
local function setMeters(f, list, active)
  for c = 1, COLS do
    local m = f.meters[c]
    local v = list and list[c] or 0
    m.val = v
    local on = not active or active[c]
    m.bg:SetVertexColor(on and 0.85 or 0.35, on and 0.65 or 0.32, on and 0.3 or 0.3)
    m.text:SetText(colorText(on and (v > 0 and GOLD or SAND) or { 0.55, 0.55, 0.55 }, fmtM(v)))
    m.lock:SetShown(not on)
  end
end

function UI:BuildAnubis(parent)
  local f = { cells = {}, colGlow = {}, meters = {} }
  self.anubis = f
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  f.stage = stage

  -- header: buys, or the feature
  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(GRID_W + 40, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.95, 0.75, 0.4)
  hd.mid = text(hd, MORPH, 11, "OUTLINE")
  hd.mid:SetPoint("LEFT", 8, 0)
  hd.mid:SetPoint("RIGHT", -224, 0)
  if hd.mid.SetWordWrap then hd.mid:SetWordWrap(false) end
  hd.mid:SetJustifyH("LEFT")
  hd.buys = {}
  local function buyButton(mode, label, w, tip)
    local b = skinButton(hd, label, w, 20, function() UI:AskBuyAnubis(mode) end, { 0.42, 0.28, 0.08 })
    b:SetScript("OnEnter", function(bt)
      GameTooltip:SetOwner(bt, "ANCHOR_TOP")
      GameTooltip:AddLine(G.MODES[mode].name, SAND[1], SAND[2], SAND[3])
      GameTooltip:AddLine(tip, 1, 1, 1, true)
      GameTooltip:AddLine(("%dx your bet: %s."):format(G.BuyCost(mode), ns.Money(G.BuyCost(mode) * UI:CurrentBet())), 0.7, 0.7, 0.7, true)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hd.buys[mode] = b
    return b
  end
  buyButton("buy2", ("JUDGMENT %dx"):format(G.BuyCost("buy2")), 104,
    "Judgment: 3 respins on empty reels. Skulls add to their column, Anubisath Skulls multiply it, ice banks it and a crusher keeps it all. Every landing resets the respins."):SetPoint("RIGHT", -4, 0)
  buyButton("buy", ("UNDERWORLD %dx"):format(G.BuyCost("buy")), 112,
    ("The Underworld: %d free spins. Clusters fill the column multipliers, Anubisath Skulls multiply them and Green Orbs wake their column (+%d spins)."):format(G.FREE_SPINS, G.ACTIVATE_SPINS))
    :SetPoint("RIGHT", hd.buys.buy2, "LEFT", -4, 0)
  local bi = CreateFrame("Frame", nil, hd)
  bi:SetAllPoints()
  bi:Hide()
  bi.name = text(bi, MORPH, 12, "OUTLINE")
  bi.name:SetPoint("LEFT", 8, 0)
  bi.spins = text(bi, MORPH, 12, "OUTLINE")
  bi.spins:SetPoint("CENTER", 20, 0)
  bi.won = text(bi, MORPH, 12, "OUTLINE")
  bi.won:SetPoint("RIGHT", -8, 0)
  hd.bonus = bi
  f.header = hd

  -- the grid window, with the column strip on top
  local win = CreateFrame("Frame", nil, stage)
  win:SetSize(GW + 16, GH + MH + 20)
  win:SetPoint("TOP", 0, -134)
  f.window = win
  local back = tex(win, "BACKGROUND")
  back:SetColorTexture(0.07, 0.045, 0.02, 1)
  back:SetAllPoints()
  local glow = tex(win, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -26, 26)
  glow:SetPoint("BOTTOMRIGHT", 26, -26)
  glow:SetVertexColor(SAND[1], SAND[2], SAND[3])
  glow:SetAlpha(0.45)
  f.windowGlow = glow
  local frame = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetPoint("TOPLEFT", -4, 4)
  frame:SetPoint("BOTTOMRIGHT", 4, -4)
  if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
  frame:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 })
  frame:SetBackdropBorderColor(1, 0.82, 0.45)
  frame:SetFrameLevel(win:GetFrameLevel() + 14)

  local strip = CreateFrame("Frame", nil, win)
  strip:SetSize(GW, MH)
  strip:SetPoint("TOP", 0, -6)
  strip:SetFrameLevel(win:GetFrameLevel() + 8)
  f.strip = strip
  strip.info = text(strip, MORPH, 11, "OUTLINE")
  strip.info:SetPoint("CENTER")
  strip.info:SetWidth(GW - 24) -- stay inside the gold border
  if strip.info.SetWordWrap then strip.info:SetWordWrap(false) end
  strip.info:SetText("|cffffd27aCLUSTER PAYS|r  |cffaaaaaa- Orbs grow on wins|r")
  for c = 1, COLS do
    local m = CreateFrame("Frame", nil, strip)
    m:SetSize(FC, MH - 4)
    m:SetPoint("LEFT", (c - 1) * STEP, 0)
    m.bg = tex(m, "BACKGROUND", "plaque")
    m.bg:SetAllPoints()
    m.glow = tex(m, "BORDER", "glow", "ADD")
    m.glow:SetPoint("CENTER")
    m.glow:SetSize(FC + 30, MH + 20)
    m.glow:SetVertexColor(GREENC[1], GREENC[2], GREENC[3])
    m.glow:SetAlpha(0)
    m.text = text(m, LEDF, 12, "OUTLINE")
    m.text:SetPoint("CENTER")
    m.lock = tex(m, "ARTWORK")
    m.lock:SetSize(12, 12)
    m.lock:SetPoint("TOPRIGHT", 2, 4)
    m.lock:SetTexture("Interface\\Icons\\INV_Misc_Gem_Emerald_02")
    m.lock:SetDesaturated(true)
    m.lock:SetAlpha(0.7)
    m:Hide()
    f.meters[c] = m
  end

  local grid = CreateFrame("Frame", nil, win)
  grid:SetSize(GW, GH)
  grid:SetPoint("BOTTOM", 0, 8)
  grid:SetClipsChildren(true)
  f.grid = grid
  for c = 1, COLS do
    f.cells[c] = {}
    for r = 1, ROWS do
      local plate = tex(grid, "BACKGROUND", "tile_anubis")
      plate:SetSize(FC, FC)
      plate:SetPoint("TOPLEFT", (c - 1) * STEP, -(r - 1) * STEP)
      plate:SetAlpha(0.45)
      f.cells[c][r] = newCell(grid, c, r)
    end
    local cg = tex(grid, "BACKGROUND", "glow", "ADD", 1)
    cg:SetSize(FC * 2, GH)
    cg:SetPoint("TOP", grid, "TOPLEFT", (c - 1) * STEP + FC / 2, 0)
    cg:SetVertexColor(SAND[1], SAND[2], SAND[3])
    cg:Hide()
    f.colGlow[c] = cg
  end
  local glass = CreateFrame("Frame", nil, win)
  glass:SetAllPoints(grid)
  glass:SetFrameLevel(grid:GetFrameLevel() + 9)
  local gloss = tex(glass, "OVERLAY", "gloss", "ADD", 1)
  gloss:SetAllPoints()
  gloss:SetAlpha(0.3)
  -- the eye of C'Thun opening behind the grid when a feature starts
  local eye = tex(glass, "OVERLAY", "rays", "ADD", 2)
  eye:SetPoint("CENTER")
  eye:SetSize(GH * 1.4, GH * 1.4)
  eye:SetVertexColor(VOID[1], VOID[2], VOID[3])
  eye:SetAlpha(0)
  f.eye = eye
  local big = CreateFrame("Frame", nil, win)
  big:SetSize(240, 60)
  big:SetPoint("CENTER", grid, "CENTER")
  big:SetFrameLevel(grid:GetFrameLevel() + 12)
  big.glow = tex(big, "BACKGROUND", "glow", "ADD")
  big.glow:SetPoint("CENTER")
  big.glow:SetSize(300, 110)
  big.glow:SetVertexColor(SAND[1], SAND[2], SAND[3])
  big.text = text(big, MORPH, 30, "THICKOUTLINE")
  big.text:SetPoint("CENTER")
  big:Hide()
  f.big = big

  self:BuildAnubisPaytable(parent)
  for c = 1, COLS do for r = 1, ROWS do setSym(f.cells[c][r], randomSym()) end end
end

function UI:BuildAnubisPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_anubis")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffffd27aHAND OF THE ANUBISATH|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.42, 0.28, 0.08 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  local head = text(p, FRIZ, 8, "OUTLINE")
  head:SetPoint("TOPRIGHT", -30, -56)
  head:SetText("|cffe0c080SYMBOLS IN THE CLUSTER:|r|cffaaaaaa      5                  8                 11+|r")
  p.rows = {}
  local y = -68
  local list = {}
  for s = 1, 5 do list[#list + 1] = { s } end
  list[#list + 1] = { 6, 7, 8, 9, 10 }
  for i, group in ipairs(list) do
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(FRAME_W - 70, 18)
    row:SetPoint("TOP", 0, y - (i - 1) * 19)
    local x = 0
    for k, s in ipairs(group) do
      local ic = tex(row, "ARTWORK")
      ic:SetSize(16, 16)
      ic:SetPoint("LEFT", (k - 1) * 18, 0)
      ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      ic:SetTexture(FX.Icon(G.Symbols[s].icons))
      x = k * 18
    end
    row.name = text(row, FRIZ, 9, "OUTLINE")
    row.name:SetPoint("LEFT", x + 4, 0)
    row.name:SetText(#group > 1 and "Scarabs" or G.Symbols[group[1]].name)
    row.cols = {}
    for k = 1, 3 do
      local v = text(row, LEDF, 11, "OUTLINE")
      v:SetPoint("RIGHT", -(3 - k) * 72, 0)
      v:SetWidth(70)
      v:SetJustifyH("RIGHT")
      row.cols[k] = v
    end
    row.sym = group[1]
    p.rows[i] = row
  end
  local rules = text(p, FRIZ, 9, "OUTLINE")
  p.rules = rules
  rules:SetPoint("TOP", 0, y - #list * 19 - 6)
  rules:SetWidth(FRAME_W - 76)
  rules:SetJustifyH("LEFT")
  rules:SetSpacing(2)
  p.rules = rules
  self:RulesPage(p)
  p:Hide()
  self.anubis.paytable = p
end

function UI:ToggleAnubisPaytable()
  local p = self.anubis.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Pays for your current bet of " .. ns.Money(bet))
  for _, row in ipairs(p.rows) do
    row.cols[1]:SetText(compact(G.PayFor(row.sym, 5) * bet))
    row.cols[2]:SetText(compact(G.PayFor(row.sym, 8) * bet))
    row.cols[3]:SetText(compact(G.PayFor(row.sym, 11) * bet))
  end
  p.rules:SetText(UI.RulesText({
    { "HOW IT PAYS", "ffd27a", {
      "Cluster pays: 5 or more touching up, down, left or right.",
      "Winners vanish and new symbols fall in, until no win is left.",
    } },
    { "SOUL ORBS", "ff5040", {
      "At most one |cffff5040Red|r and one |cff60a8ffBlue|r orb. Both are wild, with a multiplier starting at x1.",
      "They stay through the cascades and grow after every win they're in: Red by the size of the cluster, Blue by 1.",
      "Both in one cluster multiply each other. They reset every spin.",
    } },
    { "THE UNDERWORLD", "c080ff", {
      ("3 Qiraji Idols start %d free spins."):format(G.FREE_SPINS),
      "Every cluster adds its symbols to the multipliers of its columns. |cffffd34aAnubisath Skulls|r multiply their column x2-x10.",
      ("A column only counts once a |cff70ff70Green Orb|r wakes it (+%d spins)."):format(G.ACTIVATE_SPINS),
      "Each spin's win is multiplied by the awake columns added up.",
    } },
    { "JUDGMENT", "ff9a40", {
      "4 or more idols: 3 respins on empty reels. Anything landing resets the respins.",
      "Skulls add 1x-100x to their column. Anubisath Skulls multiply it (|cffc080ffEpic|r ones multiply every column).",
      "|cff9ad8ffIce|r banks a column, and an |cffff9a40Obsidian Crusher|r takes every ice block above it.",
      "At the end, everything on the screen pays.",
    } },
    { "BUYS", "ffd27a", {
      ("The Underworld %dx your bet. Judgment %dx."):format(G.BuyCost("buy"), G.BuyCost("buy2")),
    } },
    UI.RulesNumbers("10,000", "96.2%", "bought or not"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

function UI:RefreshAnubis(s)
  local f = self.anubis
  if not f then return end
  local hd = f.header
  local busy = self.playing or self.awaiting
  local bet = self:CurrentBet()
  local fs = f.fs
  hd.bonus:SetShown(fs ~= nil)
  if fs then
    hd.mid:SetText("")
    for _, b in pairs(hd.buys) do b:Hide() end
    if fs.judgment then
      hd.bonus.name:SetText(colorText({ 1, 0.6, 0.25 }, "JUDGMENT"))
      hd.bonus.spins:SetText(("|cffffffffRESPINS %d|r"):format(fs.left))
    else
      hd.bonus.name:SetText(colorText(VOID, "THE UNDERWORLD"))
      hd.bonus.spins:SetText(("|cffffffffSPIN %d / %d|r"):format(fs.n, fs.n + fs.left))
    end
    hd.bonus.won:SetText(fs.won > 0 and ("|cffffd34a%s|r"):format(money(fs.won, bet)) or "")
    return
  end
  hd.mid:SetText("|cffffd27aORBS GROW WITH WINS|r")
  local ok = s and s.role == "player" and s.seated and s.verified and not s.pending and not busy
    and self.auto == 0 and bet <= ns.GameMaxBet("anubis", s.maxBet, s.cap)
  for mode, b in pairs(hd.buys) do
    b:SetEnabled(ok and s.balance >= G.BuyCost(mode) * bet and true or false)
    b:SetShown(not s or s.role == "player")
  end
end

function UI:AskBuyAnubis(mode)
  local s = S()
  if not s or s.role ~= "player" or self.playing then return end
  local d = StaticPopup_Show("GALLYWIXKETTLES_BUY_ANUBIS", (G.MODES[mode].name:gsub("^Buy ", "")), ns.Money(G.BuyCost(mode) * self:CurrentBet()))
  if d then d.data = mode end
end

StaticPopupDialogs["GALLYWIXKETTLES_BUY_ANUBIS"] = {
  text = "Buy %s for %s?",
  button1 = "Buy",
  button2 = "Cancel",
  OnAccept = function(dialog, mode) UI:OnSpinClicked(false, true, mode or dialog.data) end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function showStrip(f, on)
  f.strip.info:SetShown(not on)
  for c = 1, COLS do f.meters[c]:SetShown(on and true or false) end
end

function UI:AnubisStartReels()
  local f = self.anubis
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("")
  f.spinning = true
  f.big:Hide()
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
      if x < 0.03 then return SCAT elseif x < 0.05 then return RED elseif x < 0.07 then return BLUE end
      if f.fs and x < 0.1 then return random() < 0.5 and SKULL or GREEN end
      return randomSym()
    end,
  }
  H.SpinStart(f, f.reelOpts)
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = nil
  FX.Sound("whoosh")
end

function UI:AnubisAbort()
  local f = self.anubis
  if not f then return end
  f.spinning = false
  f.big:Hide()
  f.eye:SetAlpha(0)
  for c = 1, COLS do
    f.meters[c].glow:SetAlpha(0)
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      setSym(cell, randomSym())
      setOff(cell, 0)
    end
  end
  if not f.fs then showStrip(f, false) end
end

function UI:AnubisFrame(dt)
  local f = self.anubis
  if not f or not f.stage:IsShown() then return end
  if f.reelOpts then H.SpinFrame(f, dt, f.reelOpts) end
  local t = FX.time or 0
  for c = 1, COLS do
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      if cell.fire:IsShown() then
        local orb = cell.sym == RED or cell.sym == BLUE
        cell.fire:SetAlpha((orb and 0.6 or 0.5) + 0.25 * sin(t * (orb and 5 or 7) + c + r))
        if orb then cell.icon:SetRotation(sin(t * 1.5 + c) * 0.12) end
      end
      if cell.ice:IsShown() then cell.ice:SetAlpha(0.45 + 0.2 * sin(t * 3 + r)) end
      if cell.glow:IsShown() then cell.glow:SetAlpha(0.55 + 0.45 * sin(t * 8)) end
      H.WinHop(cell, t)
    end
    local m = f.meters[c]
    if m:IsShown() and m.awake then m.glow:SetAlpha(0.25 + 0.15 * sin(t * 4 + c)) end
  end
  if f.big:IsShown() then f.big.glow:SetAlpha(0.6 + 0.3 * sin(t * 9)) end
  if f.eye:GetAlpha() > 0 then f.eye:SetRotation(-t * 0.5) end
  f.windowGlow:SetAlpha(0.4 + 0.12 * sin(t * 2.2))
end

---------------------------------------------------------------------------
-- Playback
---------------------------------------------------------------------------

local function describe(wins, bet)
  local parts, list = {}, {}
  for i = 1, #wins do list[i] = wins[i] end
  table.sort(list, function(a, b) return a.x > b.x end)
  for i = 1, min(2, #list) do
    local w = list[i]
    parts[#parts + 1] = ("%d x %s%s - %s"):format(w.n, G.Symbols[w.sym].name, w.mult > 1 and (" |cffff8060x" .. w.mult .. "|r") or "", money(w.x, bet))
  end
  while #parts > 1 and #table.concat(parts, "   ") > 64 do parts[#parts] = nil end -- one line only
  if #list > #parts then parts[#parts + 1] = ("+%d more"):format(#list - #parts) end
  return table.concat(parts, "   ")
end

function UI:PlayAnubis(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local f = self.anubis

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
  f.eye:SetAlpha(0)
  showStrip(f, false)
  local M = G.MODES[res.mode or "base"] or G.MODES.base
  self.tierBase = nil
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end
  if not f.spinning then self:AnubisStartReels() end

  local running = 0
  local function addRunning(x, dur)
    local from = running
    running = running + x
    FX.CountUp(self.winLED.value, G.Payout(from, bet), G.Payout(running, bet), (dur or 0.4) * pace(), ns.Money, nil, false)
  end

  local steps = res.steps
  local i = 0
  local nextStep
  local grid, om
  local inFs = false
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

  local function markScatters()
    for c = 1, COLS do
      for r = 1, ROWS do
        if grid[c][r] == SCAT then
          local ce = cell(c, r)
          ce.glow:SetVertexColor(SAND[1], SAND[2], SAND[3])
          ce.glow:Show()
          FX.Pop(ce.holder, 1.5, 1, 0.45, Ease.outElastic)
          local x, y = FX.Pos(ce)
          FX.Sparkles(x, y, 12, 50, SAND[1], SAND[2], SAND[3])
        end
      end
    end
  end

  local function eyeOpen(dur)
    FX.Tween(dur, function(t) f.eye:SetAlpha(0.6 * sin(t * math.pi)) end, function() f.eye:SetAlpha(0) end)
  end

  ---------------------------------------------------------------- the drop
  local function drop(st, after)
    grid, om = st.grid, st.om
    local elapsed = GetTime() - (self.spinStarted or GetTime())
    local first = max(0.1, 0.45 - elapsed)
    local scats = 0
    local function dropCol(c)
      H.SpinLand(f, c)
      for r = 1, ROWS do
        local ce = cell(c, r)
        setSym(ce, grid[c][r], om[c][r])
        setOff(ce, GH + FC)
      end
      f.colGlow[c]:Hide()
      if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
      local landed = 0
      for r = ROWS, 1, -1 do
        local ce = cell(c, r)
        local from = GH + FC + (ROWS - r) * 8
        FX.Tween(0.3 * pace(), function(t) setOff(ce, from * (1 - t)) end, function()
          landed = landed + 1
          if landed < ROWS then return end
          if token ~= UI.playToken then return end
          FX.Sound("reel_stop")
          H.LandPuff(cell(c, ROWS))
          local here, orb = 0, false
          for rr = 1, ROWS do
            local cc = cell(c, rr)
            local x, y = FX.Pos(cc)
            local sy = grid[c][rr]
            if sy == SCAT then
              here = here + 1
              FX.Sparkles(x, y, 10, 50, SAND[1], SAND[2], SAND[3])
              FX.Pop(cc.holder, 1.4, 1, 0.35)
            elseif sy == RED or sy == BLUE then
              orb = true
              local col = sy == RED and REDC or BLUEC
              FX.Sparkles(x, y, 10, 50, col[1], col[2], col[3])
              FX.Pop(cc.holder, 1.45, 1, 0.4, Ease.outElastic)
            elseif sy == GREEN then
              FX.Sparkles(x, y, 10, 50, GREENC[1], GREENC[2], GREENC[3])
              FX.Pop(cc.holder, 1.4, 1, 0.35)
            elseif sy == SKULL then
              FX.Pop(cc.holder, 1.35, 1, 0.3)
            end
          end
          if orb then FX.Sound("gem_lock") end
          if here > 0 then
            scats = scats + here
            FX.Sound("scatter" .. min(3, scats))
          end
          if c == COLS then
            f.spinning = false
            after()
          elseif not inFs and scats >= 2 and scats <= 3 then
            -- anticipation: one more idol starts (or upgrades) a feature
            local nc = c + 1
            local cg = f.colGlow[nc]
            cg:Show()
            FX.Tween(0.9, function(t) cg:SetAlpha(0.45 + 0.4 * sin(t * 24)) end)
            self.antSound = FX.Sound("anticipation")
            self.status:SetText(scats == 2 and "|cffffd27aOne more Qiraji Idol...|r" or "|cffff9a40A fourth idol brings Judgment...|r")
            W(0.9, function() dropCol(nc) end)
          else
            W(0.06, function() dropCol(c + 1) end)
          end
        end, Ease.outBack)
      end
    end
    W(first, function() dropCol(1) end)
  end

  ---------------------------------------------------------------- cascades
  local function cascade(st, after)
    local list = {}
    list[#list + 1] = function(go)
      local hit, orbHit = {}, false
      for k = 1, #st.wins do
        for _, p in ipairs(st.wins[k].cells) do hit[p[1] * 10 + p[2]] = true end
        if #st.wins[k].orbs > 0 then orbHit = true end
      end
      for c = 1, COLS do
        for r = 1, ROWS do
          local ce = cell(c, r)
          if hit[c * 10 + r] then
            local sy = grid[c][r]
            local col = sy == RED and REDC or sy == BLUE and BLUEC or SAND
            ce.glow:SetVertexColor(col[1], col[2], col[3])
            ce.glow:Show()
            FX.Pop(ce.holder, (sy == RED or sy == BLUE) and 1.4 or 1.18, 1, 0.3)
          elseif grid[c][r] ~= SCAT then
            ce.dim:Show()
          end
        end
      end
      self.status:SetText(describe(st.wins, bet))
      FX.Sound(st.win >= 5 and "win_big" or "win_small")
      if orbHit then FX.Sfx("anubis", "orb") end
      self.lightMode = "win"
      addRunning(st.win, 0.5)
      -- in the Underworld the cluster pours into the column multipliers
      if inFs and st.meters then
        for c = 1, COLS do
          local m = f.meters[c]
          if st.meters[c] ~= m.val then
            FX.Pop(m, 1.3, 1, 0.25)
          end
        end
        setMeters(f, st.meters, f.fs and f.fs.active)
      end
      W(st.win >= 5 and 0.9 or 0.65, go)
    end
    -- the orbs grow (and the spent ones crumble)
    if #st.orbs > 0 then
      list[#list + 1] = function(go)
        for _, o in ipairs(st.orbs) do
          local ce = cell(o[1], o[2])
          local sy = grid[o[1]][o[2]]
          ce.value:SetText(orbText(sy, o[3]))
          FX.Pop(ce.holder, 1.5, 1, 0.35, Ease.outElastic)
          local x, y = FX.Pos(ce)
          local col = sy == RED and REDC or BLUEC
          FX.Shockwave(x, y, 70, col[1], col[2], col[3])
          if o[4] then
            ce.tag:SetText("|cffaaaaaaSPENT|r")
          end
        end
        FX.Sound("gem_lock")
        W(0.45, go)
      end
    end
    list[#list + 1] = function(go)
      for _, p in ipairs(st.removed) do
        local ce = cell(p[1], p[2])
        ce.glow:Hide()
        ce.dim:Hide()
        local x, y = FX.Pos(ce)
        FX.Sparkles(x, y, 3, 30, SAND[1], SAND[2], SAND[3])
        ce.fade = FX.Tween(0.22, function(t) ce.holder:SetScale(1 + 0.3 * t) ce.holder:SetAlpha(1 - t) end)
      end
      for _, p in ipairs(st.spent or {}) do
        local ce = cell(p[1], p[2])
        local x, y = FX.Pos(ce)
        FX.Sparkles(x, y, 14, 46, 0.8, 0.7, 0.5)
        ce.fade = FX.Tween(0.35, function(t) ce.holder:SetScale(1 - 0.5 * t) ce.holder:SetAlpha(1 - t) end)
      end
      clearMarks()
      FX.Sound("chomp")
      W(0.32, go)
    end
    list[#list + 1] = function(go)
      local removed = {}
      for _, p in ipairs(st.removed) do removed[p[1] * 10 + p[2]] = true end
      for _, p in ipairs(st.spent or {}) do removed[p[1] * 10 + p[2]] = true end
      local g2, o2 = st.grid, st.om
      for c = 1, COLS do
        local src = {}
        for r = ROWS, 1, -1 do if not removed[c * 10 + r] then src[#src + 1] = r end end
        local d = ROWS
        for k = 1, #src do
          local ce = cell(c, d)
          setSym(ce, g2[c][d], o2[c][d])
          local off = (d - src[k]) * STEP
          if off > 0 then
            FX.Tween(0.28 * pace(), function(t) setOff(ce, off * (1 - t)) end, nil, Ease.inQuad)
          else
            setOff(ce, 0)
          end
          d = d - 1
        end
        local nf = d
        for r = 1, nf do
          local ce = cell(c, r)
          setSym(ce, g2[c][r], o2[c][r])
          local off = nf * STEP + 16
          FX.Tween(0.32 * pace(), function(t) setOff(ce, off * (1 - t)) end, nil, Ease.outBack)
        end
      end
      grid, om = g2, o2
      FX.Sound("cascade")
      W(0.4, go)
    end
    chain(list, after)
  end

  ---------------------------------------------------------------- the Underworld's end of spin
  local function under(st, after)
    local list = {}
    if #st.skulls > 0 then
      list[#list + 1] = function(go)
        for k, sk in ipairs(st.skulls) do
          W((k - 1) * 0.25, function()
            local ce = cell(sk[1], sk[2])
            ce.value:SetText(colorText(GOLD, "x" .. sk[3]))
            FX.Pop(ce.holder, 1.6, 1, 0.4, Ease.outElastic)
            local m = f.meters[sk[1]]
            self:FlyCoin(ce, m, 0, function()
              FX.Pop(m, 1.5, 1, 0.3, Ease.outElastic)
              local x, y = FX.Pos(m)
              FX.Shockwave(x, y, 60, GOLD[1], GOLD[2], GOLD[3])
            end, GOLD)
            FX.Sound("slam")
          end)
        end
        self.status:SetText("|cffffd34aANUBISATH SKULLS|r multiply their columns")
        W(#st.skulls * 0.25 + 0.6, function()
          setMeters(f, st.meters, f.fs.active)
          go()
        end)
      end
    end
    if #st.greens > 0 then
      list[#list + 1] = function(go)
        for _, gr in ipairs(st.greens) do
          local ce = cell(gr[1], gr[2])
          FX.Pop(ce.holder, 1.6, 1, 0.4, Ease.outElastic)
          local m = f.meters[gr[1]]
          m.awake = true
          local x, y = FX.Pos(m)
          FX.Shockwave(x, y, 90, GREENC[1], GREENC[2], GREENC[3])
          FX.Sparkles(x, y, 16, 60, GREENC[1], GREENC[2], GREENC[3])
        end
        f.fs.active = st.active
        setMeters(f, st.meters, st.active)
        FX.Sound("freespins")
        FX.Sfx("anubis", "orb")
        self.status:SetText(("|cff70ff70GREEN ORB!|r a column wakes  |cffffffff+%d SPINS|r"):format(st.add))
        W(1.0, go)
      end
    end
    if st.before > 0 and st.mult > 1 then
      list[#list + 1] = function(go)
        local big = f.big
        big.text:SetText(colorText(VOID, "x" .. fmtM(st.mult):gsub("x$", "")))
        big:SetAlpha(0)
        big:Show()
        FX.Fade(big, 0, 1, 0.15)
        FX.Pop(big, 1.5, 1, 0.3, Ease.outElastic)
        eyeOpen(1.2)
        for c = 1, COLS do
          if st.active[c] then
            local m = f.meters[c]
            self:FlyCoin(m, big, (c - 1) * 0.08 * pace(), nil, VOID)
          end
        end
        FX.Sound("feature")
        W(0.9, function()
          big.text:SetText(colorText(GOLD, money(st.win, bet)))
          FX.Pop(big, 1.35, 1, 0.3)
          FX.Sound("collect")
          if st.win >= 50 then FX.Shake(self.content, 5, 0.35) FX.Voice("anubis", "bigwin") end
          self.status:SetText(("%s |cffc080ffx%s|r = |cffffd34a%s|r"):format(money(st.before, bet), fmtM(st.mult):gsub("x$", ""), money(st.win, bet)))
          addRunning(st.win - st.before, 0.7)
          W(1.0, function() FX.Fade(big, 1, 0, 0.2, function() big:Hide() end) go() end)
        end)
      end
    end
    chain(list, after)
  end

  ---------------------------------------------------------------- Judgment
  local function judgment(st, after)
    local list = {}
    local meters = { 0, 0, 0, 0, 0 }
    local all = { true, true, true, true, true }
    local bonusStart = running
    f.fs = { judgment = true, left = G.RESPINS, won = 0 }
    list[#list + 1] = function(go)
      inFs = true
      self.featureHit = true
      self.lightMode = "feature"
      clearMarks()
      self:Tint(1.1, 0.9, 0.75, { 1, 0.6, 0.25 })
      FX.Sound("feature")
      FX.Voice("anubis", "judgment", true)
      FX.Shake(self.content, 7, 0.5)
      eyeOpen(2.6)
      self:ShowOverlay("JUDGMENT", ("|cffffffff%d RESPINS|r"):format(G.RESPINS), { 1, 0.6, 0.25 },
        "skulls add, Anubisath Skulls multiply, ice banks, crushers keep it all")
      self:RefreshAnubis(S())
      W(2.6, function()
        self:HideOverlay()
        -- the reels empty out
        for c = 1, COLS do
          for r = 1, ROWS do
            local ce = cell(c, r)
            FX.Fade(ce.holder, 1, 0, 0.25, function() setJudge(ce, nil) ce.holder:SetAlpha(1) end)
          end
        end
        showStrip(f, true)
        for c = 1, COLS do f.meters[c].awake = false f.meters[c].glow:SetAlpha(0) end
        setMeters(f, meters, all)
        W(0.5, go)
      end)
    end
    local held = {}
    local prevLeft = G.RESPINS
    for _, sp in ipairs(st.spins) do
      list[#list + 1] = function(go)
        f.fs.left = sp.left
        -- whatever didn't hold is gone (skulls already fed their column)
        for c = 1, COLS do
          for r = 1, ROWS do
            if not held[c * 10 + r] then
              local ce = cell(c, r)
              if ce.judge then FX.Fade(ce.holder, 1, 0, 0.18, function() setJudge(ce, nil) ce.holder:SetAlpha(1) end) end
            end
          end
        end
        f.fs.left = max(0, prevLeft - 1)
        prevLeft = sp.left
        self.status:SetText(sp.landed > 0 and "" or "|cffaaaaaa...|r")
        FX.Sound(sp.landed > 0 and "reel_stop" or "click")
        self:RefreshAnubis(S())
        local acts = sp.cells
        if #acts == 0 then W(0.55, go) return end
        local k = 0
        local function act()
          if token ~= UI.playToken then return end
          k = k + 1
          local e = acts[k]
          if not e then
            -- the respins reset
            f.fs.left = sp.left
            self:RefreshAnubis(S())
            W(0.3, go)
            return
          end
          local c, r, kind, val = e[1], e[2], e[3], e[4]
          local ce = cell(c, r)
          local x, y = FX.Pos(ce)
          local col = JCOL[kind]
          if kind == "skull" or kind == "eskull" or kind == "anubis" or kind == "eanubis" then
            setJudge(ce, kind, val)
            FX.Pop(ce.holder, 1.5, 1, 0.35, Ease.outElastic)
            FX.Sparkles(x, y, 10, 44, col[1], col[2], col[3])
            local epic = kind == "eskull" or kind == "eanubis"
            for cc = 1, COLS do
              if epic or cc == c then
                if kind == "skull" or kind == "eskull" then meters[cc] = meters[cc] + val else meters[cc] = meters[cc] * val end
                meters[cc] = min(meters[cc], G.MAX_WIN_X)
                local m = f.meters[cc]
                self:FlyCoin(ce, m, epic and (cc - 1) * 0.05 * pace() or 0, function() FX.Pop(m, 1.35, 1, 0.25) end, col)
              end
            end
            if epic then eyeOpen(0.8) FX.Shockwave(x, y, 160, VOID[1], VOID[2], VOID[3]) end
            FX.Sound((kind == "anubis" or kind == "eanubis") and "slam" or "coin")
            W(0.32, function() setMeters(f, meters, all) end)
            W(epic and 0.75 or 0.42, act)
          elseif kind == "ice" then
            setJudge(ce, "ice", val)
            meters[c] = 0
            held[c * 10 + r] = true
            FX.Pop(ce.holder, 1.5, 1, 0.35, Ease.outBack)
            FX.Shockwave(x, y, 80, FROST[1], FROST[2], FROST[3])
            FX.Sfx("anubis", "ice")
            local m = f.meters[c]
            self:FlyCoin(m, ce, 0, nil, FROST)
            setMeters(f, meters, all)
            self.status:SetText(("|cff9ad8ffICE BLOCK|r banks %s"):format(money(val, bet)))
            W(0.6, act)
          else -- crusher
            setJudge(ce, "crusher", 0)
            held[c * 10 + r] = true
            FX.Pop(ce.holder, 1.6, 1, 0.4, Ease.outElastic)
            FX.Shake(self.content, 5, 0.3)
            FX.Sound("slam")
            local n2 = 0
            for rr = 1, ROWS do
              local ic = cell(c, rr)
              if ic.judge == "ice" then
                n2 = n2 + 1
                held[c * 10 + rr] = nil
                self:FlyCoin(ic, ce, n2 * 0.08 * pace(), function()
                  FX.Fade(ic.holder, 1, 0, 0.15, function() setJudge(ic, nil) ic.holder:SetAlpha(1) end)
                  FX.Sound("coin")
                end, FROST)
              end
            end
            W(n2 * 0.08 + 0.45, function()
              setJudge(ce, "crusher", val)
              FX.Pop(ce.holder, 1.4, 1, 0.3)
              FX.Shockwave(x, y, 120, col[1], col[2], col[3])
              self.status:SetText(("|cffff9a40OBSIDIAN CRUSHER|r keeps %s"):format(money(val, bet)))
              W(0.45, act)
            end)
          end
        end
        act()
      end
    end
    -- everything on the screen pays
    list[#list + 1] = function(go)
      local big = f.big
      big.text:SetText("")
      big:SetAlpha(0)
      big:Show()
      FX.Fade(big, 0, 1, 0.2)
      local k = 0
      for c = 1, COLS do
        if meters[c] > 0 then
          k = k + 1
          self:FlyCoin(f.meters[c], big, k * 0.1 * pace(), function() FX.Sound("coin") end, GOLD)
        end
        for r = 1, ROWS do
          local ce = cell(c, r)
          if ce.judge == "ice" or ce.judge == "crusher" then
            k = k + 1
            self:FlyCoin(ce, big, k * 0.1 * pace(), function() FX.Sound("coin") end, JCOL[ce.judge])
          end
        end
      end
      W(k * 0.1 + 0.5, function()
        local x, y = FX.Pos(big)
        FX.Shockwave(x, y, 240, GOLD[1], GOLD[2], GOLD[3])
        FX.CoinBurst(x, y, min(40, 8 + floor(st.pay / 4)), st.pay >= 100 and 1.4 or 1)
        FX.Sound("collect")
        big.text:SetText(colorText(GOLD, money(st.pay, bet)))
        FX.Pop(big, 1.4, 1, 0.3)
        addRunning(st.pay, 1.0)
        f.fs.won = running - bonusStart
        self:RefreshAnubis(S())
        if st.pay >= 100 then FX.Voice("anubis", "bigwin") FX.Shake(self.content, 7, 0.45) end
        W(1.4, function()
          FX.Fade(big, 1, 0, 0.2, function() big:Hide() end)
          self:ShowOverlay("JUDGMENT PAID", "", { 1, 0.6, 0.25 }, "")
          self.coinFountain = 20
          FX.CountUp(self.overlay.sub, 0, G.Payout(st.pay, bet), 1.4 * pace(), ns.Money)
          W(2.8, function()
            self:HideOverlay(function()
              f.fs = nil
              inFs = false
              showStrip(f, false)
              self:Tint(1, 1, 1, nil)
              for c = 1, COLS do for r = 1, ROWS do setSym(cell(c, r), randomSym()) end end
              self:RefreshAnubis(S())
              go()
            end)
          end)
        end)
      end)
    end
    chain(list, after)
  end

  ---------------------------------------------------------------- end of a spin
  local function spinEnd(st)
    local list = {}
    if st.fs then
      f.fs.won = st.total - (f.fs.startTotal or 0)
      f.fs.left = st.left
      self:RefreshAnubis(S())
    elseif st.trigger then
      list[#list + 1] = function(go)
        markScatters()
        FX.Sound("feature")
        self.status:SetText(("|cffffd27a%d QIRAJI IDOLS!|r"):format(st.scats))
        W(1.2, function() clearMarks() go() end)
      end
    end
    chain(list, nextStep)
  end

  ---------------------------------------------------------------- the Underworld
  local function fsStart(st)
    inFs = true
    self.featureHit = true
    self.lightMode = "feature"
    clearMarks()
    f.fs = { n = 0, left = st.spins, won = 0, startTotal = running, active = { false, false, false, false, false } }
    self:Tint(0.9, 0.8, 1.15, VOID)
    FX.Sound("feature")
    W(0.3, function() FX.Voice("anubis", "feature", true) end)
    FX.Shake(self.content, 6, 0.4)
    eyeOpen(3.0)
    showStrip(f, true)
    for c = 1, COLS do f.meters[c].awake = false f.meters[c].glow:SetAlpha(0) end
    setMeters(f, { 0, 0, 0, 0, 0 }, f.fs.active)
    self:ShowOverlay("THE UNDERWORLD", ("|cffffffff%d FREE SPINS|r"):format(st.spins), VOID,
      "clusters fill the columns, Green Orbs wake them")
    self:RefreshAnubis(S())
    W(3.0, function() self:HideOverlay() W(0.3, nextStep) end)
  end

  local function fsSpin(st)
    f.fs.n, f.fs.left = st.n, st.left
    self:RefreshAnubis(S())
    self:AnubisStartReels()
    W(0.45, nextStep)
  end

  local function fsEnd(st)
    FX.Sound("collect")
    W(0.4, function() FX.Voice("anubis", "bigwin") end)
    self:ShowOverlay("THE UNDERWORLD", "", VOID, ("%d spins"):format(st.spins))
    self.coinFountain = 20
    FX.CountUp(self.overlay.sub, 0, G.Payout(st.total, bet), 1.6 * pace(), ns.Money)
    W(3.2, function()
      self:HideOverlay(function()
        f.fs = nil
        inFs = false
        showStrip(f, false)
        for c = 1, COLS do f.meters[c].awake = false f.meters[c].glow:SetAlpha(0) end
        self:Tint(1, 1, 1, nil)
        self:RefreshAnubis(S())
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
    if t == "drop" then
      drop(st, nextStep)
    elseif t == "cascade" then
      cascade(st, nextStep)
    elseif t == "under" then
      under(st, nextStep)
    elseif t == "spin_end" then
      spinEnd(st)
    elseif t == "bought" then
      self.status:SetText(("|cffffd100%s bought|r"):format(st.bonus == 2 and "Judgment" or "The Underworld"))
      if st.bonus == 2 then
        f.spinning = false
        for c = 1, COLS do H.SpinLand(f, c) end
      end
      W(0.6, nextStep)
    elseif t == "fs_start" then
      fsStart(st)
    elseif t == "fs_spin" then
      fsSpin(st)
    elseif t == "fs_end" then
      fsEnd(st)
    elseif t == "judgment" then
      judgment(st, nextStep)
    elseif t == "done" then
      f.spinning = false
      if st.capped then self.status:SetText("|cffffd100MAX WIN - 10,000x|r") end
      self:FinishPlay(st, bet, win, s, balanceBefore, balanceAfter, W)
    else
      nextStep()
    end
  end
  nextStep()
end
