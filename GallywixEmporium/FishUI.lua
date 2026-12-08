-- Old Murk-Eye's Rainbow Catch: the 6x5 cluster grid, drops and super cascades,
-- golden shoals, the Rainbow Pearl reveal (coins, kelp charms, golden kelp, murloc
-- nets), the three free-spin bonuses with the Mrrgl Meter, feature spins, bonus
-- buys, paytable and playback. It sits in the shared cabinet built by UI.lua.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.FishEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local GRID_W, FRAME_W = H.GRID_W, H.FRAME_W
local floor, min, max, sin, cos, pi, random = math.floor, math.min, math.max, math.sin, math.cos, math.pi, math.random

local COLS, ROWS = G.COLS, G.ROWS
local FC, FG = 60, 6
local STEP = FC + FG
local GW, GH = STEP * COLS - FG, STEP * ROWS - FG
local FIN, PEARL = G.FIN, G.PEARL

local SEA = { 0.25, 0.95, 0.85 }
local GOLD = { 1, 0.8, 0.25 }
local KELP = { 0.35, 1, 0.35 }
local RAINBOW = { { 1, 0.3, 0.3 }, { 1, 0.75, 0.2 }, { 0.4, 1, 0.4 }, { 0.3, 0.7, 1 }, { 0.8, 0.4, 1 } }

local I = "Interface\\Icons\\"
local COIN_ICONS = {
  { I .. "INV_Misc_Coin_05", I .. "INV_Misc_Coin_06" },
  { I .. "INV_Misc_Coin_03", I .. "INV_Misc_Coin_04" },
  { I .. "INV_Misc_Coin_01", I .. "INV_Misc_Coin_02" },
  { I .. "INV_Misc_Gem_Diamond_01", I .. "INV_Misc_Gem_Diamond_02" },
}
local KELP_ICON = { I .. "INV_Misc_Herb_Seaweed", I .. "INV_Misc_Herb_07" }
local GOLDKELP_ICON = { I .. "INV_Misc_Herb_GoldClover", I .. "INV_Misc_Herb_10" }
local NET_ICON = { I .. "INV_Fishingnet_01", I .. "INV_Misc_Net_01", I .. "INV_Misc_Bag_10" }

local MODE_BTN = {
  base = { label = "SPIN", color = SEA, tip = "Normal spins: 1x your bet." },
  lure = { label = "LURE", color = { 0.4, 0.9, 1 }, tip = "Lure Spins: 3x your bet per spin. Fin Tokens land far more often, so the bonuses come about 5x as often, and cluster and coin wins are 2.4x bigger." },
  pearl = { label = "PEARL", color = { 0.85, 0.6, 1 }, tip = "Pearl Spins: 50x your bet per spin. A Rainbow Pearl lands on every spin, at least 3 shoals open, and coins are worth 1x or more." },
  epic = { label = "EPIC", color = GOLD, tip = "Epic Pearl Spins: 500x your bet per spin. An Epic Pearl lands on every spin and turns the whole grid golden." },
}
local LEVEL_ROLE = {
  [1] = "the pearl opens as a KELP CHARM too",
  [2] = "the pearl opens as a MURLOC NET too",
  [3] = "the pearl opens as GOLDEN KELP too",
  [4] = "a pearl lands on EVERY spin",
}

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end

function UI:FishMode()
  local m = ns.db and ns.db.fishMode
  if m and G.MODES[m] and not G.MODES[m].buy then return m end
  return "base"
end

---------------------------------------------------------------------------
-- Cells
---------------------------------------------------------------------------

local function newFishCell(parent, c, r)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(FC, FC)
  f:SetPoint("TOPLEFT", (c - 1) * STEP, -(r - 1) * STEP)
  f.shoal = tex(f, "BACKGROUND", "shoal")
  f.shoal:SetPoint("TOPLEFT", -2, 2)
  f.shoal:SetPoint("BOTTOMRIGHT", 2, -2)
  f.shoal:Hide()
  local h = CreateFrame("Frame", nil, f)
  h:SetSize(FC, FC)
  h:SetPoint("CENTER")
  f.holder = h
  f.glow = tex(h, "BACKGROUND", "tileglow", "ADD", 1)
  f.glow:SetPoint("CENTER")
  f.glow:SetSize(FC + 22, FC + 22)
  f.glow:Hide()
  f.plate = tex(h, "BORDER", "tile_fish")
  f.plate:SetAllPoints()
  f.icon = tex(h, "ARTWORK")
  f.icon:SetPoint("TOPLEFT", 6, -6)
  f.icon:SetPoint("BOTTOMRIGHT", -6, 6)
  f.fire = tex(h, "ARTWORK", "glow", "ADD", 2)
  f.fire:SetPoint("CENTER")
  f.fire:SetSize(FC + 16, FC + 16)
  f.fire:Hide()
  f.dim = tex(h, "OVERLAY", nil, nil, 5)
  f.dim:SetColorTexture(0, 0, 0, 0.62)
  f.dim:SetPoint("TOPLEFT", 2, -2)
  f.dim:SetPoint("BOTTOMRIGHT", -2, 2)
  f.dim:Hide()
  f.value = text(h, MORPH, 13, "THICKOUTLINE")
  f.value:SetPoint("CENTER", 0, -1)
  f.label = text(h, FRIZ, 8, "OUTLINE")
  f.label:SetPoint("BOTTOM", 0, 3)
  f.c, f.r = c, r
  return f
end

local function setOff(cell, dy)
  cell.holder:ClearAllPoints()
  cell.holder:SetPoint("CENTER", cell, "CENTER", 0, dy)
end

local function resetLook(cell)
  cell.glow:Hide()
  cell.dim:Hide()
  cell.fire:Hide()
  cell.holder:SetScale(1)
  cell.holder:SetAlpha(1)
  cell.plate:SetVertexColor(1, 1, 1)
  cell.plate:SetTexture(FX.Tex("tile_fish"))
  cell.icon:SetVertexColor(1, 1, 1)
  cell.icon:SetDesaturated(false)
  cell.icon:SetAlpha(1)
  cell.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  cell.value:SetText("")
  cell.label:SetText("")
  cell.item = nil
end

-- A symbol on the grid. epic: the pearl is an Epic Pearl.
local function setSym(cell, sym, epic)
  -- a pop-out fade still running (turbo) must not hide the new symbol
  if cell.fade then FX.Cancel(cell.fade) cell.fade = nil end
  resetLook(cell)
  cell.sym = sym
  if sym == PEARL then
    cell.icon:SetTexture(FX.Tex("pearl"))
    cell.icon:SetTexCoord(0, 1, 0, 1)
    cell.plate:SetVertexColor(1, 0.9, 1)
    cell.fire:SetVertexColor(epic and GOLD[1] or 1, epic and GOLD[2] or 0.85, epic and GOLD[3] or 1)
    cell.fire:Show()
    cell.label:SetText(epic and "|cffffd100EPIC|r" or "|cfff0c0ffPEARL|r")
  elseif sym == FIN then
    cell.icon:SetTexture(FX.Icon(G.Symbols[FIN].icons))
    cell.plate:SetVertexColor(1, 0.85, 0.45)
    cell.fire:SetVertexColor(1, 0.75, 0.2)
    cell.fire:Show()
    cell.label:SetText("|cffffd100FIN|r")
  elseif sym and G.Symbols[sym] then
    cell.icon:SetTexture(FX.Icon(G.Symbols[sym].icons))
    if sym <= 5 then cell.plate:SetVertexColor(0.85, 1, 0.95) end
  else
    cell.icon:SetTexture(nil)
  end
end

-- An opened golden shoal.
local function setItem(cell, it, bet)
  resetLook(cell)
  cell.item = it
  cell.plate:SetTexture(FX.Tex("shoal"))
  if it.kind == "coin" then
    local col = G.COINS[it.tier].color
    cell.icon:SetTexture(FX.Icon(COIN_ICONS[it.tier]))
    cell.icon:SetAlpha(0.55)
    cell.plate:SetVertexColor(col[1], col[2], col[3])
    cell.value:SetText(compact(G.Payout(it.x, bet)))
  elseif it.kind == "kelp" then
    cell.icon:SetTexture(FX.Icon(KELP_ICON))
    cell.icon:SetAlpha(0.6)
    cell.plate:SetVertexColor(0.5, 1, 0.5)
    cell.fire:SetVertexColor(KELP[1], KELP[2], KELP[3])
    cell.fire:Show()
    cell.value:SetText(colorText(KELP, "x" .. it.m))
    cell.label:SetText("|cff80ff80KELP|r")
  elseif it.kind == "gold" then
    cell.icon:SetTexture(FX.Icon(GOLDKELP_ICON))
    cell.icon:SetAlpha(0.6)
    cell.plate:SetVertexColor(1, 0.85, 0.3)
    cell.fire:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
    cell.fire:Show()
    cell.value:SetText(colorText(GOLD, "x" .. it.m))
    cell.label:SetText("|cffffd100GOLD KELP|r")
  elseif it.kind == "net" then
    cell.icon:SetTexture(FX.Icon(NET_ICON))
    cell.plate:SetVertexColor(0.6, 0.9, 1)
    cell.label:SetText("|cff9fe8ffNET|r")
  end
  if it.pearl then cell.label:SetText("|cfff0c0ffPEARL|r") end
end

local function randomSym(fs)
  local w = fs and G.Tune.fsw or G.Tune.w
  local total = 0
  for i = 1, 10 do total = total + w[i] end
  local x = random() * total
  for i = 1, 10 do
    x = x - w[i]
    if x < 0 then return i end
  end
  return 10
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

function UI:BuildFish(parent)
  local f = { cells = {}, golden = {}, colGlow = {} }
  self.fish = f
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  f.stage = stage

  -- header: spin mode / spin cost or bonus meter / bonus buys
  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(GRID_W + 40, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.3, 0.75, 0.7)
  hd.modes = {}
  local x = 4
  for _, key in ipairs({ "base", "lure", "pearl", "epic" }) do
    local M = MODE_BTN[key]
    local btn = skinButton(hd, M.label, 46, 20, function() UI:SetFishMode(key) end, { 0.08, 0.32, 0.32 })
    btn:SetPoint("LEFT", x, 0)
    btn:SetScript("OnEnter", function(bt)
      GameTooltip:SetOwner(bt, "ANCHOR_TOP")
      GameTooltip:AddLine(G.MODES[key].name .. (" - %dx bet per spin"):format(G.MODES[key].cost), M.color[1], M.color[2], M.color[3])
      GameTooltip:AddLine(M.tip, 1, 1, 1, true)
      GameTooltip:AddLine(("Now: %s per spin."):format(ns.Money(G.BuyCost(key) * UI:CurrentBet())), 0.7, 0.7, 0.7, true)
      GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hd.modes[key] = btn
    x = x + 48
  end
  hd.mid = text(hd, MORPH, 12, "OUTLINE")
  hd.mid:SetPoint("LEFT", 200, 0)
  hd.mid:SetPoint("RIGHT", -142, 0)
  hd.buys = {}
  local bx = -4
  for _, key in ipairs({ "tide", "shallows" }) do
    local M = G.MODES[key]
    local btn = skinButton(hd, ("BUY %dx"):format(M.cost), key == "tide" and 70 or 64, 20, function() UI:AskBuyFish(key) end,
      key == "tide" and { 0.5, 0.38, 0.06 } or { 0.1, 0.4, 0.45 })
    btn:SetPoint("RIGHT", bx, 0)
    btn:SetScript("OnEnter", function(bt)
      GameTooltip:SetOwner(bt, "ANCHOR_TOP")
      GameTooltip:AddLine(M.name, key == "tide" and 1 or 0.4, key == "tide" and 0.82 or 1, key == "tide" and 0.3 or 0.9)
      GameTooltip:AddLine((key == "tide"
        and "10 free spins. Golden shoals stay for the whole bonus and open on every pearl; coins are worth 1x or more."
        or "10 free spins. Golden shoals stay until a pearl opens them."), 1, 1, 1, true)
      GameTooltip:AddLine(("%dx your bet: %s."):format(M.cost, ns.Money(M.cost * UI:CurrentBet())), 0.7, 0.7, 0.7, true)
      GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hd.buys[key] = btn
    bx = bx - (key == "tide" and 72 or 66)
  end
  -- bonus info: name, spins, the Mrrgl Meter
  local bi = CreateFrame("Frame", nil, hd)
  bi:SetAllPoints()
  bi:Hide()
  bi.name = text(bi, MORPH, 12, "OUTLINE")
  bi.name:SetPoint("LEFT", 8, 0)
  bi.spins = text(bi, MORPH, 12, "OUTLINE")
  bi.spins:SetPoint("CENTER", -30, 0)
  local mb = CreateFrame("Frame", nil, bi)
  mb:SetSize(110, 10)
  mb:SetPoint("RIGHT", -64, 0)
  mb.bg = tex(mb, "BACKGROUND")
  mb.bg:SetColorTexture(0, 0.06, 0.08, 0.9)
  mb.bg:SetAllPoints()
  mb.fill = tex(mb, "ARTWORK")
  mb.fill:SetColorTexture(0.3, 1, 0.85, 1)
  mb.fill:SetPoint("LEFT")
  mb.fill:SetSize(1, 10)
  mb.seg = {}
  for k = 1, G.METER_STEP - 1 do
    local s = tex(mb, "OVERLAY")
    s:SetColorTexture(0, 0, 0, 0.8)
    s:SetSize(1, 10)
    s:SetPoint("LEFT", k * 110 / G.METER_STEP, 0)
  end
  mb.cap = text(mb, FRIZ, 7, "OUTLINE")
  mb.cap:SetPoint("BOTTOM", mb, "TOP", 0, 0)
  mb.cap:SetText("MRRGL METER")
  bi.meter = mb
  bi.pips = {}
  for k = 1, G.METER_MAX do
    local p = tex(bi, "ARTWORK", "bulb")
    p:SetSize(12, 12)
    p:SetPoint("RIGHT", -6 - (G.METER_MAX - k) * 13, 0)
    bi.pips[k] = p
  end
  hd.bonus = bi
  f.header = hd

  -- the grid window
  local win = CreateFrame("Frame", nil, stage)
  win:SetSize(GW + 16, GH + 16)
  win:SetPoint("TOP", 0, -136)
  f.window = win
  local back = tex(win, "BACKGROUND")
  back:SetColorTexture(0.0, 0.05, 0.07, 1)
  back:SetAllPoints()
  local glow = tex(win, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -26, 26)
  glow:SetPoint("BOTTOMRIGHT", 26, -26)
  glow:SetVertexColor(SEA[1], SEA[2], SEA[3])
  glow:SetAlpha(0.5)
  f.windowGlow = glow
  local frame = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetPoint("TOPLEFT", -4, 4)
  frame:SetPoint("BOTTOMRIGHT", 4, -4)
  if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
  frame:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 })
  frame:SetBackdropBorderColor(0.6, 1, 0.9)
  frame:SetFrameLevel(win:GetFrameLevel() + 14)

  local grid = CreateFrame("Frame", nil, win)
  grid:SetSize(GW, GH)
  grid:SetPoint("CENTER")
  grid:SetClipsChildren(true)
  f.grid = grid
  local water = tex(grid, "BACKGROUND", "reelbg")
  water:SetAllPoints()
  water:SetVertexColor(0.2, 0.6, 0.6)
  for c = 1, COLS do
    f.cells[c] = {}
    for r = 1, ROWS do f.cells[c][r] = newFishCell(grid, c, r) end
    local cg = tex(grid, "BACKGROUND", "glow", "ADD", 1)
    cg:SetSize(FC * 2, GH)
    cg:SetPoint("TOP", grid, "TOPLEFT", (c - 1) * STEP + FC / 2, 0)
    cg:SetVertexColor(1, 0.8, 0.25)
    cg:Hide()
    f.colGlow[c] = cg
  end
  local glass = CreateFrame("Frame", nil, win)
  glass:SetAllPoints(grid)
  glass:SetFrameLevel(grid:GetFrameLevel() + 8)
  local gloss = tex(glass, "OVERLAY", "gloss", "ADD", 1)
  gloss:SetAllPoints()
  gloss:SetAlpha(0.6)

  self:BuildFishPaytable(parent)
  for c = 1, COLS do for r = 1, ROWS do setSym(f.cells[c][r], randomSym()) end end
end

function UI:BuildFishPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_fish")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cff60ffe0RAINBOW CATCH PAYTABLE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.08, 0.35, 0.35 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  local head = text(p, FRIZ, 9, "OUTLINE")
  head:SetPoint("TOPRIGHT", -24, -56)
  head:SetText("|cffe0c080SYMBOLS IN THE CLUSTER:|r|cffaaaaaa   5          6          7         8-9      10-11      12+|r")
  p.rows = {}
  local y = -70
  for i, s in ipairs(G.PAYING) do
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(FRAME_W - 70, 18)
    row:SetPoint("TOP", 0, y - (i - 1) * 19)
    row.icon = tex(row, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT", 0, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.icon:SetTexture(FX.Icon(G.Symbols[s].icons))
    row.name = text(row, FRIZ, 9, "OUTLINE")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetText(G.Symbols[s].name)
    row.cols = {}
    for k = 1, 6 do
      local v = text(row, LEDF, 11, "OUTLINE")
      v:SetPoint("RIGHT", -(6 - k) * 44, 0)
      v:SetWidth(44)
      v:SetJustifyH("RIGHT")
      row.cols[k] = v
    end
    row.sym = s
    p.rows[i] = row
  end
  local rules = text(p, FRIZ, 9, "OUTLINE")
  p.rules = rules
  rules:SetPoint("TOP", 0, y - #G.PAYING * 19 - 6)
  rules:SetWidth(FRAME_W - 76)
  rules:SetJustifyH("LEFT")
  rules:SetSpacing(2)
  p.rules = rules
  self:RulesPage(p)
  p:Hide()
  self.fish.paytable = p
end

function UI:ToggleFishPaytable()
  local p = self.fish.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Cluster pays for your current bet of " .. ns.Money(bet))
  for _, row in ipairs(p.rows) do
    local pay = G.Pays[row.sym]
    for k = 1, 6 do row.cols[k]:SetText(compact(pay[k] * G.Tune.payScale * bet)) end
  end
  local function coinRange(tier, scale)
    local v = G.COINS[tier].values
    return compact(v[1][1] * scale * bet) .. "-" .. compact(v[#v][1] * scale * bet)
  end
  local T = G.Tune
  p.rules:SetText(UI.RulesText({
    { "HOW IT PAYS", "60ffe0", {
      "Cluster pays on a 6x5 grid: 5 or more matching symbols touching up, down, left or right.",
      "Every win is a |cff60ffe0SUPER CASCADE|r: every symbol of the winning kind leaves the grid and new ones fall in.",
      "Every winning spot turns into a |cffffd100GOLDEN SHOAL|r.",
    } },
    { "RAINBOW PEARL", "f0c0ff", {
      ("A pearl opens every golden shoal. Coins: copper %s, silver %s, gold %s, sea diamond %s."):format(coinRange(1, T.coinScale), coinRange(2, T.coinScale), coinRange(3, T.coinScale), coinRange(4, T.coinScale)),
      "|cff80ff80KELP CHARMS|r multiply the coins and nets next to them.",
      "|cffffd100GOLDEN KELP|r multiplies everything (x2-x20; multipliers add up).",
      "A |cff9fe8ffMURLOC NET|r collects the coins around it.",
      "A rare |cffffd100EPIC PEARL|r turns the whole grid golden first.",
    } },
    { "FREE SPINS", "60ffe0", {
      "3 / 4 / 5 Fin Tokens start 10 free spins:",
      "3: |cff60ffe0MURKY SHALLOWS|r. Golden shoals stay until a pearl opens them.",
      "4: |cffffd100STICKY TIDE|r. Shoals stay all bonus and open on every pearl; coins are 1x or more.",
      "5: |cffff80ffABYSSAL DEPTHS|r. Sticky Tide with the Mrrgl Meter full.",
    } },
    { "MRRGL METER", "60ffe0", {
      "Every 5 Fin Tokens in a bonus is a level and +5 spins.",
      "Level 1: pearls also open as kelp charms. 2: as nets. 3: as golden kelp. 4: a pearl on every spin.",
    } },
    { "SPIN MODES AND BUYS", "60ffe0", {
      ("Spin modes, above the grid (cost per spin): Lure %dx, Pearl %dx, Epic Pearl %dx."):format(G.BuyCost("lure"), G.BuyCost("pearl"), G.BuyCost("epic")),
      ("Buy: Murky Shallows %dx, Sticky Tide %dx."):format(G.BuyCost("shallows"), G.BuyCost("tide")),
    } },
    UI.RulesNumbers("15,000", "96.1-96.3%", "in every mode"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

function UI:SetFishMode(mode)
  if self.playing or self.awaiting then return end
  if self.auto > 0 then return end
  ns.db.fishMode = mode
  FX.Sound("click")
  self:Refresh()
end

function UI:RefreshFish(s)
  local f = self.fish
  if not f then return end
  local hd = f.header
  local mode = self:FishMode()
  local busy = self.playing or self.awaiting
  local bet = self:CurrentBet()
  for key, btn in pairs(hd.modes) do
    btn.litColor = MODE_BTN[key].color
    btn:SetLit(key == mode)
    btn:SetEnabled(not busy and self.auto == 0 or key == mode)
  end
  local fs = f.fs
  local inBonus = fs ~= nil
  for _, btn in pairs(hd.modes) do btn:SetShown(not inBonus) end
  hd.bonus:SetShown(inBonus)
  if inBonus then
    hd.mid:SetText("")
    for _, btn in pairs(hd.buys) do btn:Hide() end
    local B = G.BONUS[fs.kind]
    local col = fs.kind == "tide" and GOLD or (fs.kind == "depths" and { 1, 0.5, 1 } or SEA)
    hd.bonus.name:SetText(colorText(col, B.name))
    hd.bonus.spins:SetText(("|cffffffffSPIN %d / %d|r"):format(fs.n, fs.n + fs.left))
    local m = hd.bonus.meter
    local full = fs.level >= G.METER_MAX
    m.fill:SetWidth(max(1, (full and 1 or fs.meter / G.METER_STEP) * 110))
    for k = 1, G.METER_MAX do
      local p = hd.bonus.pips[k]
      if k <= fs.level then p:SetVertexColor(0.3, 1, 0.85) else p:SetVertexColor(0.2, 0.25, 0.25) end
    end
    return
  end
  local cost = G.BuyCost(mode)
  hd.mid:SetText(mode == "base" and "|cffaaaaaa15000x max|r"
    or (colorText(MODE_BTN[mode].color, ("%dx"):format(cost)) .. " |cffffffff" .. ns.Money(cost * bet) .. "|r"))
  local ok = s and s.role == "player" and s.seated and s.verified and not s.pending and not busy
    and self.auto == 0 and bet <= ns.GameMaxBet("murlocs", s.maxBet, s.cap)
  for key, btn in pairs(hd.buys) do
    btn:SetEnabled(ok and s.balance >= G.BuyCost(key) * bet and true or false)
    btn:SetShown(not s or s.role == "player")
  end
end

function UI:AskBuyFish(key)
  local s = S()
  if not s or s.role ~= "player" or self.playing then return end
  local bet = self:CurrentBet()
  local dialog = StaticPopup_Show("GALLYWIXKETTLES_BUY_FISH", (G.MODES[key].name:gsub("^Buy ", "")), ns.Money(G.BuyCost(key) * bet))
  if dialog then dialog.data = key end
end

StaticPopupDialogs["GALLYWIXKETTLES_BUY_FISH"] = {
  text = "Buy %s for %s?\n\n10 free spins with the Mrrgl Meter.",
  button1 = "Buy",
  button2 = "Cancel",
  OnAccept = function(self, data) UI:OnSpinClicked(false, true, data) end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

-- The grid empties while the spin is out: every symbol drops away.
function UI:FishStartReels()
  local f = self.fish
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("")
  f.spinning = true
  for c = 1, COLS do
    f.colGlow[c]:Hide()
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      cell.glow:Hide()
      cell.dim:Hide()
    end
  end
  -- the reels spin: every column scrolls until its result lands
  f.reelOpts = f.reelOpts or {
    cells = f.cells, cols = COLS, rows = ROWS, step = STEP, setOff = setOff,
    setSym = function(cell, sym) setSym(cell, sym) end,
    rand = function() return randomSym(f.fs ~= nil) end,
  }
  H.SpinStart(f, f.reelOpts)
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = nil
  FX.Sound("splash")
end

function UI:FishAbort()
  local f = self.fish
  if not f then return end
  f.spinning = false
  for c = 1, COLS do
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      setSym(cell, randomSym())
      setOff(cell, 0)
    end
  end
end

function UI:FishFrame(dt)
  local f = self.fish
  if not f or not f.stage:IsShown() then return end
  if f.reelOpts then H.SpinFrame(f, dt, f.reelOpts) end
  local t = FX.time or 0
  local fl = 0.5 + 0.25 * sin(t * 7)
  for c = 1, COLS do
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      if cell.fire:IsShown() then
        if cell.sym == PEARL and not cell.item then
          local k = (t * 0.6 + c * 0.1) % 1
          local i = floor(k * #RAINBOW) + 1
          local a, b = RAINBOW[i], RAINBOW[i % #RAINBOW + 1]
          local u = k * #RAINBOW % 1
          cell.fire:SetVertexColor(a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u, a[3] + (b[3] - a[3]) * u)
        end
        cell.fire:SetAlpha(fl)
      end
      if cell.glow:IsShown() then cell.glow:SetAlpha(0.55 + 0.45 * sin(t * 8)) end
      H.WinHop(cell, t)
      if cell.shoal:IsShown() then cell.shoal:SetAlpha(0.8 + 0.2 * sin(t * 3 + c + r)) end
    end
  end
  if f.spinning then
    f.bubbleAcc = (f.bubbleAcc or 0) + dt * 14
    while f.bubbleAcc >= 1 do
      f.bubbleAcc = f.bubbleAcc - 1
      local x0, y0 = FX.Pos(f.grid)
      FX.Emit({ tex = "bubble", blend = "BLEND", x = x0 + (random() - 0.5) * GW, y = y0 - GH / 2 + 6, vx = (random() - 0.5) * 20,
        vy = 90 + random() * 80, life = 2.2, size = 5 + random() * 8, a = 0.8, a2 = 0, r = 0.8, g = 1, b = 1 })
    end
  end
  f.windowGlow:SetAlpha(0.42 + 0.12 * sin(t * 2.2))
end

---------------------------------------------------------------------------
-- Playback
---------------------------------------------------------------------------

local function describe(clusters, bet)
  local parts = {}
  table.sort(clusters, function(a, b) return a.x > b.x end)
  for i = 1, min(3, #clusters) do
    local cl = clusters[i]
    parts[#parts + 1] = ("%d x %s - %s"):format(cl.n, G.Symbols[cl.sym].name, compact(G.Payout(cl.x, bet)))
  end
  while #parts > 1 and #table.concat(parts, "   ") > 64 do parts[#parts] = nil end -- one line only
  if #clusters > #parts then parts[#parts + 1] = ("+%d more"):format(#clusters - #parts) end
  return table.concat(parts, "   ")
end

local lastGurgle = 0
local function gurgle()
  local now = GetTime()
  if now - lastGurgle > 2.5 then
    lastGurgle = now
    FX.Voice("murlocs", "gurgle")
  end
end

function UI:PlayFish(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local f = self.fish

  self.awaiting = false
  self.playing = true
  self.bet = bet
  self.featureHit = false
  self.overlay:Hide()
  if self.bigWin then self.bigWin:Hide() end
  self.overlayActive = false
  FX.rate = 1
  f.fs = nil
  local mode = res.mode or "base"
  local M = G.MODES[mode] or G.MODES.base
  self.tierBase = (not M.buy and M.cost > 1) and bet * M.cost or nil
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end
  if not f.spinning then self:FishStartReels() end

  local running = 0
  local function addRunning(x, dur)
    local from = running
    running = running + x
    FX.CountUp(self.winLED.value, G.Payout(from, bet), G.Payout(running, bet), (dur or 0.4) * pace(), ns.Money, nil, false)
  end

  local steps = res.steps
  local i = 0
  local nextStep
  local grid -- what the grid holds now
  local pearl -- { c, r, epic }
  local bonusKind -- nil in the base game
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

  local function showShoal(c, r, on)
    local ce = cell(c, r)
    f.golden[c * 10 + r] = on or nil
    if on then
      if not ce.shoal:IsShown() then
        ce.shoal:Show()
        ce.shoal:SetAlpha(0)
        FX.Fade(ce.shoal, 0, 1, 0.25)
      end
    else
      ce.shoal:Hide()
    end
  end
  local function clearShoals()
    for c = 1, COLS do for r = 1, ROWS do showShoal(c, r, false) end end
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

  ---------------------------------------------------------------- the drop
  local function drop(st, after)
    grid = st.grid
    pearl = st.pearl
    local elapsed = GetTime() - (self.spinStarted or GetTime())
    local first = max(0.1, 0.45 - elapsed)
    local fins = 0
    local function dropCol(c)
      H.SpinLand(f, c)
      local antic = false
      for r = 1, ROWS do
        local ce = cell(c, r)
        local sym = grid[c][r]
        setSym(ce, sym, pearl and pearl.c == c and pearl.r == r and pearl.epic)
        setOff(ce, GH + FC)
      end
      f.colGlow[c]:Hide()
      if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
      local landed = 0
      for r = ROWS, 1, -1 do
        local ce = cell(c, r)
        local from = GH + FC + (ROWS - r) * 10
        FX.Tween(0.32 * pace(), function(t) setOff(ce, from * (1 - t)) end, function()
          landed = landed + 1
          if landed < ROWS then return end
          if token ~= UI.playToken then return end
          FX.Sound("reel_stop")
          H.LandPuff(cell(c, ROWS))
          local here = 0
          for rr = 1, ROWS do
            local cc = cell(c, rr)
            local x, y = FX.Pos(cc)
            if grid[c][rr] == FIN then
              here = here + 1
              FX.Sparkles(x, y, 8, 40, 1, 0.8, 0.25)
              FX.Pop(cc.holder, 1.3, 1, 0.3)
            elseif grid[c][rr] == PEARL then
              FX.Shockwave(x, y, 90, 1, 0.85, 1)
              FX.Sparkles(x, y, 14, 60, 1, 0.8, 1)
              FX.Pop(cc.holder, 1.5, 1, 0.45, Ease.outElastic)
              FX.Sound("freespins")
            end
          end
          if here > 0 then
            fins = fins + here
            FX.Sound("scatter" .. min(3, fins))
          end
          if c == COLS then
            f.spinning = false
            after()
          elseif not bonusKind and fins >= 2 then
            -- anticipation: one more Fin Token starts a bonus
            local nc = c + 1
            local cg = f.colGlow[nc]
            cg:Show()
            FX.Tween(1.0, function(t) cg:SetAlpha(0.45 + 0.4 * sin(t * 24)) end)
            self.antSound = FX.Sound("anticipation")
            self.status:SetText("|cffffd100Mrrgl... one more Fin Token!|r")
            W(1.0, function() dropCol(nc) end)
          else
            W(0.07, function() dropCol(c + 1) end)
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
      local hit = {}
      for k = 1, #st.clusters do
        for _, p in ipairs(st.clusters[k].cells) do hit[p[1] * 10 + p[2]] = true end
      end
      for c = 1, COLS do
        for r = 1, ROWS do
          local ce = cell(c, r)
          if hit[c * 10 + r] then
            ce.glow:SetVertexColor(SEA[1], SEA[2], SEA[3])
            ce.glow:Show()
            FX.Pop(ce.holder, 1.18, 1, 0.3)
          else
            ce.dim:Show()
          end
        end
      end
      self.status:SetText(describe(st.clusters, bet))
      FX.Sound(st.win >= 5 and "win_big" or "win_small")
      self.lightMode = "win"
      addRunning(st.win, 0.5)
      if st.win >= 5 then gurgle() end
      W(st.win >= 5 and 1.0 or 0.7, go)
    end
    list[#list + 1] = function(go)
      -- the winning spots turn golden
      for _, p in ipairs(st.golden) do
        showShoal(p[1], p[2], true)
        local x, y = FX.Pos(cell(p[1], p[2]))
        FX.Sparkles(x, y, 5, 30, 1, 0.82, 0.3)
      end
      if #st.golden > 0 then FX.Sound("coin") end
      -- super cascade: every symbol of the winning kinds pops
      for _, p in ipairs(st.removed) do
        local ce = cell(p[1], p[2])
        ce.glow:Hide()
        ce.dim:Hide()
        ce.fade = FX.Tween(0.25, function(t) ce.holder:SetScale(1 + 0.25 * t) ce.holder:SetAlpha(1 - t) end)
        if random() < 0.3 then
          local x, y = FX.Pos(ce)
          FX.Emit({ tex = "bubble", blend = "BLEND", x = x, y = y, vx = (random() - 0.5) * 30, vy = 60 + random() * 40, life = 1, size = 8 + random() * 6, a = 0.9, a2 = 0, r = 0.8, g = 1, b = 1 })
        end
      end
      clearMarks()
      FX.Sound("bubble")
      W(0.3, go)
    end
    list[#list + 1] = function(go)
      -- gravity: survivors slide down, new symbols fall in from above
      local removed = {}
      for _, p in ipairs(st.removed) do removed[p[1] * 10 + p[2]] = true end
      local g2 = st.grid
      local np = st.pearl
      for c = 1, COLS do
        local src = {}
        for r = ROWS, 1, -1 do if not removed[c * 10 + r] then src[#src + 1] = r end end
        local d = ROWS
        for k = 1, #src do
          local ce = cell(c, d)
          setSym(ce, g2[c][d], np and np.c == c and np.r == d and np.epic)
          local off = (d - src[k]) * STEP
          if off > 0 then
            FX.Tween(0.3 * pace(), function(t) setOff(ce, off * (1 - t)) end, nil, Ease.inQuad)
          else
            setOff(ce, 0)
          end
          d = d - 1
        end
        local nf = d
        for r = 1, nf do
          local ce = cell(c, r)
          setSym(ce, g2[c][r], np and np.c == c and np.r == r and np.epic)
          local off = nf * STEP + 20
          FX.Tween(0.34 * pace(), function(t) setOff(ce, off * (1 - t)) end, nil, Ease.outBack)
        end
      end
      grid = g2
      pearl = np
      FX.Sound("cascade")
      W(0.42, go)
    end
    chain(list, after)
  end

  ---------------------------------------------------------------- the pearl opens the shoals
  local function reveal(st, after)
    local pc = cell(st.pearl.c, st.pearl.r)
    local byId = {}
    local cellOf = {}
    local list = {}
    list[#list + 1] = function(go)
      local x, y = FX.Pos(pc)
      FX.Pop(pc.holder, 1.6, 1, 0.5, Ease.outElastic)
      FX.Shockwave(x, y, 160, 1, 0.85, 1)
      FX.Sparkles(x, y, 24, 90, 1, 0.8, 1)
      FX.Sound("feature")
      self.status:SetText(st.epic and "|cffffd100EPIC PEARL! The whole grid turns golden!|r" or "|cfff0c0ffRAINBOW PEARL! The golden shoals open!|r")
      gurgle()
      if st.epic then
        FX.Shake(self.content, 5, 0.4)
        for c = 1, COLS do
          for r = 1, ROWS do
            W((c - 1) * 0.06 + (r - 1) * 0.02, function()
              showShoal(c, r, true)
              local cx, cy = FX.Pos(cell(c, r))
              FX.Sparkles(cx, cy, 3, 24, 1, 0.82, 0.3)
            end)
          end
        end
        W(0.4, function() FX.Sound("collect") end)
        W(1.1, go)
      else
        for _, it in ipairs(st.items) do if not it.pearl then showShoal(it.c, it.r, true) end end
        W(0.8, go)
      end
    end
    list[#list + 1] = function(go)
      -- open every shoal, one after another
      local n = #st.items
      local gap = n > 16 and 0.04 or 0.08
      for k = 1, n do
        local it = st.items[k]
        W((k - 1) * gap, function()
          local ce = cell(it.c, it.r)
          setItem(ce, it, bet)
          byId[k] = it
          cellOf[k] = ce
          FX.Pop(ce.holder, 1.35, 1, 0.3)
          local x, y = FX.Pos(ce)
          if it.kind == "coin" then
            local col = G.COINS[it.tier].color
            FX.Sparkles(x, y, it.tier * 3, 30, col[1], col[2], col[3])
          else
            FX.Shockwave(x, y, 60, it.kind == "gold" and 1 or 0.4, it.kind == "gold" and 0.85 or 1, it.kind == "net" and 1 or 0.4)
          end
          if k % 2 == 1 or n < 6 then FX.Sound("shoal_open") end
        end)
      end
      W((n - 1) * gap + 0.6, go)
    end
    -- multipliers, then nets
    local mult = {}
    for _, e in ipairs(st.log) do
      if e.type == "kelp" or e.type == "gold" then
        list[#list + 1] = function(go)
          local src = cellOf[e.id]
          local col = e.type == "gold" and GOLD or KELP
          FX.Pop(src.holder, 1.4, 1, 0.35)
          local x, y = FX.Pos(src)
          FX.Shockwave(x, y, e.type == "gold" and 220 or 90, col[1], col[2], col[3])
          FX.Sound(e.type == "gold" and "win_big" or "win_small")
          for k, id in ipairs(e.hit) do
            local dst = cellOf[id]
            self:FlyCoin(src, dst, (k - 1) * 0.03, function()
              mult[id] = (mult[id] or 0) + e.m
              dst.label:SetText(colorText(col, "x" .. mult[id]))
              FX.Pop(dst.holder, 1.25, 1, 0.25)
            end, col)
          end
          W(0.55 + min(#e.hit, 12) * 0.03, go)
        end
      end
    end
    list[#list + 1] = function(go)
      -- multiplied coins show their new value
      local any = false
      for id, m in pairs(mult) do
        local it = byId[id]
        if it and it.kind == "coin" and m > 0 then
          any = true
          local ce = cellOf[id]
          ce.value:SetText(compact(G.Payout(it.x * m, bet)))
          ce.label:SetText("")
          FX.Pop(ce.holder, 1.35, 1, 0.3)
        end
      end
      if any then FX.Sound("coin") end
      W(any and 0.6 or 0, go)
    end
    for _, e in ipairs(st.log) do
      if e.type == "net" then
        list[#list + 1] = function(go)
          local net = cellOf[e.id]
          FX.Pop(net.holder, 1.3, 1, 0.3)
          for k, id in ipairs(e.got) do
            local from = cellOf[id]
            self:FlyCoin(from, net, (k - 1) * 0.06, function()
              from.value:SetText("")
              from.dim:Show()
              FX.Sound("coin")
            end)
          end
          W(0.55 + #e.got * 0.06, function()
            net.value:SetText(compact(G.Payout(e.x, bet)))
            local x, y = FX.Pos(net)
            FX.CoinBurst(x, y, 6, 0.7)
            FX.Pop(net.holder, 1.45, 1, 0.35, Ease.outElastic)
            gurgle()
            W(0.4, go)
          end)
        end
      end
    end
    list[#list + 1] = function(go)
      -- collect everything into the win meter
      local k = 0
      for id = 1, #st.items do
        if (st.final[id] or 0) > 0 then
          k = k + 1
          self:FlyCoin(cellOf[id], self.winLED, min(k, 20) * 0.04)
        end
      end
      if st.total > 0 then
        FX.Sound("collect")
        addRunning(st.total, 0.8)
        self.status:SetText(("|cffffd100The catch: %s|r"):format(ns.Money(G.Payout(st.total, bet))))
        if st.total >= 10 then gurgle() end
      end
      W(st.total > 0 and 1.1 or 0.5, go)
    end
    list[#list + 1] = function(go)
      -- back to symbols; the shoals stay only in Sticky Tide and Abyssal Depths
      for _, it in ipairs(st.items) do
        local ce = cell(it.c, it.r)
        setSym(ce, grid[it.c][it.r])
      end
      if not bonusKind or bonusKind == "shallows" then clearShoals() end
      go()
    end
    chain(list, after)
  end

  ---------------------------------------------------------------- bonuses
  local function bonusStart(st)
    bonusKind = st.kind
    self.featureHit = true
    self.lightMode = "feature"
    clearMarks()
    clearShoals()
    f.fs = { kind = st.kind, n = 0, left = st.spins, level = st.level, meter = 0 }
    local col = st.kind == "tide" and GOLD or (st.kind == "depths" and { 1, 0.5, 1 } or SEA)
    self:Tint(0.6, 0.95, 1.1, col)
    FX.Sound("freespins")
    W(0.3, function() FX.Voice("murlocs", "feature") end)
    FX.Shake(self.content, 6, 0.4)
    local hint = st.kind == "shallows" and "golden shoals stay until a pearl opens them"
      or (st.kind == "tide" and "golden shoals stay all bonus - coins are worth 1x or more"
        or "the Mrrgl Meter starts full: a pearl on every spin")
    self:ShowOverlay(G.BONUS[st.kind].name, ("|cffffffff%d FREE SPINS|r"):format(st.spins), col, hint)
    self:RefreshFish(S())
    W(3.0, function() self:HideOverlay() W(0.3, nextStep) end)
  end

  local function fsSpin(st)
    f.fs.n, f.fs.left, f.fs.level, f.fs.meter = st.n, st.left, st.level, st.meter
    self:RefreshFish(S())
    self:FishStartReels()
    W(0.45, nextStep)
  end

  local function fsAfter(st)
    local list = {}
    if st.fins > 0 and (f.fs.level < G.METER_MAX) then
      list[#list + 1] = function(go)
        local k = 0
        for c = 1, COLS do
          for r = 1, ROWS do
            if grid[c][r] == FIN then
              k = k + 1
              local ce = cell(c, r)
              ce.glow:SetVertexColor(1, 0.8, 0.25)
              ce.glow:Show()
              self:FlyCoin(ce, f.header.bonus.meter, (k - 1) * 0.08, nil, { 0.3, 1, 0.85 })
            end
          end
        end
        FX.Sound("drum")
        W(0.5 + k * 0.08, function()
          f.fs.meter, f.fs.level, f.fs.left = st.meter, st.level, st.left
          self:RefreshFish(S())
          clearMarks()
          go()
        end)
      end
    end
    if st.levelUp > 0 then
      list[#list + 1] = function(go)
        FX.Sound("freespins")
        FX.Voice("murlocs", "feature")
        FX.Shake(self.content, 4, 0.3)
        self:ShowOverlay(("MRRGL METER LEVEL %d"):format(st.level), ("|cffffffff+%d FREE SPINS|r"):format(st.add), { 0.3, 1, 0.85 },
          LEVEL_ROLE[st.level] or "")
        W(2.2, function() self:HideOverlay() W(0.2, go) end)
      end
    end
    chain(list, function()
      f.fs.left = st.left
      self:RefreshFish(S())
      nextStep()
    end)
  end

  local function bonusEnd(st)
    FX.Sound("collect")
    W(0.4, function() gurgle() end)
    local col = bonusKind == "tide" and GOLD or SEA
    self:ShowOverlay(G.BONUS[st.kind].name .. " WIN", "", col, ("%d free spins"):format(st.spins))
    self.coinFountain = 20
    FX.CountUp(self.overlay.sub, 0, G.Payout(st.total, bet), 1.6 * pace(), ns.Money)
    W(3.2, function()
      self:HideOverlay(function()
        f.fs = nil
        bonusKind = nil
        clearShoals()
        self:Tint(1, 1, 1, nil)
        self:RefreshFish(S())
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
    elseif t == "reveal" then
      reveal(st, nextStep)
    elseif t == "base_end" then
      if st.fins >= 3 then
        for c = 1, COLS do
          for r = 1, ROWS do
            if grid[c][r] == FIN then
              local ce = cell(c, r)
              ce.glow:SetVertexColor(1, 0.8, 0.25)
              ce.glow:Show()
              FX.Pop(ce.holder, 1.5, 1, 0.45, Ease.outElastic)
              local x, y = FX.Pos(ce)
              FX.Sparkles(x, y, 14, 60, 1, 0.8, 0.25)
            end
          end
        end
        FX.Sound("feature")
        gurgle()
        self.status:SetText(("|cffffd100%d FIN TOKENS!|r"):format(st.fins))
        W(1.3, function() clearMarks() nextStep() end)
      else
        nextStep()
      end
    elseif t == "bonus_start" then
      bonusStart(st)
    elseif t == "fs_spin" then
      fsSpin(st)
    elseif t == "fs_after" then
      fsAfter(st)
    elseif t == "bonus_end" then
      bonusEnd(st)
    elseif t == "done" then
      f.spinning = false
      self:FinishPlay(st, bet, win, s, balanceBefore, balanceAfter, W)
    else
      nextStep()
    end
  end
  nextStep()
end
