-- The slot machine: cabinet, scrolling reels, win presentation, Stack 'N' Heat
-- boards, the Trade Prince Wheel, controls, paytable, trade helper and popups.
local ADDON, ns = ...
local E, FX = ns.Engine, ns.FX
local Ease = FX.Ease
local floor, min, max, abs, sin, cos, pi, random = math.floor, math.min, math.max, math.abs, math.sin, math.cos, math.pi, math.random

local CELL, GAP = 74, 8
local SYM_H = CELL + GAP
local GRID_W = CELL * 5 + GAP * 4
local VIS_H = SYM_H * 3 - GAP
local FRAME_W, FRAME_H = 540, 724
local MAXV, ACCEL = 2100, 7000
local FLAME_H, FOOT_H, PAD = 30, 24, 6
local BOARD_W, BOARD_H = GRID_W + PAD * 2, FLAME_H + VIS_H + FOOT_H + PAD * 2

local MORPH = "Fonts\\MORPHEUS.TTF"
local FRIZ = "Fonts\\FRIZQT__.TTF"
local LEDF = "Fonts\\ARIALN.TTF"
local T = FX.Tex

local JP_COLORS = { MINI = { 0.85, 0.5, 0.25 }, MINOR = { 0.8, 0.82, 0.9 }, MAJOR = { 1, 0.82, 0.1 }, GRAND = { 1, 0.25, 0.1 } }
local JP_TEXT = { MINI = "|cffe08040MINI|r", MINOR = "|cffd0d8ffMINOR|r", MAJOR = "|cffffd100MAJOR|r", GRAND = "|cffff3010GRAND|r" }
-- A buy button's tooltip would stay up over its confirm popup (the popup opens under
-- the cursor, so the button never gets OnLeave): drop it when any buy popup opens.
if hooksecurefunc then
  hooksecurefunc("StaticPopup_Show", function(which)
    if type(which) == "string" and which:find("^BILGEWATERCASINO_BUY") and GameTooltip then GameTooltip:Hide() end
  end)
end
local TIERS = {
  { x = 500, name = "LEGENDARY WIN", dur = 7 },
  { x = 100, name = "EPIC WIN", dur = 6 },
  { x = 50, name = "MEGA WIN", dur = 5 },
  { x = 25, name = "HUGE WIN", dur = 4 },
  { x = 10, name = "BIG WIN", dur = 3.2 },
}
local GRAND_LETTERS = { "G", "R", "A", "N", "D" }
local POT_OF = { [E.GREEN] = 1, [E.PURPLE] = 2, [E.RED] = 3 }
local SHORT = { green = "FUEL", purple = "SAUCE", red = "DOUBLE" }

local UI = { reels = {}, pots = {}, jackpots = {}, bulbs = {}, boards = {}, stake = 100, auto = 0, bet = 100 }
ns.UI = UI

local function S() return ns.db and ns.db.session end
local function pace() return (ns.db and ns.db.turbo) and 0.5 or 1 end

---------------------------------------------------------------------------
-- Small helpers
---------------------------------------------------------------------------

local function tex(parent, layer, file, blend, sub)
  local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
  if file then t:SetTexture(T(file)) end
  if blend then t:SetBlendMode(blend) end
  return t
end

local function text(parent, font, size, flags, sub)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fs:SetFont(font, size, flags or "OUTLINE")
  fs:SetDrawLayer("OVERLAY", sub or 7)
  fs:SetShadowOffset(1, -1)
  fs:SetShadowColor(0, 0, 0, 0.9)
  return fs
end

-- "1.5g", "35s", "80c" in coin colours, short enough for a reel cell.
local function compact(copper)
  copper = floor(copper + 0.5)
  local function fmt(v)
    if v >= 100 then return tostring(floor(v)) end
    local s = ("%.1f"):format(v)
    return (s:gsub("%.0$", ""))
  end
  if copper >= 10000 then return "|cffffd700" .. fmt(copper / 10000) .. "g|r" end
  if copper >= 100 then return "|cffd8d8e0" .. fmt(copper / 100) .. "s|r" end
  return "|cffeda55f" .. copper .. "c|r"
end
UI.Compact = compact

local function prizeText(v, bet)
  if not v then return "" end
  local s = v.jp and JP_TEXT[v.jp] or ""
  if v.x and v.x > 0 then
    s = (s ~= "" and (s .. "\n+") or "") .. compact(E.Payout(v.x, bet))
  end
  return s
end

local function skinButton(parent, label, w, h, onClick, tint)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  tint = tint or { 0.62, 0.36, 0.1 }
  b.tint = tint
  b.bg = tex(b, "BACKGROUND", "btn")
  b.bg:SetAllPoints()
  b.bg:SetVertexColor(tint[1], tint[2], tint[3])
  b.hl = tex(b, "HIGHLIGHT", "btn", "ADD")
  b.hl:SetAllPoints()
  b.hl:SetAlpha(0.3)
  b.text = text(b, FRIZ, 10, "OUTLINE")
  b.text:SetPoint("CENTER", 0, 0)
  -- labels shrink to fit their button instead of spilling over its edges
  local setText = b.text.SetText
  b.text.SetText = function(fs, t)
    setText(fs, t)
    for _, size in ipairs({ 10, 9, 8 }) do
      fs:SetFont(FRIZ, size, "OUTLINE")
      local sw, bw = fs:GetStringWidth(), b:GetWidth()
      if type(sw) ~= "number" or type(bw) ~= "number" or sw <= bw - 6 then break end
    end
  end
  b.text:SetText(label)
  b:SetScript("OnClick", function(self, ...) FX.Sound("click") onClick(self, ...) end)
  b:SetScript("OnMouseDown", function(self) if self:IsEnabled() then self.text:SetPoint("CENTER", 1, -1) end end)
  b:SetScript("OnMouseUp", function(self) self.text:SetPoint("CENTER", 0, 0) end)
  b:SetScript("OnDisable", function(self) self.bg:SetDesaturated(true) self.text:SetTextColor(0.5, 0.5, 0.5) end)
  b:SetScript("OnEnable", function(self) self.bg:SetDesaturated(false) self.text:SetTextColor(1, 1, 1) end)
  function b:SetLit(on)
    self.lit = on
    local t = self.tint
    if on then
      local l = self.litColor or { 1, 0.78, 0.2 }
      self.bg:SetVertexColor(l[1], l[2], l[3])
    else
      self.bg:SetVertexColor(t[1], t[2], t[3])
    end
  end
  function b:SetTint(t, lit)
    self.tint, self.litColor = t, lit
    self:SetLit(self.lit)
  end
  return b
end

---------------------------------------------------------------------------
-- Flat "app" chrome (the casino; later the control bars): our own fonts,
-- rounded boxes drawn as 9-slices, and pill buttons.
---------------------------------------------------------------------------

local FONTS = FX.MEDIA .. "fonts\\"
local BODY = FONTS .. "Inter-Medium.ttf"
local BODY_SB = FONTS .. "Inter-SemiBold.ttf"
local BODY_B = FONTS .. "Inter-Bold.ttf"
local DISP = FONTS .. "Montserrat-ExtraBold.ttf"
local DISP_B = FONTS .. "Montserrat-Black.ttf"
local GOLD = { 0.95, 0.76, 0.31 }
local INK = { 0.086, 0.09, 0.106 }

-- A rounded box of any size: corners stay round, edges stretch.
-- file: "ui_round" (filled), "ui_ring" (outline) or "ui_shadow"; r: corner size on screen.
local function box(parent, layer, file, r, sub)
  local b = { t = {} }
  local T9 = b.t
  local cut = { { 0, 0.25 }, { 0.25, 0.75 }, { 0.75, 1 } }
  for row = 1, 3 do
    for col = 1, 3 do
      local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
      t:SetTexture(T(file))
      t:SetTexCoord(cut[col][1], cut[col][2], cut[row][1], cut[row][2])
      T9[#T9 + 1] = t
    end
  end
  T9[1]:SetPoint("TOPLEFT") T9[3]:SetPoint("TOPRIGHT") T9[7]:SetPoint("BOTTOMLEFT") T9[9]:SetPoint("BOTTOMRIGHT")
  for _, i in ipairs({ 1, 3, 7, 9 }) do T9[i]:SetSize(r, r) end
  T9[2]:SetPoint("TOPLEFT", T9[1], "TOPRIGHT") T9[2]:SetPoint("BOTTOMRIGHT", T9[3], "BOTTOMLEFT")
  T9[8]:SetPoint("TOPLEFT", T9[7], "TOPRIGHT") T9[8]:SetPoint("BOTTOMRIGHT", T9[9], "BOTTOMLEFT")
  T9[4]:SetPoint("TOPLEFT", T9[1], "BOTTOMLEFT") T9[4]:SetPoint("BOTTOMRIGHT", T9[7], "TOPRIGHT")
  T9[6]:SetPoint("TOPLEFT", T9[3], "BOTTOMLEFT") T9[6]:SetPoint("BOTTOMRIGHT", T9[9], "TOPRIGHT")
  T9[5]:SetPoint("TOPLEFT", T9[1], "BOTTOMRIGHT") T9[5]:SetPoint("BOTTOMRIGHT", T9[9], "TOPLEFT")
  function b:SetColor(r1, g, bl, a) for _, t in ipairs(T9) do t:SetVertexColor(r1, g, bl, a or 1) end end
  function b:SetAlpha(a) for _, t in ipairs(T9) do t:SetAlpha(a) end end
  function b:SetShown(on) for _, t in ipairs(T9) do t:SetShown(on and true or false) end end
  function b:Show() self:SetShown(true) end
  function b:Hide() self:SetShown(false) end
  function b:SetBlendMode(m) for _, t in ipairs(T9) do t:SetBlendMode(m) end end
  return b
end

-- Shrink a label until it fits its button (or a given width).
local function fitText(fs, font, sizes, width)
  for _, size in ipairs(sizes) do
    fs:SetFont(font, size, "")
    local sw = fs:GetStringWidth()
    if type(sw) ~= "number" or type(width) ~= "number" or sw <= width then break end
  end
end

-- Flat pill button. Same shape as skinButton (text, SetLit, SetTint, tint colour)
-- so screens can switch over without other changes.
local function pill(parent, label, w, h, onClick, tint, size)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  b.tint = tint or { 0.17, 0.17, 0.2 }
  local r = min(floor(h / 2), 12)
  b.bg = box(b, "BACKGROUND", "ui_round", r)
  b.ring = box(b, "BORDER", "ui_ring", r)
  b.hl = box(b, "HIGHLIGHT", "ui_round", r)
  b.hl:SetColor(1, 1, 1, 0.1)
  b.text = b:CreateFontString(nil, "OVERLAY")
  b.text:SetFont(BODY_SB, size or 11, "")
  b.text:SetShadowOffset(0, -1)
  b.text:SetShadowColor(0, 0, 0, 0.6)
  b.text:SetPoint("CENTER", 0, 0)
  local setText = b.text.SetText
  b.text.SetText = function(fs, t)
    setText(fs, t)
    local bw = b:GetWidth()
    fitText(fs, BODY_SB, { size or 11, (size or 11) - 1, (size or 11) - 2 }, type(bw) == "number" and bw - 10 or nil)
  end
  local function paint()
    local c, k = b.tint, 1
    if b.lit then c = b.litColor or GOLD end
    local on = b:IsEnabled()
    if not on then c, k = { 0.14, 0.14, 0.16 }, 1 end
    b.bg:SetColor(c[1] * k, c[2] * k, c[3] * k, 1)
    b.ring:SetColor(1, 1, 1, b.lit and 0.35 or 0.09)
    if not on then b.text:SetTextColor(0.45, 0.45, 0.48)
    elseif b.lit then b.text:SetTextColor(0.2, 0.13, 0.02)
    else b.text:SetTextColor(0.96, 0.94, 0.9) end
  end
  b.Paint = paint
  b.text:SetText(label)
  b:SetScript("OnClick", function(self, ...) FX.Sound("click") onClick(self, ...) end)
  b:SetScript("OnMouseDown", function(self) if self:IsEnabled() then self.text:SetPoint("CENTER", 0, -1) end end)
  b:SetScript("OnMouseUp", function(self) self.text:SetPoint("CENTER", 0, 0) end)
  b:SetScript("OnDisable", paint)
  b:SetScript("OnEnable", paint)
  function b:SetLit(on) self.lit = on paint() end
  function b:SetTint(t, lit) self.tint, self.litColor = t, lit paint() end
  paint()
  return b
end

local function tooltip(frame, title, body)
  frame:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(title, 1, 0.82, 0)
    if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function pickW(wt)
  local x = random() * wt.total
  for i = 1, #wt do if x < wt[i][2] then return wt[i][1] end end
  return wt[#wt][1]
end

-- Symbols that scroll past while the reels spin (cosmetic only).
local function visualEntry(r)
  if random() < 0.06 then
    return { sym = E.POT_SYMS[floor(random() * 3) + 1], val = pickW(E.ScatterValues) }
  end
  return { sym = pickW(E.BaseReels[r]) }
end

---------------------------------------------------------------------------
-- Symbol cells
---------------------------------------------------------------------------

local function newCell(parent)
  local c = CreateFrame("Frame", nil, parent)
  c:SetSize(CELL, CELL)
  local h = CreateFrame("Frame", nil, c)
  h:SetSize(CELL, CELL)
  h:SetPoint("CENTER")
  c.holder = h
  c.glow = tex(h, "BACKGROUND", "tileglow", "ADD")
  c.glow:SetPoint("CENTER")
  c.glow:SetSize(CELL + 26, CELL + 26)
  c.glow:Hide()
  c.plate = tex(h, "BORDER", "tile")
  c.plate:SetAllPoints()
  c.icon = tex(h, "ARTWORK")
  c.icon:SetPoint("TOPLEFT", 7, -7)
  c.icon:SetPoint("BOTTOMRIGHT", -7, 7)
  c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  c.fire = tex(h, "ARTWORK", "glow", "ADD", 2)
  c.fire:SetPoint("BOTTOM", 0, -6)
  c.fire:SetSize(CELL + 6, CELL * 0.7)
  c.fire:Hide()
  c.lock = tex(h, "OVERLAY", "tileglow", "ADD", 1)
  c.lock:SetPoint("CENTER")
  c.lock:SetSize(CELL + 14, CELL + 14)
  c.lock:SetVertexColor(1, 0.45, 0.05)
  c.lock:Hide()
  c.dim = tex(h, "OVERLAY", nil, nil, 5)
  c.dim:SetColorTexture(0, 0, 0, 0.62)
  c.dim:SetPoint("TOPLEFT", 2, -2)
  c.dim:SetPoint("BOTTOMRIGHT", -2, 2)
  c.dim:Hide()
  c.value = text(h, MORPH, 15, "THICKOUTLINE")
  c.value:SetPoint("CENTER", 0, -2)
  c.label = text(h, FRIZ, 9, "OUTLINE")
  c.label:SetPoint("BOTTOM", 0, 5)
  return c
end

local function clearDecor(c)
  c.dim:Hide()
  c.lock:Hide()
  c.glow:Hide()
  c.holder:SetScale(1)
  c.holder:SetAlpha(1)
end

local function setCell(c, e, bet)
  clearDecor(c)
  local sym = e.sym
  c.sym, c.val = sym, e.val
  c.icon:SetTexture(FX.Icon(E.Symbols[sym].icons))
  c.icon:SetVertexColor(1, 1, 1)
  c.icon:SetDesaturated(false)
  c.icon:SetAlpha(1)
  c.plate:SetVertexColor(1, 1, 1)
  c.plate:SetAlpha(1)
  c.value:SetText("")
  c.label:SetText("")
  c.fire:Hide()
  local pot = POT_OF[sym]
  if sym == E.WILD then
    c.label:SetText("|cffffd100WILD|r")
    c.plate:SetVertexColor(1, 0.85, 0.35)
  elseif pot then
    local col = E.POTS[pot].color
    c.plate:SetVertexColor(col[1], col[2], col[3])
    c.fire:SetVertexColor(col[1], col[2], col[3])
    c.fire:Show()
    c.value:SetText(prizeText(e.val, bet))
  elseif sym == E.LANT then
    c.plate:SetVertexColor(1, 0.6, 0.2)
    c.fire:SetVertexColor(1, 0.7, 0.2)
    c.fire:Show()
    c.label:SetText("|cffffb040LANTERN|r")
  elseif sym == E.KET then
    c.plate:SetVertexColor(1, 0.55, 0.3)
    c.fire:SetVertexColor(1, 0.45, 0.05)
    c.fire:Show()
    c.value:SetText(prizeText(e.val, bet))
  elseif sym == E.SAUCE then
    c.plate:SetVertexColor(0.75, 0.35, 1)
    c.fire:SetVertexColor(0.8, 0.3, 1)
    c.fire:Show()
    c.label:SetText("|cffd080ffHOT SAUCE|r")
    c.value:SetText(prizeText(e.val, bet))
  end
end

local function setEmpty(c)
  clearDecor(c)
  c.sym, c.val = nil, nil
  c.icon:SetTexture(nil)
  c.plate:SetVertexColor(0.3, 0.22, 0.15)
  c.value:SetText("")
  c.label:SetText("")
  c.fire:Hide()
end

-- Bonus-board cells: each empty spot is its own little reel while the board spins.
local SPIN_SPEED = 11 -- faces per second
local function addSpinner(c)
  local s = CreateFrame("Frame", nil, c)
  s:SetPoint("TOPLEFT", 3, -3)
  s:SetPoint("BOTTOMRIGHT", -3, 3)
  s:SetClipsChildren(true)
  s:SetFrameLevel(c.holder:GetFrameLevel() + 2)
  s.faces = {}
  for k = 1, 2 do
    local t = tex(s, "ARTWORK")
    t:SetSize(CELL - 16, CELL - 16)
    t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    s.faces[k] = t
  end
  s.blur = tex(s, "OVERLAY")
  s.blur:SetAllPoints()
  s.blur:SetColorTexture(0.05, 0.02, 0.01, 0.35)
  s.p = 0
  s:Hide()
  c.spinner = s
end

local function spinFace(t, sauce)
  local r = random()
  if r < 0.32 then
    t:SetTexture(FX.Icon(E.Symbols[E.KET].icons))
    t:SetVertexColor(1, 0.6, 0.3)
  elseif sauce and r < 0.42 then
    t:SetTexture(FX.Icon(E.Symbols[E.SAUCE].icons))
    t:SetVertexColor(0.8, 0.45, 1)
  elseif r < 0.6 then
    t:SetTexture(FX.Icon(E.Symbols[E.KET].icons))
    t:SetVertexColor(0.35, 0.25, 0.2)
  else
    t:SetTexture(nil)
  end
  t:SetAlpha(0.8)
end

local function startSpinner(c, sauce, phase)
  local s = c.spinner
  s.sauce = sauce
  s.p = phase or 0
  s.last = floor(s.p)
  spinFace(s.faces[1], sauce)
  spinFace(s.faces[2], sauce)
  s:Show()
end

local function updateSpinner(s, dt)
  s.p = s.p + dt * SPIN_SPEED
  local whole = floor(s.p)
  if whole ~= s.last then
    s.last = whole
    s.faces[1], s.faces[2] = s.faces[2], s.faces[1]
    spinFace(s.faces[2], s.sauce)
  end
  local off = (s.p - whole) * CELL
  s.faces[1]:ClearAllPoints()
  s.faces[1]:SetPoint("CENTER", 0, -off)
  s.faces[2]:ClearAllPoints()
  s.faces[2]:SetPoint("CENTER", 0, CELL - off)
end

---------------------------------------------------------------------------
-- Reels
---------------------------------------------------------------------------

local Reel = {}
Reel.__index = Reel

-- opts: rows (visible rows), entry(r, k) -> cosmetic strip entry, set(cell, entry)
local KETTLE_REEL = {
  rows = 3,
  entry = function(r) return visualEntry(r) end,
  set = function(c, e) setCell(c, e, UI.bet) end,
}

local function newReel(parent, r, opts)
  opts = opts or KETTLE_REEL
  local rows = opts.rows
  local self = setmetatable({ r = r, p = 0, v = 0, K = 0, state = "idle", strip = {}, slots = {}, rowCell = {}, used = {},
    opts = opts, rows = rows, vis = SYM_H * rows - GAP, nslots = rows + 2 }, Reel)
  local clip = CreateFrame("Frame", nil, parent)
  clip:SetSize(CELL, self.vis)
  clip:SetPoint("TOPLEFT", (r - 1) * SYM_H, 0)
  clip:SetClipsChildren(true)
  local bg = tex(clip, "BACKGROUND", "reelbg")
  bg:SetAllPoints()
  self.bg = bg
  self.clip = clip
  for i = 1, self.nslots do self.slots[i] = newCell(clip) end
  local ag = tex(parent, "OVERLAY", "tileglow", "ADD", 3)
  ag:SetPoint("TOPLEFT", clip, "TOPLEFT", -14, 14)
  ag:SetPoint("BOTTOMRIGHT", clip, "BOTTOMRIGHT", 14, -14)
  ag:SetVertexColor(1, 0.6, 0.1)
  ag:Hide()
  self.antGlow = ag
  return self
end

function Reel:Entry(k)
  local e = self.strip[k]
  if not e then
    e = self.opts.entry(self.r, k)
    self.strip[k] = e
  end
  return e
end

function Reel:Render()
  local p, used, n, vis = self.p, self.used, self.nslots, self.vis
  for i = 1, n do used[i] = false end
  local kLo = floor((p - vis) / SYM_H)
  local kHi = floor((p + CELL) / SYM_H) + 1
  for k = kLo, kHi do
    local y = p - k * SYM_H
    if y > -CELL and y < vis then
      local idx = (k % n) + 1
      local c = self.slots[idx]
      if c.k ~= k then
        c.k = k
        self.opts.set(c, self:Entry(k))
        if self.state == "spin" then c.icon:SetAlpha(0.8) end
      end
      c:ClearAllPoints()
      c:SetPoint("TOP", self.clip, "TOP", 0, -y)
      c:Show()
      used[idx] = true
    end
  end
  for i = 1, n do if not used[i] then self.slots[i]:Hide() end end
end

function Reel:ResetDecor()
  for i = 1, self.nslots do
    local c = self.slots[i]
    if c.k then self.opts.set(c, self:Entry(c.k)) end
  end
  if self.wild then self.wild:Hide() end
end

function Reel:Start(delay)
  if self.state == "spin" or self.state == "windup" then return end
  local base = floor(self.p / SYM_H)
  for k in pairs(self.strip) do if k < base - 8 then self.strip[k] = nil end end
  self:ResetDecor()
  self.state = "windup"
  FX.Wait(delay or 0, function()
    if self.state ~= "windup" then return end
    local p0 = self.p
    FX.Tween(0.11, function(t) if self.state == "windup" then self.p = p0 - 16 * t end end, function()
      if self.state ~= "windup" then return end
      self.state = "spin"
      self.v = 300
    end)
  end)
end

function Reel:Update(dt)
  if self.state == "spin" then
    self.v = min(MAXV, self.v + ACCEL * dt)
    self.p = self.p + self.v * dt
  end
  if self.state ~= "idle" and self.state ~= "stopped" then self:Render() end
end

local function bindRows(self)
  for row = 1, self.rows do
    local c = self.slots[((self.K - row + 1) % self.nslots) + 1]
    c.icon:SetAlpha(1)
    self.rowCell[row] = c
  end
end

-- Land on rows {sym1, sym2, ...} with prize values {v1, v2, ...}.
function Reel:Land(rows, vals, onStop, travel)
  travel = travel or 4
  local K = floor(self.p / SYM_H) + travel
  self.strip[K + 1] = self.opts.entry(self.r, K + 1)
  for row = 1, self.rows do
    self.strip[K - row + 1] = { sym = rows[row], val = vals and vals[row] }
  end
  for i = 1, self.nslots do
    local c = self.slots[i]
    if c.k and c.k >= K - self.rows + 1 and c.k <= K + 1 then c.k = nil end
  end
  self.state = "land"
  self.K = K
  local p0, p1 = self.p, K * SYM_H
  FX.Tween(0.34 + travel * 0.025, function(t) self.p = p0 + (p1 - p0) * t end, function()
    self.p = p1
    self:Render()
    self.state = "stopped"
    bindRows(self)
    if onStop then onStop() end
  end, Ease.outBack)
end

function Reel:SetRows(rows, vals)
  local K = floor(self.p / SYM_H) + 6
  for row = 1, self.rows do self.strip[K - row + 1] = { sym = rows[row], val = vals and vals[row] } end
  for i = 1, self.nslots do self.slots[i].k = nil end
  self.p, self.K = K * SYM_H, K
  self.state = "idle"
  self:Render()
  bindRows(self)
end

function UI:Cell(r, row) return self.reels[r].rowCell[row] end

---------------------------------------------------------------------------
-- Stack 'N' Heat boards
---------------------------------------------------------------------------

local Board = {}
Board.__index = Board

local function newBoard(parent)
  local self = setmetatable({ cells = {}, flames = {}, lamps = {}, won = 0 }, Board)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(BOARD_W, BOARD_H)
  self.frame = f
  local bg = tex(f, "BACKGROUND")
  bg:SetColorTexture(0.03, 0.015, 0.01, 0.97)
  bg:SetAllPoints()
  local glow = tex(f, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -22, 22)
  glow:SetPoint("BOTTOMRIGHT", 22, -22)
  glow:SetVertexColor(1, 0.45, 0.1)
  glow:SetAlpha(0.6)
  local border = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
  border:SetPoint("TOPLEFT", -4, 4)
  border:SetPoint("BOTTOMRIGHT", 4, -4)
  if not border.SetBackdrop then Mixin(border, BackdropTemplateMixin) end
  border:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 })
  border:SetFrameLevel(f:GetFrameLevel() + 20)

  for col = 1, 5 do
    local x = PAD + (col - 1) * SYM_H
    local cbg = tex(f, "BORDER", "reelbg")
    cbg:SetSize(CELL, VIS_H)
    cbg:SetPoint("TOPLEFT", x, -(PAD + FLAME_H))
    -- G-R-A-N-D flame above the column
    local fl = CreateFrame("Frame", nil, f)
    fl:SetSize(30, 30)
    fl:SetPoint("CENTER", f, "TOPLEFT", x + CELL / 2, -(PAD + FLAME_H / 2))
    fl.glow = tex(fl, "BACKGROUND", "glow", "ADD")
    fl.glow:SetPoint("CENTER")
    fl.glow:SetSize(54, 54)
    fl.glow:SetVertexColor(1, 0.4, 0.05)
    fl.bulb = tex(fl, "BORDER", "bulb")
    fl.bulb:SetAllPoints()
    fl.letter = text(fl, MORPH, 17, "THICKOUTLINE")
    fl.letter:SetPoint("CENTER", 0, 1)
    fl.letter:SetText(GRAND_LETTERS[col])
    self.flames[col] = fl
  end
  for idx = 1, 15 do
    local r, row = E.RC(idx)
    local c = newCell(f)
    c:SetPoint("TOPLEFT", PAD + (r - 1) * SYM_H, -(PAD + FLAME_H + (row - 1) * SYM_H))
    setEmpty(c)
    addSpinner(c)
    self.cells[idx] = c
  end
  self.label = text(f, MORPH, 13, "OUTLINE")
  self.label:SetPoint("BOTTOMLEFT", PAD + 4, PAD + 5)
  self.label:SetTextColor(1, 0.75, 0.3)
  local sp = text(f, FRIZ, 9, "OUTLINE")
  sp:SetPoint("BOTTOM", -40, PAD + 7)
  sp:SetText("SPINS")
  sp:SetTextColor(1, 0.75, 0.3)
  for k = 1, 4 do
    local g = tex(f, "OVERLAY", "glow", "ADD", 1)
    g:SetSize(18, 18)
    g:SetPoint("LEFT", sp, "RIGHT", 4 + (k - 1) * 14, 0)
    g:SetVertexColor(1, 0.5, 0.1)
    local b = tex(f, "OVERLAY", "bulb", nil, 2)
    b:SetSize(9, 9)
    b:SetPoint("CENTER", g, "CENTER")
    self.lamps[k] = { glow = g, bulb = b }
  end
  self.winText = text(f, LEDF, 15, "OUTLINE")
  self.winText:SetPoint("BOTTOMRIGHT", -PAD - 6, PAD + 4)
  f:Hide()
  return self
end

function Board:Reset(bet)
  self.won = 0
  self.bet = bet
  for col = 1, 5 do self:SetFlame(col, false) end
  for idx = 1, 15 do
    setEmpty(self.cells[idx])
    self.cells[idx].spinner:Hide()
  end
  self.left = nil
  self.winText:SetText("")
end

-- start every empty spot spinning; returns how many spin
function Board:SpinEmpties(sauce)
  local n = 0
  for idx = 1, 15 do
    local c = self.cells[idx]
    if not c.sym then
      startSpinner(c, sauce, random() * 3)
      n = n + 1
    end
  end
  return n
end

-- stop one column's spinners; lands whatever the result board holds there
function Board:StopColumn(col, board)
  local landed = false
  for row = 1, 3 do
    local idx = (col - 1) * 3 + row
    local c = self.cells[idx]
    if c.spinner:IsShown() then
      c.spinner:Hide()
      local v = board[idx]
      if v then
        self:SetKettle(idx, v, v.sauce)
        FX.Pop(c.holder, 1.7, 1, 0.4)
        local x, y = FX.Pos(c)
        FX.FireBurst(x, y, 12, 1)
        FX.Shockwave(x, y, 90, 1, 0.6, 0.1)
        landed = true
      else
        FX.Pop(c.holder, 1.06, 1, 0.12)
      end
    end
  end
  return landed
end

function Board:SetFlame(col, on)
  local fl = self.flames[col]
  fl.on = on
  fl.glow:SetAlpha(on and 0.9 or 0)
  fl.bulb:SetVertexColor(on and 1 or 0.3, on and 0.55 or 0.2, on and 0.15 or 0.15)
  fl.letter:SetTextColor(on and 1 or 0.45, on and 0.9 or 0.35, on and 0.4 or 0.3)
end

function Board:SetKettle(idx, v, sauce)
  local c = self.cells[idx]
  setCell(c, { sym = sauce and E.SAUCE or E.KET, val = v }, self.bet)
  c.lock:SetVertexColor(sauce and 0.8 or 1, sauce and 0.3 or 0.45, sauce and 1 or 0.05)
  c.lock:Show()
end

function Board:Show(b)
  for idx = 1, 15 do
    if b[idx] then self:SetKettle(idx, b[idx], b[idx].sauce) else setEmpty(self.cells[idx]) end
  end
end

function Board:SetSpins(left, total)
  self.left = left
  for k = 1, 4 do
    local l = self.lamps[k]
    local shown = k <= total
    l.glow:SetShown(shown)
    l.bulb:SetShown(shown)
    local on = k <= left
    l.glow:SetAlpha(on and 0.9 or 0)
    l.bulb:SetVertexColor(on and 1 or 0.25, on and 0.7 or 0.2, on and 0.3 or 0.15)
  end
end

function Board:AddWin(x)
  self.won = self.won + x
  self.winText:SetText(ns.Money(E.Payout(self.won, self.bet)))
end

-- Shared building blocks for the other machines (WolfUI.lua, BoarUI.lua).
UI.H = {
  tex = tex, text = text, compact = compact, skinButton = skinButton, tooltip = tooltip, pickW = pickW,
  newCell = newCell, clearDecor = clearDecor, newReel = newReel, pace = pace, S = S,
  MORPH = MORPH, FRIZ = FRIZ, LEDF = LEDF, CELL = CELL, GAP = GAP, SYM_H = SYM_H, GRID_W = GRID_W,
  FRAME_W = FRAME_W, TIERS = TIERS,
  box = box, pill = pill, fitText = fitText, GOLD = GOLD, INK = INK,
  BODY = BODY, BODY_SB = BODY_SB, BODY_B = BODY_B, DISP = DISP, DISP_B = DISP_B,
}

-- Spinning grid reels (Rainbow Catch, Four Winds, Hallow's Treats, Most Wanted): while a
-- grid spins, every column scrolls down and new random symbols wrap in at the top, until
-- that column lands. Columns start a moment apart and ease up to speed.
-- o: { cells, cols, rows, step, setOff(cell, dy), setSym(cell, sym), rand(), skip(c, r), speed }
function UI.H.SpinStart(f, o)
  f.spinT, f.landed = 0, {}
  for c = 1, o.cols do for r = 1, o.rows do o.cells[c][r].lap = 0 end end
end

function UI.H.SpinLand(f, c) if f.landed then f.landed[c] = true end end

-- A puff of the machine's colour where a column lands.
function UI.H.LandPuff(region)
  local x, y = FX.Pos(region)
  local c = (UI.skin and UI.skin.ring) or { 1, 0.8, 0.4 }
  FX.Sparkles(x, y - 18, 6, 34, c[1], c[2], c[3])
end

-- Winning symbols hop while they are lit (after their pop-in).
function UI.H.WinHop(cell, t)
  if cell.glow:IsShown() then
    cell.gt = cell.gt or t
    local k = t - cell.gt
    if k > 0.45 then cell.holder:SetScale(1 + 0.07 * math.abs(math.sin(k * 7))) end
  elseif cell.gt then
    cell.gt = nil
    cell.holder:SetScale(1)
  end
end

function UI.H.SpinFrame(f, dt, o)
  if not f.spinning or not f.spinT then return end
  f.spinT = f.spinT + dt
  local step, span = o.step, o.rows * o.step
  local cyc = span + step
  local speed, acc = o.speed or 1300, 0.25
  for c = 1, o.cols do
    if not f.landed[c] then
      local t = f.spinT - (c - 1) * 0.045
      if t > 0 then
        local d = t < acc and speed * t * t / (2 * acc) or speed * (t - acc / 2)
        for r = 1, o.rows do
          if not (o.skip and o.skip(c, r)) then
            local cell = o.cells[c][r]
            local home = (r - 1) * step
            local pos = home + d + step
            local lap = math.floor(pos / cyc)
            if lap ~= cell.lap then
              cell.lap = lap
              o.setSym(cell, o.rand())
              cell.holder:SetAlpha(0.85)
            end
            o.setOff(cell, home - (pos - lap * cyc - step))
          end
        end
      end
    end
  end
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

function UI:Build()
  if self.frame then return end
  local f = CreateFrame("Frame", "BilgewaterCasinoCabinet", UIParent)
  self.frame = f
  f:SetSize(FRAME_W, FRAME_H)
  f:SetPoint("CENTER")
  f:SetFrameStrata("HIGH")
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f:SetClampedToScreen(true)
  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function(self, delta)
    if IsControlKeyDown() then
      ns.db.scale = max(0.6, min(1.4, (ns.db.scale or 1) + delta * 0.05))
      self:SetScale(ns.db.scale)
    end
  end)
  tinsert(UISpecialFrames, "BilgewaterCasinoCabinet")
  f:Hide()

  local cab = tex(f, "BACKGROUND", "cabinet")
  cab:SetPoint("TOPLEFT", 6, -6)
  cab:SetPoint("BOTTOMRIGHT", -6, 6)
  self.cabinet = cab
  -- real Warcraft art behind a game (a loading screen), when the client has it
  local art = f:CreateTexture(nil, "BACKGROUND", nil, 1)
  art:SetPoint("TOPLEFT", 6, -6)
  art:SetPoint("BOTTOMRIGHT", -6, 6)
  art:Hide()
  self.cabArt = art
  local shade = tex(f, "BACKGROUND", "cabshade", nil, 2)
  shade:SetAllPoints(art)
  shade:Hide()
  self.cabShade = shade
  local border = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
  border:SetAllPoints()
  if not border.SetBackdrop then Mixin(border, BackdropTemplateMixin) end
  border:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 26 })
  border:SetFrameLevel(f:GetFrameLevel() + 30)

  local content = CreateFrame("Frame", nil, f)
  content:SetSize(FRAME_W, FRAME_H)
  content:SetPoint("CENTER", f, "CENTER", 0, 0)
  self.content = content

  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -6, -6)
  close:SetFrameLevel(f:GetFrameLevel() + 40)
  local menu = skinButton(f, "MENU", 50, 20, function() ns.Fire("TOGGLE_MENU") end)
  menu:SetPoint("TOPLEFT", 12, -10)
  menu:SetFrameLevel(f:GetFrameLevel() + 40)
  tooltip(menu, "Bilgewater Casino", "All games, tables, your house, history and settings.")
  self.menuBtn = menu

  self:BuildMarquee(content)
  self:BuildJackpots(content)
  self:BuildReelWindow(content)
  self:BuildTopRow(content)
  self:BuildBoards(content)
  self:BuildLEDs(content)
  self:BuildControls(content)
  self:BuildBottom(content)
  self:BuildIdle(content)
  self:BuildOverlays(content)
  self:BuildWheel(content)
  self:BuildPaytable(content)
  self:EachMachine("Build%s", content)

  local layer = CreateFrame("Frame", nil, f)
  layer:SetAllPoints(f)
  layer:SetFrameLevel(f:GetFrameLevel() + 60)
  FX.SetLayer(layer)

  FX.OnFrame(function(dt) UI:OnFrame(dt) end)
  if ns.db and ns.db.scale then f:SetScale(ns.db.scale) end

  for r = 1, 5 do
    local rows, vals = {}, {}
    for row = 1, 3 do
      local e = visualEntry(r)
      rows[row], vals[row] = e.sym, e.val
    end
    self.reels[r]:SetRows(rows, vals)
  end
  for i = 1, 3 do self:SetPotLevel(i, 0) end
  self:SetGame(ns.db and ns.db.game or "kettles")
end

---------------------------------------------------------------------------
-- Games on the cabinet
---------------------------------------------------------------------------

-- The machines other than the kettles, in build order: game id, the name their UI file
-- uses in its methods (BuildWolf, PlayWolf, WolfFrame...), and the field its UI table sits in.
UI.MACHINES = {
  { id = "wolves", name = "Wolf", field = "wolf" },
  { id = "worgen", name = "Worgen", field = "worgen" },
  { id = "faire", name = "Faire", field = "faire" },
  { id = "bass", name = "Bass", field = "bass" },
  { id = "heist", name = "Heist", field = "heist" },
  { id = "crew", name = "Crew", field = "crew" },
  { id = "anubis", name = "Anubis", field = "anubis" },
  { id = "boars", name = "Boar", field = "boar" },
  { id = "murlocs", name = "Fish", field = "fish" },
  { id = "winds", name = "Winds", field = "winds" },
  { id = "treats", name = "Treats", field = "treats" },
  { id = "wanted", name = "Wanted", field = "wanted" },
  { id = "booty", name = "Booty", field = "booty" },
  { id = "onyxia", name = "Onyxia", field = "onyxia" },
  { id = "kodo", name = "Kodo", field = "kodo" },
  { id = "azshara", name = "Azshara", field = "azshara" },
  { id = "vault", name = "Vault", field = "vault" },
  { id = "roulette", name = "Roulette", field = "roulette", table = true },
  { id = "keno", name = "Keno", field = "keno", table = true },
  { id = "dice", name = "Dice", field = "dice", table = true },
  { id = "blackjack", name = "Blackjack", field = "blackjack", table = true },
  { id = "firelands", name = "Firelands", field = "firelands" },
  { id = "smokywood", name = "Smokywood", field = "smokywood" },
  { id = "lunar", name = "Lunar", field = "lunar" },
  { id = "plinko", name = "Plinko", field = "plinko", table = true },
  { id = "arena", name = "Arena", field = "arena" },
  { id = "pit", name = "Pit", field = "pit", table = true },
}
local MACHINE = {}
for _, m in ipairs(UI.MACHINES) do MACHINE[m.id] = m end

-- Call one machine's method: MachineCall("worgen", "Play%s", ...) runs UI:PlayWorgen(...).
-- Returns true if the machine has that method.
function UI:MachineCall(id, pattern, ...)
  local m = MACHINE[id]
  local fn = m and self[pattern:format(m.name)]
  if fn then fn(self, ...) return true end
  return false
end

-- Call the method on every machine that has it.
function UI:EachMachine(pattern, ...)
  for _, m in ipairs(UI.MACHINES) do
    local fn = self[pattern:format(m.name)]
    if fn then fn(self, ...) end
  end
end

-- Each game dresses the whole cabinet.
local SKINS = {
  kettles = {
    cabinet = "cabinet", panel = "panel", led = "led", tile = "tile", spin = "spin", spinDown = "spin_down",
    ring = { 1, 0.45, 0.05 }, btn = { 0.5, 0.28, 0.08 }, lit = { 1, 0.78, 0.2 },
    warm = { 1, 0.82, 0.3 }, cold = { 1, 0.3, 0.15 }, ledCap = { 1, 0.75, 0.3 }, emblemGlow = { 1, 0.6, 0.15 },
    emblem = "Interface\\Icons\\Achievement_Character_Goblin_Male", emblemAlt = "Interface\\Icons\\INV_Misc_Coin_17",
    ambient = "ember", burst = "fire",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadingScreen_GoblinMine_MasterWidescreen_BattleForAzeroth", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenBlackrockDepths", shade = { 0.08, 0.03, 0 } },
  },
  wolves = {
    cabinet = "cabinet_wolf", panel = "panel_wolf", led = "led_wolf", tile = "tile_wolf", spin = "spin_wolf", spinDown = "spin_wolf_down",
    tier = { 0.75, 0.9, 1 },
    ring = { 0.3, 0.65, 1 }, btn = { 0.16, 0.3, 0.55 }, lit = { 0.6, 0.85, 1 },
    warm = { 0.85, 0.95, 1 }, cold = { 0.35, 0.6, 1 }, ledCap = { 0.65, 0.85, 1 }, emblemGlow = { 0.4, 0.7, 1 },
    emblem = "Interface\\Icons\\Spell_Nature_SpiritWolf", emblemAlt = "Interface\\Icons\\Ability_Hunter_Pet_Wolf",
    ambient = "snow", burst = "frost",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenPvPBattleground", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenEasternKingdom", shade = { 0, 0.02, 0.06 } },
  },
  worgen = {
    cabinet = "cabinet_worgen", panel = "panel_worgen", led = "led_worgen", tile = "tile_worgen", spin = "spin_worgen", spinDown = "spin_worgen_down",
    tier = { 0.8, 1, 0.85 },
    ring = { 0.55, 0.9, 0.7 }, btn = { 0.16, 0.3, 0.22 }, lit = { 0.7, 1, 0.8 },
    warm = { 0.95, 0.95, 0.85 }, cold = { 0.5, 0.85, 0.65 }, ledCap = { 0.8, 0.95, 0.85 }, emblemGlow = { 0.55, 1, 0.7 },
    emblem = "Interface\\Icons\\Ability_Worgen_Darkflight", emblemAlt = "Interface\\Icons\\Ability_Mount_BlackDireWolf",
    ambient = "fog", burst = "moon",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenGilneasBG", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenShadowfangKeep", shade = { 0, 0.03, 0.02 } },
  },
  faire = {
    cabinet = "cabinet_faire", panel = "panel_faire", led = "led_faire", tile = "tile_faire", spin = "spin_faire", spinDown = "spin_faire_down",
    tier = { 1, 0.55, 1 },
    ring = { 1, 0.4, 0.85 }, btn = { 0.4, 0.12, 0.45 }, lit = { 1, 0.6, 0.95 },
    warm = { 1, 0.9, 0.6 }, cold = { 0.75, 0.4, 1 }, ledCap = { 1, 0.85, 0.5 }, emblemGlow = { 1, 0.45, 0.9 },
    emblem = "Interface\\Icons\\INV_Misc_Ticket_Tarot_Madness", emblemAlt = "Interface\\Icons\\INV_Misc_Food_19",
    ambient = "confetti", burst = "arcane",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenDarkmoonIsland_ClassicLogo", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenDarkmoonIsland", alt2 = "Interface\\Glues\\LoadingScreens\\LoadScreenEasternKingdom", shade = { 0.06, 0, 0.08 } },
  },
  bass = {
    cabinet = "cabinet_bass", panel = "panel_bass", led = "led_bass", tile = "tile_bass", spin = "spin_bass", spinDown = "spin_bass_down",
    tier = { 0.5, 0.9, 1 },
    ring = { 0.3, 0.8, 1 }, btn = { 0.1, 0.32, 0.42 }, lit = { 0.5, 0.9, 1 },
    warm = { 1, 0.85, 0.55 }, cold = { 0.3, 0.75, 1 }, ledCap = { 0.9, 0.85, 0.65 }, emblemGlow = { 0.35, 0.85, 1 },
    emblem = "Interface\\Icons\\INV_Fishingpole_02", emblemAlt = "Interface\\Icons\\Trade_Fishing",
    ambient = "bubble", burst = "water",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenZulGurub", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenStranglethorn", shade = { 0, 0.03, 0.05 } },
  },
  heist = {
    cabinet = "cabinet_heist", panel = "panel_heist", led = "led_heist", tile = "tile_heist", spin = "spin_heist", spinDown = "spin_heist_down",
    tier = { 1, 0.82, 0.3 },
    ring = { 1, 0.8, 0.3 }, btn = { 0.3, 0.16, 0.36 }, lit = { 1, 0.85, 0.4 },
    warm = { 1, 0.85, 0.45 }, cold = { 0.7, 0.5, 1 }, ledCap = { 1, 0.88, 0.55 }, emblemGlow = { 1, 0.8, 0.3 },
    emblem = "Interface\\Icons\\INV_Misc_Bandana_03", emblemAlt = "Interface\\Icons\\INV_Misc_Coin_01",
    ambient = "glint", burst = "shadow",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenStormwindStockade", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenEasternKingdom", shade = { 0.05, 0.02, 0.08 } },
  },
  crew = {
    cabinet = "cabinet_crew", panel = "panel_crew", led = "led_crew", tile = "tile_crew", spin = "spin_crew", spinDown = "spin_crew_down",
    tier = { 0.55, 0.95, 1 },
    ring = { 0.45, 0.9, 1 }, btn = { 0.08, 0.26, 0.3 }, lit = { 0.6, 1, 0.6 },
    warm = { 0.75, 1, 0.55 }, cold = { 0.45, 0.85, 1 }, ledCap = { 0.9, 0.95, 1 }, emblemGlow = { 0.4, 1, 0.5 },
    emblem = "Interface\\Icons\\INV_Pet_Cats_WhiteKitten", emblemAlt = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
    ambient = "plague", burst = "plague",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenNaxxramas", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenScholomance", shade = { 0, 0.04, 0.03 } },
  },
  anubis = {
    cabinet = "cabinet_anubis", panel = "panel_anubis", led = "led_anubis", tile = "tile_anubis", spin = "spin_anubis", spinDown = "spin_anubis_down",
    tier = { 1, 0.8, 0.4 },
    ring = { 1, 0.78, 0.35 }, btn = { 0.4, 0.26, 0.08 }, lit = { 1, 0.85, 0.45 },
    warm = { 1, 0.82, 0.45 }, cold = { 0.75, 0.45, 1 }, ledCap = { 1, 0.9, 0.6 }, emblemGlow = { 1, 0.75, 0.3 },
    emblem = "Interface\\Icons\\INV_Misc_AhnQirajTrinket_01", emblemAlt = "Interface\\Icons\\INV_Misc_Idol_03",
    ambient = "sand", burst = "gold",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenAhnQiraj40man", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenAhnQiraj20man", shade = { 0.06, 0.03, 0.01 } },
  },
  boars = {
    cabinet = "cabinet_boar", panel = "panel_boar", led = "led_boar", tile = "tile_boar", spin = "spin_boar", spinDown = "spin_boar_down",
    tier = { 1, 0.3, 0.3 },
    ring = { 1, 0.2, 0.2 }, btn = { 0.45, 0.16, 0.1 }, lit = { 1, 0.35, 0.3 },
    warm = { 1, 0.85, 0.6 }, cold = { 1, 0.18, 0.2 }, ledCap = { 1, 0.8, 0.65 }, emblemGlow = { 1, 0.2, 0.2 },
    emblem = "Interface\\Icons\\INV_Misc_Head_Quillboar_01", emblemAlt = "Interface\\Icons\\INV_Misc_Gem_Bloodstone_01",
    ambient = "thorn", burst = "blood",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenRazorfenKraul", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenRazorfenDowns", shade = { 0.08, 0.01, 0 } },
  },
  murlocs = {
    cabinet = "cabinet_fish", panel = "panel_fish", led = "led_fish", tile = "tile_fish", spin = "spin_fish", spinDown = "spin_fish_down",
    tier = { 0.4, 1, 0.9 },
    ring = { 0.25, 0.95, 0.85 }, btn = { 0.08, 0.36, 0.36 }, lit = { 0.35, 1, 0.9 },
    warm = { 1, 0.85, 0.45 }, cold = { 0.25, 0.95, 0.85 }, ledCap = { 0.6, 1, 0.92 }, emblemGlow = { 0.3, 1, 0.85 },
    emblem = "Interface\\Icons\\INV_Misc_Head_Murloc_01", emblemAlt = "Interface\\Icons\\INV_Misc_Fish_02",
    ambient = "bubble", burst = "water",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenBlackfathomDeeps", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenKalimdor", shade = { 0, 0.04, 0.06 } },
  },
  winds = {
    cabinet = "cabinet_winds", panel = "panel_winds", led = "led_winds", tile = "tile_winds", spin = "spin_winds", spinDown = "spin_winds_down",
    tier = { 0.75, 0.7, 1 },
    ring = { 0.55, 0.65, 1 }, btn = { 0.16, 0.18, 0.46 }, lit = { 0.7, 0.75, 1 },
    warm = { 0.9, 0.92, 1 }, cold = { 0.6, 0.45, 1 }, ledCap = { 0.8, 0.85, 1 }, emblemGlow = { 0.55, 0.6, 1 },
    emblem = "Interface\\Icons\\Spell_Nature_Lightning", emblemAlt = "Interface\\Icons\\Spell_Nature_Cyclone",
    ambient = "wisp", burst = "storm",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreen_Classic_Storm_Cliffs", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenSkywall", alt2 = "Interface\\Glues\\LoadingScreens\\LoadScreenHyjal", shade = { 0.02, 0.03, 0.08 } },
  },
  treats = {
    cabinet = "cabinet_treats", panel = "panel_treats", led = "led_treats", tile = "tile_treats", spin = "spin_treats", spinDown = "spin_treats_down",
    tier = { 1, 0.6, 0.2 },
    ring = { 1, 0.55, 0.15 }, btn = { 0.42, 0.14, 0.05 }, lit = { 1, 0.75, 0.35 },
    warm = { 1, 0.85, 0.6 }, cold = { 0.7, 0.35, 0.9 }, ledCap = { 1, 0.7, 0.3 }, emblemGlow = { 1, 0.5, 0.1 },
    emblem = "Interface\\Icons\\INV_Misc_Food_59", emblemAlt = "Interface\\Icons\\INV_Misc_Bag_28_Halloween",
    ambient = "leaf", burst = "fel",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenMonastery", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenShadowfangKeep", shade = { 0.08, 0, 0.1 } },
  },
  wanted = {
    cabinet = "cabinet_wanted", panel = "panel_wanted", led = "led_wanted", tile = "tile_wanted", spin = "spin_wanted", spinDown = "spin_wanted_down",
    tier = { 1, 0.45, 0.25 },
    ring = { 0.95, 0.4, 0.2 }, btn = { 0.4, 0.12, 0.05 }, lit = { 1, 0.7, 0.4 },
    warm = { 1, 0.85, 0.6 }, cold = { 0.8, 0.3, 0.2 }, ledCap = { 1, 0.75, 0.4 }, emblemGlow = { 1, 0.4, 0.2 },
    emblem = "Interface\\Icons\\INV_Misc_Bandana_03", emblemAlt = "Interface\\Icons\\INV_Misc_Note_01",
    ambient = "dust", burst = "fire",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenDeadmines", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenStormwindStockade" },
  },
  booty = {
    cabinet = "cabinet_booty", panel = "panel_booty", led = "led_booty", tile = "tile_booty", spin = "spin_booty", spinDown = "spin_booty_down",
    tier = { 1, 0.5, 0.7 },
    ring = { 1, 0.5, 0.75 }, btn = { 0.42, 0.1, 0.28 }, lit = { 1, 0.75, 0.85 },
    warm = { 1, 0.85, 0.7 }, cold = { 0.35, 0.75, 1 }, ledCap = { 1, 0.75, 0.85 }, emblemGlow = { 1, 0.45, 0.7 },
    emblem = "Interface\\Icons\\INV_Misc_Bandana_01", emblemAlt = "Interface\\Icons\\INV_Drink_04",
    ambient = "bubble", burst = "coins",
    tierNames = { ["BIG WIN"] = "BIG FINISH", ["HUGE WIN"] = "HUGE LOAD", ["MEGA WIN"] = "MEGA LOAD", ["EPIC WIN"] = "BLOWN AWAY", ["LEGENDARY WIN"] = "THE MOTHERLODE" },
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenStranglethorn", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenDeadmines", alt2 = "Interface\\Glues\\LoadingScreens\\LoadScreenEasternKingdom", shade = { 0.08, 0.02, 0.1 } },
  },
  onyxia = {
    cabinet = "cabinet_onyxia", panel = "panel_onyxia", led = "led_onyxia", tile = "tile_onyxia", spin = "spin_onyxia", spinDown = "spin_onyxia_down",
    tier = { 1, 0.5, 0.2 },
    ring = { 1, 0.45, 0.15 }, btn = { 0.32, 0.1, 0.38 }, lit = { 1, 0.65, 0.3 },
    warm = { 1, 0.8, 0.45 }, cold = { 0.7, 0.4, 1 }, ledCap = { 1, 0.7, 0.35 }, emblemGlow = { 1, 0.4, 0.1 },
    emblem = "Interface\\Icons\\Achievement_Boss_Onyxia", emblemAlt = "Interface\\Icons\\INV_Misc_Head_Dragon_Black",
    ambient = "ember", burst = "fire",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenBlackrockSpire", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenBlackrockDepths", shade = { 0.08, 0.01, 0.06 } },
  },
  kodo = {
    cabinet = "cabinet_kodo", panel = "panel_kodo", led = "led_kodo", tile = "tile_kodo", spin = "spin_kodo", spinDown = "spin_kodo_down",
    tier = { 1, 0.8, 0.3 },
    ring = { 1, 0.7, 0.25 }, btn = { 0.42, 0.24, 0.08 }, lit = { 1, 0.85, 0.4 },
    warm = { 1, 0.88, 0.55 }, cold = { 0.55, 0.8, 0.35 }, ledCap = { 1, 0.82, 0.45 }, emblemGlow = { 1, 0.7, 0.2 },
    emblem = "Interface\\Icons\\Ability_Mount_Kodo_03", emblemAlt = "Interface\\Icons\\INV_Misc_Coin_17",
    ambient = "dust", burst = "gold",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenMaraudon", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenRazorfenDowns", alt2 = "Interface\\Glues\\LoadingScreens\\LoadScreenKalimdor", shade = { 0.08, 0.04, 0 } },
  },
  azshara = {
    cabinet = "cabinet_azshara", panel = "panel_azshara", led = "led_azshara", tile = "tile_azshara", spin = "spin_azshara", spinDown = "spin_azshara_down",
    tier = { 0.6, 0.8, 1 },
    ring = { 0.45, 0.7, 1 }, btn = { 0.14, 0.18, 0.45 }, lit = { 0.65, 0.85, 1 },
    warm = { 1, 0.88, 0.6 }, cold = { 0.6, 0.45, 1 }, ledCap = { 0.7, 0.85, 1 }, emblemGlow = { 0.5, 0.7, 1 },
    emblem = "Interface\\Icons\\Achievement_Boss_Azshara", emblemAlt = "Interface\\Icons\\Achievement_Character_Nightelf_Female",
    ambient = "bubble", burst = "arcane",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenWellOfEternity", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenBlackfathomDeeps", alt2 = "Interface\\Glues\\LoadingScreens\\LoadScreenKalimdor", shade = { 0.02, 0.03, 0.1 } },
  },
  vault = {
    cabinet = "cabinet_vault", panel = "panel_vault", led = "led_vault", tile = "tile_vault", spin = "spin_vault", spinDown = "spin_vault_down",
    tier = { 0.8, 0.92, 1 },
    ring = { 1, 0.6, 0.2 }, btn = { 0.36, 0.26, 0.16 }, lit = { 1, 0.85, 0.55 },
    warm = { 1, 0.75, 0.4 }, cold = { 0.7, 0.88, 1 }, ledCap = { 1, 0.8, 0.5 }, emblemGlow = { 0.7, 0.9, 1 },
    emblem = "Interface\\Icons\\INV_Misc_Gem_Diamond_02", emblemAlt = "Interface\\Icons\\INV_Ingot_03",
    ambient = "ember", burst = "coins",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenUldaman", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenBlackrockDepths", shade = { 0.06, 0.04, 0.02 } },
  },
  roulette = {
    cabinet = "cabinet_roulette", panel = "panel_roulette", led = "led_roulette", tile = "tile_roulette", spin = "spin_roulette", spinDown = "spin_roulette_down",
    tier = { 1, 0.8, 0.3 },
    ring = { 1, 0.3, 0.2 }, btn = { 0.4, 0.1, 0.08 }, lit = { 1, 0.6, 0.4 },
    warm = { 1, 0.8, 0.4 }, cold = { 0.3, 0.9, 0.5 }, ledCap = { 1, 0.7, 0.4 }, emblemGlow = { 1, 0.4, 0.2 },
    emblem = "Interface\\Icons\\INV_Misc_Coin_02", emblemAlt = "Interface\\Icons\\INV_Misc_Coin_01",
    ambient = "glint", burst = "coins",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenWailingCaverns", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenKalimdor", shade = { 0.08, 0.02, 0.01 } },
  },
  keno = {
    cabinet = "cabinet_keno", panel = "panel_keno", led = "led_keno", tile = "tile_keno", spin = "spin_keno", spinDown = "spin_keno_down",
    tier = { 0.5, 0.9, 1 },
    ring = { 0.4, 0.85, 1 }, btn = { 0.12, 0.25, 0.4 }, lit = { 0.6, 0.9, 1 },
    warm = { 1, 0.85, 0.4 }, cold = { 0.4, 0.8, 1 }, ledCap = { 0.6, 0.9, 1 }, emblemGlow = { 0.4, 0.8, 1 },
    emblem = "Interface\\Icons\\INV_Gizmo_01", emblemAlt = "Interface\\Icons\\Trade_Engineering",
    ambient = "bubble", burst = "arcane",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenGnomeregan", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenEasternKingdom", shade = { 0.01, 0.04, 0.08 } },
  },
  dice = {
    cabinet = "cabinet_dice", panel = "panel_dice", led = "led_dice", tile = "tile_dice", spin = "spin_dice", spinDown = "spin_dice_down",
    tier = { 1, 0.75, 0.3 },
    ring = { 1, 0.6, 0.2 }, btn = { 0.35, 0.2, 0.08 }, lit = { 1, 0.8, 0.45 },
    warm = { 1, 0.75, 0.35 }, cold = { 0.9, 0.5, 0.3 }, ledCap = { 1, 0.75, 0.4 }, emblemGlow = { 1, 0.6, 0.2 },
    emblem = "Interface\\Icons\\INV_Misc_Dice_02", emblemAlt = "Interface\\Icons\\INV_Misc_Dice_01",
    ambient = "dust", burst = "coins",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenBlackrockDepths", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenBlackrockSpire", shade = { 0.08, 0.03, 0.01 } },
  },
  blackjack = {
    cabinet = "cabinet_blackjack", panel = "panel_blackjack", led = "led_blackjack", tile = "tile_blackjack", spin = "spin_blackjack", spinDown = "spin_blackjack_down",
    tier = { 0.6, 1, 0.7 },
    ring = { 0.3, 0.9, 0.5 }, btn = { 0.08, 0.3, 0.16 }, lit = { 0.6, 1, 0.7 },
    warm = { 1, 0.84, 0.4 }, cold = { 0.4, 1, 0.6 }, ledCap = { 0.6, 1, 0.7 }, emblemGlow = { 0.4, 1, 0.5 },
    emblem = "Interface\\Icons\\INV_Misc_Ticket_Tarot_Furies", emblemAlt = "Interface\\Icons\\INV_Misc_Coin_02",
    ambient = "glint", burst = "coins",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenZulFarrak", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenStranglethorn", alt2 = "Interface\\Glues\\LoadingScreens\\LoadScreenKalimdor", shade = { 0.01, 0.06, 0.03 } },
  },
  firelands = {
    cabinet = "cabinet_firelands", panel = "panel_firelands", led = "led_firelands", tile = "tile_firelands", spin = "spin_firelands", spinDown = "spin_firelands_down",
    tier = { 1, 0.65, 0.25 },
    ring = { 1, 0.4, 0.1 }, btn = { 0.45, 0.12, 0.03 }, lit = { 1, 0.7, 0.3 },
    warm = { 1, 0.75, 0.3 }, cold = { 1, 0.35, 0.1 }, ledCap = { 1, 0.6, 0.25 }, emblemGlow = { 1, 0.4, 0.05 },
    emblem = "Interface\\Icons\\INV_Hammer_Unique_Sulfuras", emblemAlt = "Interface\\Icons\\Spell_Fire_Incinerate",
    ambient = "ember", burst = "fire",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenMoltenCore", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenFirelands", alt2 = "Interface\\Glues\\LoadingScreens\\LoadScreenBlackrockDepths", shade = { 0.1, 0.02, 0 } },
  },
  plinko = {
    cabinet = "cabinet_plinko", panel = "panel_plinko", led = "led_plinko", tile = "tile_plinko", spin = "spin_plinko", spinDown = "spin_plinko_down",
    tier = { 1, 0.82, 0.35 },
    ring = { 0.7, 0.35, 1 }, btn = { 0.3, 0.1, 0.45 }, lit = { 0.85, 0.6, 1 },
    warm = { 1, 0.82, 0.35 }, cold = { 0.6, 0.4, 1 }, ledCap = { 0.85, 0.6, 1 }, emblemGlow = { 0.7, 0.35, 1 },
    emblem = "Interface\\Icons\\INV_Misc_Ticket_Darkmoon_01", emblemAlt = "Interface\\Icons\\INV_Misc_Orb_05",
    ambient = "confetti", burst = "arcane",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenDarkmoonIsland", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenDarkmoonIsland_ClassicLogo", alt2 = "Interface\\Glues\\LoadingScreens\\LoadScreenEasternKingdom", shade = { 0.06, 0, 0.1 } },
  },
  lunar = {
    cabinet = "cabinet_lunar", panel = "panel_lunar", led = "led_lunar", tile = "tile_lunar", spin = "spin_lunar", spinDown = "spin_lunar_down",
    tier = { 1, 0.82, 0.3 },
    ring = { 1, 0.3, 0.15 }, btn = { 0.5, 0.08, 0.05 }, lit = { 1, 0.7, 0.4 },
    warm = { 1, 0.8, 0.35 }, cold = { 0.6, 0.7, 1 }, ledCap = { 1, 0.75, 0.4 }, emblemGlow = { 1, 0.35, 0.15 },
    emblem = "Interface\\Icons\\INV_Misc_LuckyMoneyEnvelope", emblemAlt = "Interface\\Icons\\INV_Misc_ElvenCoins",
    ambient = "wisp", burst = "gold",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenHyjal", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenDireMaul", alt2 = "Interface\\Glues\\LoadingScreens\\LoadScreenKalimdor", shade = { 0.06, 0.01, 0.02 } },
  },
  smokywood = {
    cabinet = "cabinet_smokywood", panel = "panel_smokywood", led = "led_smokywood", tile = "tile_smokywood", spin = "spin_smokywood", spinDown = "spin_smokywood_down",
    tier = { 1, 0.85, 0.4 },
    ring = { 0.95, 0.25, 0.25 }, btn = { 0.45, 0.06, 0.08 }, lit = { 1, 0.6, 0.6 },
    warm = { 1, 0.85, 0.5 }, cold = { 0.4, 0.9, 0.5 }, ledCap = { 1, 0.7, 0.7 }, emblemGlow = { 1, 0.3, 0.3 },
    emblem = "Interface\\Icons\\INV_Holiday_Christmas_Present_01", emblemAlt = "Interface\\Icons\\INV_Misc_Gift_01",
    ambient = "snow", burst = "frost",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenWintergrasp", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenPvPBattleground", alt2 = "Interface\\Glues\\LoadingScreens\\LoadScreenEasternKingdom", shade = { 0.02, 0.04, 0.08 } },
  },
  arena = {
    cabinet = "cabinet_arena", panel = "panel_arena", led = "led_arena", tile = "tile_arena", spin = "spin_arena", spinDown = "spin_arena_down",
    tier = { 1, 0.75, 0.3 },
    ring = { 1, 0.6, 0.2 }, btn = { 0.42, 0.2, 0.06 }, lit = { 1, 0.78, 0.35 },
    warm = { 1, 0.82, 0.45 }, cold = { 0.4, 0.6, 1 }, ledCap = { 1, 0.82, 0.5 }, emblemGlow = { 1, 0.5, 0.15 },
    emblem = "Interface\\Icons\\INV_Gauntlets_10", emblemAlt = "Interface\\Icons\\INV_Gauntlets_04",
    ambient = "dust", burst = "blood",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenNagrandArenaBattlegrounds", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenRuinsofLordaeronBattlegrounds", alt2 = "Interface\\Glues\\LoadingScreens\\LoadScreenZulGurub", shade = { 0.06, 0.03, 0.01 } },
  },
  pit = {
    cabinet = "cabinet_pit", panel = "panel_pit", led = "led_pit", tile = "tile_pit", spin = "spin_pit", spinDown = "spin_pit_down",
    tier = { 1, 0.6, 0.25 },
    ring = { 1, 0.45, 0.15 }, btn = { 0.4, 0.16, 0.05 }, lit = { 1, 0.75, 0.4 },
    warm = { 1, 0.7, 0.3 }, cold = { 0.9, 0.4, 0.25 }, ledCap = { 1, 0.7, 0.35 }, emblemGlow = { 1, 0.4, 0.15 },
    emblem = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", emblemAlt = "Interface\\Icons\\INV_Misc_Dice_01",
    ambient = "dust", burst = "coins",
    art = { path = "Interface\\Glues\\LoadingScreens\\LoadScreenTanaris", alt = "Interface\\Glues\\LoadingScreens\\LoadScreenZulFarrak", alt2 = "Interface\\Glues\\LoadingScreens\\LoadScreenKalimdor", shade = { 0.08, 0.04, 0.01 } },
  },
}
UI.SKINS = SKINS

-- The machines other than the kettles: game id -> the UI table their file builds.
function UI:Stage(id)
  local m = MACHINE[id]
  return m and self[m.field]
end

-- The option a spin carries for the current game: the Blood Hoard pick or the Rainbow Catch mode.
function UI:SpinOpt(override)
  if self.game == "boars" then return self:BoarPick() end
  if self.game == "murlocs" then return override or self:FishMode() end
  if self.game == "winds" then return override or self:WindsMode() end
  if self.game == "treats" then return override or "base" end
  if self.game == "faire" then return override or self:FaireMode() end
  if self.game == "heist" then return override or self:HeistMode() end
  if self.game == "crew" then return override or self:CrewMode() end
  if self.game == "anubis" then return override or "base" end
  if self.game == "wanted" then return override or "base" end
  if self.game == "booty" then return override or self:BootyMode() end
  if self.game == "roulette" then return override or self:RouletteMode() end
  if self.game == "keno" then return override or self:KenoMode() end
  if self.game == "dice" then return override or self:DiceMode() end
  if self.game == "blackjack" then return "" end
  if self.game == "firelands" then return override or self:FirelandsMode() end
  if self.game == "smokywood" then return override or "base" end
  if self.game == "plinko" then return override or self:PlinkoMode() end
  if self.game == "arena" then return override or self:ArenaMode() end
  return nil
end

function UI:ApplySkin(id)
  local k = SKINS[id] or SKINS.kettles
  self.skin = k
  self.cabinet:SetTexture(T(k.cabinet))
  self.cabinet:SetVertexColor(1, 1, 1)
  -- the first loading screen this client has: path, alt, alt2
  local art, artPath = k.art, nil
  if art then
    for _, p in ipairs({ art.path, art.alt, art.alt2 }) do
      if FX.Exists(p) then artPath = p break end
    end
    if not artPath then art = nil end
  end
  self.cabArt:SetShown(art and true or false)
  self.cabShade:SetShown(art and true or false)
  if art then
    local c = art.coords or { 0.22, 0.78, 0, 1 }
    self.cabArt:SetTexture(artPath)
    self.cabArt:SetTexCoord(c[1], c[2], c[3], c[4])
    self.cabArt:SetVertexColor(1, 1, 1)
    self.cabArt:SetAlpha(art.alpha or 0.9)
    local sc = art.shade or { 0, 0, 0 }
    self.cabShade:SetVertexColor(sc[1], sc[2], sc[3])
  end
  self.marqueeBg:SetTexture(T(k.panel))
  self.idleBg:SetTexture(T(k.panel))
  self.marqueeMoon:SetShown(id == "wolves" or id == "worgen")
  for side = 1, 2 do
    local e = self.emblems[side]
    e.plate:SetTexture(T(k.tile))
    e.icon:SetTexture(FX.Icon({ k.emblem, k.emblemAlt }))
    e.glow:SetVertexColor(k.emblemGlow[1], k.emblemGlow[2], k.emblemGlow[3])
  end
  local b = self.spinButton
  b:SetNormalTexture(T(k.spin))
  b:SetPushedTexture(T(k.spinDown))
  b.ring:SetVertexColor(k.ring[1], k.ring[2], k.ring[3])
  self:PaintControls(k)
  self.windowGlow:SetVertexColor(1, 0.55, 0.1)
end

local MARQUEE = {
  kettles = { top = "|cffffd100Gallywix's|r  |cffff7a1aSuper Flaming|r", title = "|cffffd24aGOBLIN GUMBO KETTLES|r", glow = { 1, 0.35, 0.05 } },
  wolves = { top = "|cffc0e8ffDrek'thar's|r", title = "|cffd8f0ffSPIRIT WOLVES|r", glow = { 0.3, 0.6, 1 } },
  worgen = { top = "|cffd0e8d8Genn Greymane's|r", title = "|cffc8ffd8GILNEAS MOONRAGE|r", glow = { 0.35, 0.8, 0.5 } },
  faire = { top = "|cffffd8f0Silas Darkmoon's|r", title = "|cffff80e0FAIRE SWEETS|r", glow = { 0.9, 0.3, 0.9 } },
  bass = { top = "|cffd0f0ffNat Pagle's|r", title = "|cff60d8ffBIG SPLASH|r", glow = { 0.2, 0.7, 1 } },
  heist = { top = "|cffe8d8ffRavenholdt's|r", title = "|cffffd34aGOLDEN HEIST|r", glow = { 1, 0.75, 0.2 } },
  crew = { top = "|cffd8f4ffKel'Thuzad's|r", title = "|cff80ff90PLAGUE CREW|r", glow = { 0.35, 1, 0.5 } },
  anubis = { top = "|cfff0d8a0Ahn'Qiraj's|r", title = "|cffffd27aHAND OF THE ANUBISATH|r", glow = { 1, 0.7, 0.25 } },
  boars = { top = "|cfff0d0a0Charlga Razorflank's|r", title = "|cffff4050BLOOD HOARD|r", glow = { 1, 0.12, 0.15 } },
  murlocs = { top = "|cffa0fff0Old Murk-Eye's|r", title = "|cff60ffe0RAINBOW CATCH|r", glow = { 0.2, 0.9, 0.8 } },
  winds = { top = "|cffc8d4ffAl'Akir's|r", title = "|cffd8e0ffFOUR WINDS|r", glow = { 0.45, 0.5, 1 } },
  treats = { top = "|cffffc080The Horseman's|r", title = "|cffff9a30HALLOW'S TREATS|r", glow = { 1, 0.5, 0.1 } },
  wanted = { top = "|cffffd8a0Westfall's|r", title = "|cffff6040MOST WANTED|r", glow = { 1, 0.35, 0.15 } },
  booty = { top = "|cffffd0e0Fully Loaded|r", title = "|cffff80b0BOOTY BAY BOYS|r", glow = { 1, 0.4, 0.7 } },
  onyxia = { top = "|cffd8b0ffLady Katrana's|r", title = "|cffff8030ONYXIA'S HOARD|r", glow = { 1, 0.4, 0.1 } },
  kodo = { top = "|cffffe0a0Cairne Bloodhoof's|r", title = "|cffffd040MULGORE GOLD|r", glow = { 1, 0.7, 0.2 } },
  azshara = { top = "|cffc8b0ffZin-Azshari's|r", title = "|cff80c8ffQUEEN AZSHARA|r", glow = { 0.35, 0.6, 1 } },
  vault = { top = "|cffffd0a0The Ironforge Mint's|r", title = "|cffd8ecffIRONFORGE VAULT|r", glow = { 1, 0.6, 0.2 } },
  roulette = { top = "|cffffc080Gazlowe's|r", title = "|cffff5040STEAMWHEEDLE ROULETTE|r", glow = { 1, 0.3, 0.15 } },
  keno = { top = "|cffa0e0ffMekkatorque's|r", title = "|cff60d0ffTINKER TOWN KENO|r", glow = { 0.3, 0.75, 1 } },
  dice = { top = "|cffffd0a0Plugger Spazzring's|r", title = "|cffffa030GRIM GUZZLER DICE|r", glow = { 1, 0.55, 0.15 } },
  blackjack = { top = "|cffd0ffd8Baron Revilgaz's|r", title = "|cff60e080UNDERMINE BLACKJACK|r", glow = { 0.3, 1, 0.5 } },
  firelands = { top = "|cffffc080Ragnaros's|r", title = "|cffff6020FIRELANDS 1000|r", glow = { 1, 0.35, 0.05 } },
  plinko = { top = "|cffd8b0ffRinling's|r", title = "|cffffd060DARKMOON DROP|r", glow = { 0.7, 0.35, 1 } },
  lunar = { top ="|cffa0c0ffThe Elders'|r", title = "|cffff6040LUNAR FORTUNES|r", glow = { 1, 0.3, 0.15 } },
  arena = { top = "|cffffe0a0Short John Mithril's|r", title = "|cffff5030GURUBASHI BRAWL|r", glow = { 1, 0.55, 0.15 } },
  pit = { top = "|cffffe0a0Marin Noggenfogger's|r", title = "|cffff6a20GADGETZAN DEATHROLL|r", glow = { 1, 0.4, 0.1 } },
  smokywood = { top = "|cffd0ffd8Greatfather Winter's|r", title = "|cffff5050SMOKYWOOD SWEETS 1000|r", glow = { 1, 0.25, 0.25 } },
}

-- Leave a finished replay: the LEDs go back to your own table.
function UI:EndReplayView()
  local r = self.replay
  if not r then return end
  self.replay, self.replayDone = nil, nil
  -- leaving a watched seat's spin by using the machine yourself (your own spin, a bet,
  -- another game) stops watching, so their next spin can't take the machine back
  if r.watch and ns.HouseWatching and ns.Lobby and ns.Lobby.StopWatch then ns.Lobby:StopWatch() end
  self.creditLED.cap:SetText("CREDIT")
  self.betLED.cap:SetText("BET")
  if ns.Lobby and ns.Lobby.spinCheck and ns.Lobby.spinCheck:IsShown() then
    ns.Lobby.spinCheckClosing = true
    ns.Lobby.spinCheck:Hide()
    ns.Lobby.spinCheckClosing = nil
  end
  self:Refresh()
end

function UI:SetGame(id)
  if not ns.IsGame(id) or (id ~= "kettles" and not self:Stage(id)) then id = "kettles" end
  local follow = ns.db and ns.db.payPinned and self.game and self:ShownPaytable()
  self.game = id
  if ns.db then ns.db.game = id end
  local m = MARQUEE[id]
  self.marqueeTop:SetText(m.top)
  self.title:SetText(m.title)
  self.marqueeGlow:SetVertexColor(m.glow[1], m.glow[2], m.glow[3])
  self:ApplySkin(id)
  local k = id == "kettles"
  self.jackpotRow:SetShown(k)
  self.window:SetShown(k)
  self.topRow:SetShown(k)
  if not k then
    for b = 1, 2 do self.boards[b].frame:Hide() end
    self.wheel:Hide()
  end
  for _, mm in ipairs(UI.MACHINES) do
    local st = self:Stage(mm.id)
    if st then
      st.stage:SetShown(id == mm.id)
      if st.paytable:IsShown() then st.paytable:Hide() end
    end
  end
  local win = k and self.window or self:Stage(id).window
  self.overlay:ClearAllPoints()
  self.overlay:SetPoint("TOPLEFT", win, "TOPLEFT", -16, k and 60 or 26)
  self.overlay:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 16, -20)
  if self.paytable:IsShown() then self.paytable:Hide() end
  if ns.Models then ns.Models.HostSet(self) end
  self:Refresh()
  -- a pinned paytable follows you to the next game
  if follow and self.game == id then self:TogglePaytable() end
end

function UI:NextGame()
  if self.playing or self.awaiting then return end
  local s = S()
  if s and s.pending then return end
  local order, i = ns.GAME_ORDER, 1
  for k = 1, #order do if order[k] == self.game then i = k end end
  self:EndReplayView()
  self:SetGame(order[i % #order + 1])
  -- the last game's win line does not follow you to the next machine
  if self.status then self.status:SetText("") end
  FX.Sound("whoosh")
  FX.Voice(self.game, "hello", true)
end

function UI:BuildMarquee(parent)
  local m = CreateFrame("Frame", nil, parent)
  m:SetSize(FRAME_W - 40, 74)
  m:SetPoint("TOP", 0, -14)
  local bg = tex(m, "BACKGROUND", "panel")
  bg:SetAllPoints()
  self.marqueeBg = bg
  local moon = tex(m, "BORDER", "moon", nil, 1)
  moon:SetSize(86, 86)
  moon:SetPoint("CENTER", 0, 2)
  moon:SetAlpha(0.28)
  moon:Hide()
  self.marqueeMoon = moon
  self.emblems = {}
  for side = 1, 2 do
    local e = CreateFrame("Frame", nil, m)
    e:SetSize(46, 46)
    e:SetPoint("CENTER", m, side == 1 and "LEFT" or "RIGHT", side == 1 and 44 or -44, -1)
    e.glow = tex(e, "BACKGROUND", "glow", "ADD")
    e.glow:SetPoint("CENTER")
    e.glow:SetSize(90, 90)
    e.plate = tex(e, "BORDER", "tile")
    e.plate:SetAllPoints()
    e.icon = tex(e, "ARTWORK")
    e.icon:SetPoint("TOPLEFT", 4, -4)
    e.icon:SetPoint("BOTTOMRIGHT", -4, 4)
    e.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    self.emblems[side] = e
  end
  local glow = tex(m, "BORDER", "glow", "ADD")
  glow:SetPoint("CENTER")
  glow:SetSize(FRAME_W - 60, 90)
  glow:SetVertexColor(1, 0.35, 0.05)
  glow:SetAlpha(0.35)
  self.marqueeGlow = glow

  local top = text(m, MORPH, 13, "OUTLINE")
  top:SetPoint("TOP", 0, -12)
  self.marqueeTop = top
  local title = text(m, MORPH, 27, "THICKOUTLINE")
  title:SetPoint("TOP", top, "BOTTOM", 0, -2)
  self.title = title

  local n = 22
  for edge = 1, 2 do
    for i = 1, n do
      local b = {}
      local x = 14 + (i - 1) * ((FRAME_W - 68) / (n - 1))
      local y = edge == 1 and -4 or -70
      b.glow = tex(m, "OVERLAY", "glow", "ADD", 1)
      b.glow:SetSize(20, 20)
      b.glow:SetPoint("CENTER", m, "TOPLEFT", x, y)
      b.bulb = tex(m, "OVERLAY", "bulb", nil, 2)
      b.bulb:SetSize(9, 9)
      b.bulb:SetPoint("CENTER", m, "TOPLEFT", x, y)
      b.i = edge == 1 and i or (n * 2 - i + 1)
      b.warm = (i % 2 == 0)
      self.bulbs[#self.bulbs + 1] = b
    end
  end
  self.lightPhase = 0
  self.lightMode = "idle"

  self.subtitle = text(parent, FRIZ, 10, "OUTLINE")
  self.subtitle:SetPoint("TOP", m, "BOTTOM", 0, -3)
end

function UI:BuildJackpots(parent)
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(GRID_W + 40, 34)
  row:SetPoint("TOP", 0, -106)
  self.jackpotRow = row
  local w = (GRID_W + 40 - 18) / 4
  local how = {
    MINI = "Shown on Pots, Kettles and Hot Sauce.",
    MINOR = "Shown on Pots, Kettles and Hot Sauce.",
    MAJOR = "Shown on Pots and Kettles, or won on the Trade Prince Wheel.",
    GRAND = "Light all five G-R-A-N-D flames on a board, or win it on the Trade Prince Wheel.",
  }
  for i, key in ipairs(E.JACKPOT_ORDER) do
    local j = CreateFrame("Frame", nil, row)
    j:SetSize(w, 34)
    j:SetPoint("LEFT", (i - 1) * (w + 6), 0)
    j:SetClipsChildren(true)
    local col = JP_COLORS[key]
    j.bg = tex(j, "BACKGROUND", "plaque")
    j.bg:SetAllPoints()
    j.bg:SetVertexColor(col[1], col[2], col[3])
    j.name = text(j, MORPH, 10, "OUTLINE")
    j.name:SetPoint("TOP", 0, -3)
    j.name:SetText(key)
    j.name:SetTextColor(col[1], col[2], col[3])
    j.value = text(j, LEDF, 14, "OUTLINE")
    j.value:SetPoint("BOTTOM", 0, 4)
    j.sweep = tex(j, "OVERLAY", "sweep", "ADD", 6)
    j.sweep:SetSize(60, 34)
    j.sweep:SetAlpha(0.5)
    j.flash = tex(j, "OVERLAY", "glow", "ADD", 7)
    j.flash:SetAllPoints()
    j.flash:SetVertexColor(col[1], col[2], col[3])
    j.flash:SetAlpha(0)
    j.phase = i * 0.7
    j:EnableMouse(true)
    tooltip(j, key .. " JACKPOT", ("Fixed at %dx your bet. %s"):format(E.JACKPOTS[key], how[key]))
    self.jackpots[key] = j
  end
end

function UI:BuildReelWindow(parent)
  local win = CreateFrame("Frame", nil, parent)
  win:SetSize(GRID_W + 20, VIS_H + 20)
  win:SetPoint("TOP", 0, -218)
  self.window = win
  local back = tex(win, "BACKGROUND", nil)
  back:SetColorTexture(0.02, 0.01, 0.005, 1)
  back:SetAllPoints()
  local glow = tex(win, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -26, 26)
  glow:SetPoint("BOTTOMRIGHT", 26, -26)
  glow:SetVertexColor(1, 0.55, 0.1)
  glow:SetAlpha(0.55)
  self.windowGlow = glow
  local frame = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetPoint("TOPLEFT", -4, 4)
  frame:SetPoint("BOTTOMRIGHT", 4, -4)
  if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
  frame:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 })
  frame:SetFrameLevel(win:GetFrameLevel() + 12)

  local grid = CreateFrame("Frame", nil, win)
  grid:SetSize(GRID_W, VIS_H)
  grid:SetPoint("CENTER")
  self.grid = grid
  for r = 1, 5 do self.reels[r] = newReel(grid, r) end

  local glass = CreateFrame("Frame", nil, win)
  glass:SetAllPoints(grid)
  glass:SetFrameLevel(grid:GetFrameLevel() + 8)
  local shade = tex(glass, "OVERLAY", "shade", nil, 0)
  shade:SetAllPoints()
  shade:SetAlpha(0.75)
  local gloss = tex(glass, "OVERLAY", "gloss", "ADD", 1)
  gloss:SetAllPoints()

  -- Gallywix filling his reel (the wild nudge)
  for r = 1, 5 do
    local w = CreateFrame("Frame", nil, win)
    w:SetSize(CELL + 6, VIS_H)
    w:SetPoint("CENTER", grid, "TOPLEFT", (r - 1) * SYM_H + CELL / 2, -VIS_H / 2)
    w:SetFrameLevel(grid:GetFrameLevel() + 6)
    w:SetClipsChildren(true)
    w.bg = tex(w, "BACKGROUND", "reelbg")
    w.bg:SetAllPoints()
    w.bg:SetVertexColor(1, 0.8, 0.3)
    w.glow = tex(w, "BORDER", "glow", "ADD")
    w.glow:SetPoint("CENTER")
    w.glow:SetSize(CELL * 2, VIS_H)
    w.glow:SetVertexColor(1, 0.75, 0.2)
    w.icon = tex(w, "ARTWORK")
    w.icon:SetSize(CELL + 4, CELL + 4)
    w.icon:SetPoint("CENTER")
    w.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    w.title = text(w, MORPH, 20, "THICKOUTLINE")
    w.title:SetPoint("TOP", 0, -10)
    w.title:SetText("|cffffd100WILD|r")
    w.sub = text(w, MORPH, 13, "THICKOUTLINE")
    w.sub:SetPoint("BOTTOM", 0, 10)
    w.sub:SetText("|cffffd100GALLYWIX|r")
    w:Hide()
    self.reels[r].wild = w
  end
end

function UI:BuildTopRow(parent)
  local top = CreateFrame("Frame", nil, parent)
  top:SetAllPoints(parent)
  self.topRow = top

  -- The three Pots above reels 2-4. Their heat is presentation only.
  for i = 1, 3 do
    local pot = E.POTS[i]
    local col = pot.color
    local p = CreateFrame("Frame", nil, top)
    p:SetSize(CELL + 4, 66)
    p:SetPoint("BOTTOM", self.grid, "TOPLEFT", i * SYM_H + CELL / 2, 16)
    p.heat = tex(p, "BACKGROUND", "glow", "ADD")
    p.heat:SetPoint("BOTTOM", 0, -6)
    p.heat:SetSize(90, 70)
    p.heat:SetVertexColor(col[1], col[2], col[3])
    p.heat:SetAlpha(0)
    local h = CreateFrame("Frame", nil, p)
    h:SetSize(42, 42)
    h:SetPoint("CENTER", 0, 8)
    p.holder = h
    p.plate = tex(h, "BORDER", "tile")
    p.plate:SetAllPoints()
    p.plate:SetVertexColor(col[1], col[2], col[3])
    p.icon = tex(h, "ARTWORK")
    p.icon:SetPoint("TOPLEFT", 4, -4)
    p.icon:SetPoint("BOTTOMRIGHT", -4, 4)
    p.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    p.icon:SetTexture(FX.Icon(E.Symbols[pot.sym].icons))
    p.name = text(p, FRIZ, 8, "OUTLINE")
    p.name:SetPoint("BOTTOM", 0, 2)
    p.name:SetText(pot.name)
    p.name:SetTextColor(col[1], col[2], col[3])
    p.level, p.emit = 0, 0
    p:EnableMouse(true)
    tooltip(p, pot.name .. " Pot", "Feature: " .. pot.desc .. ".\n1-3 Pots may trigger Stack 'N' Heat, 4+ always do, and so do exactly 3 of one colour. Every colour that lands joins the feature.")
    self.pots[i] = p
  end

  -- Gallywix (above reel 1)
  local m = CreateFrame("Frame", nil, top)
  m:SetSize(CELL + 4, 66)
  m:SetPoint("BOTTOM", self.grid, "TOPLEFT", CELL / 2, 16)
  local mh = CreateFrame("Frame", nil, m)
  mh:SetSize(46, 46)
  mh:SetPoint("CENTER", 0, 8)
  m.holder = mh
  m.glow = tex(mh, "BACKGROUND", "glow", "ADD")
  m.glow:SetPoint("CENTER")
  m.glow:SetSize(100, 100)
  m.glow:SetVertexColor(1, 0.8, 0.2)
  m.glow:SetAlpha(0)
  m.plate = tex(mh, "BORDER", "tile")
  m.plate:SetAllPoints()
  m.plate:SetVertexColor(1, 0.85, 0.35)
  m.icon = tex(mh, "ARTWORK")
  m.icon:SetPoint("TOPLEFT", 4, -4)
  m.icon:SetPoint("BOTTOMRIGHT", -4, 4)
  m.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  m.icon:SetTexture(FX.Icon(E.Symbols[E.WILD].icons))
  m.name = text(m, FRIZ, 8, "OUTLINE")
  m.name:SetPoint("BOTTOM", 0, 2)
  m.name:SetText("|cffffd100Gallywix|r")
  m:EnableMouse(true)
  tooltip(m, "Gallywix", "Wild on reels 2, 3 and 4. When he's part of a win he nudges to fill his whole reel.")
  self.mascot = m

  -- Info panel (above reel 5)
  local fp = CreateFrame("Frame", nil, top)
  fp:SetSize(CELL + 10, 66)
  fp:SetPoint("BOTTOM", self.grid, "TOPLEFT", 4 * SYM_H + CELL / 2, 16)
  fp.bg = tex(fp, "BACKGROUND", "panel")
  fp.bg:SetAllPoints()
  fp.title = text(fp, MORPH, 10, "OUTLINE")
  fp.title:SetPoint("TOP", 0, -8)
  fp.title:SetText("|cffffd100MAX WIN|r")
  fp.value = text(fp, MORPH, 17, "THICKOUTLINE")
  fp.value:SetPoint("CENTER", 0, -3)
  fp.value:SetText("|cffffffff5000x|r")
  fp.sub = text(fp, FRIZ, 8, "OUTLINE")
  fp.sub:SetPoint("BOTTOM", 0, 7)
  fp.sub:SetText("243 WAYS")
  self.featurePanel = fp
end

function UI:BuildBoards(parent)
  for k = 1, 2 do
    local b = newBoard(parent)
    b.frame:SetFrameLevel(self.window:GetFrameLevel() + 30)
    self.boards[k] = b
  end
end

-- Lay out 1 board over the reels, or 2 side by side at 60%.
function UI:ShowBoards(n, bet)
  for k = 1, 2 do
    local b = self.boards[k]
    b:Reset(bet)
    b.frame:ClearAllPoints()
    if k <= n then
      if n == 1 then
        b.frame:SetScale(1)
        b.frame:SetPoint("TOPLEFT", self.grid, "TOPLEFT", -PAD, PAD + FLAME_H)
        b.label:SetText("")
      else
        local s = 0.6
        b.frame:SetScale(s)
        local dx = (BOARD_W / 2 + 10 / s) * (k == 1 and -1 or 1)
        b.frame:SetPoint("CENTER", self.window, "CENTER", dx, 0)
        b.label:SetText("FEATURE " .. k)
      end
      b.frame:SetAlpha(0)
      b.frame:Show()
      FX.Fade(b.frame, 0, 1, 0.3)
    else
      b.frame:Hide()
    end
  end
  self.topRow:Hide()
  self.status:ClearAllPoints()
  self.status:SetPoint("BOTTOM", self.window, "TOP", 0, 44)
end

function UI:HideBoards()
  for k = 1, 2 do
    local f = self.boards[k].frame
    if f:IsShown() then FX.Fade(f, 1, 0, 0.3, function() f:Hide() end) end
  end
  self.topRow:Show()
  self.status:ClearAllPoints()
  self.status:SetPoint("TOP", self.window, "BOTTOM", 0, -12)
end

-- The control bar: one layout on every machine, painted in each machine's
-- colours by ApplySkin (flat app chrome around the machine's own spin button).
function UI:BuildLEDs(parent)
  local BW = GRID_W + 40
  local bar = CreateFrame("Frame", nil, parent)
  bar:SetSize(BW, 50)
  bar:SetPoint("TOP", self.window, "BOTTOM", 0, -32)
  self.ledBar = bar
  bar.bg = box(bar, "BACKGROUND", "ui_round", 12)
  bar.ring = box(bar, "BORDER", "ui_ring", 12)
  local w3 = BW / 3
  local function led(label, i)
    local p = CreateFrame("Frame", nil, bar)
    p:SetSize(w3, 50)
    p:SetPoint("LEFT", (i - 1) * w3, 0)
    if i > 1 then
      local d = p:CreateTexture(nil, "ARTWORK")
      d:SetColorTexture(1, 1, 1, 0.08)
      d:SetSize(1, 30)
      d:SetPoint("LEFT", 0, 0)
    end
    p.cap = p:CreateFontString(nil, "OVERLAY")
    p.cap:SetFont(BODY_B, 8, "")
    p.cap:SetPoint("TOP", 0, -8)
    p.cap:SetText(label)
    p.value = p:CreateFontString(nil, "OVERLAY")
    p.value:SetFont(DISP, 15, "")
    p.value:SetShadowOffset(0, -1)
    p.value:SetShadowColor(0, 0, 0, 0.8)
    p.value:SetPoint("BOTTOM", 0, 9)
    p.value:SetTextColor(0.97, 0.95, 0.9)
    return p
  end
  self.creditLED = led("CREDIT", 1)
  self.betLED = led("BET", 2)
  self.winLED = led("WIN", 3)
  self.winLED:EnableMouse(true)
  self.winLED:SetScript("OnEnter", function(p)
    GameTooltip:SetOwner(p, "ANCHOR_TOP")
    GameTooltip:AddLine("Win", 1, 0.82, 0)
    GameTooltip:AddLine("What this spin paid. In a bonus it counts the whole feature and stays up until your next spin.", 0.8, 0.8, 0.8, true)
    local last = UI.lastBonus and UI.lastBonus[UI.game]
    if last then
      GameTooltip:AddLine(" ")
      GameTooltip:AddDoubleLine("Last bonus here", ns.Money(last.win), 0.8, 0.8, 0.8, 1, 1, 1)
      GameTooltip:AddDoubleLine("Bet", ns.Money(last.bet), 0.6, 0.6, 0.6, 0.8, 0.8, 0.8)
      if last.cost and last.cost > last.bet then
        GameTooltip:AddDoubleLine("Paid (bought)", ns.Money(last.cost), 0.6, 0.6, 0.6, 0.8, 0.8, 0.8)
      end
    end
    GameTooltip:Show()
  end)
  self.winLED:SetScript("OnLeave", function() GameTooltip:Hide() end)
  self.betDown = pill(self.betLED, "-", 24, 24, function() UI:ChangeBet(-1) end, nil, 13)
  self.betDown:SetPoint("LEFT", 10, -4)
  self.betUp = pill(self.betLED, "+", 24, 24, function() UI:ChangeBet(1) end, nil, 13)
  self.betUp:SetPoint("RIGHT", -10, -4)

  self.status = text(parent, FRIZ, 11, "OUTLINE")
  self.status:SetPoint("TOP", self.window, "BOTTOM", 0, -12)
  self.status:SetWidth(BW)
  -- one line only: a long win list must never spill into the credit panel
  if self.status.SetWordWrap then self.status:SetWordWrap(false) end
end

function UI:BuildControls(parent)
  local c = CreateFrame("Frame", nil, parent)
  c:SetSize(GRID_W + 40, 92)
  c:SetPoint("TOP", self.ledBar, "BOTTOM", 0, -6)
  self.controls = c

  local BW, BH, G = 100, 30, 6
  local function btn(label, row, colm, onClick)
    local b = pill(c, label, BW, BH, onClick, nil, 11)
    b:SetPoint("TOPLEFT", (colm - 1) * (BW + G), -8 - (row - 1) * (BH + 8))
    return b
  end
  self.maxBtn = btn("MAX BET", 1, 1, function() UI:MaxBet() end)
  self.autoBtn = btn("AUTO", 1, 2, function() UI:CycleAuto() end)
  tooltip(self.autoBtn, "Auto Spin", "Click to cycle 10 / 25 / 50 / 100 spins. Stops when a feature triggers or you click STOP.")
  self.turboBtn = btn("TURBO", 1, 3, function()
    ns.db.turbo = not ns.db.turbo
    UI:Refresh()
  end)
  self.soundBtn = btn("SOUND", 2, 1, function()
    ns.db.mute = not ns.db.mute
    UI:Refresh()
  end)
  self.payBtn = btn("PAYTABLE", 2, 2, function() UI:TogglePaytable() end)
  self.gameBtn = btn("NEXT GAME", 2, 3, function() UI:NextGame() end)
  tooltip(self.gameBtn, "Next Game", "Step to the next machine on the floor. Same table, same balance.")

  -- the machine's own spin button, in a ring of its colour
  local b = CreateFrame("Button", nil, c)
  b:SetSize(88, 88)
  b:SetPoint("RIGHT", -10, 0)
  b:SetNormalTexture(T("spin"))
  b:SetPushedTexture(T("spin_down"))
  b:SetDisabledTexture(T("spin_off"))
  local ring = tex(b, "BACKGROUND", "glow", "ADD")
  ring:SetPoint("CENTER")
  ring:SetSize(150, 150)
  ring:SetVertexColor(1, 0.45, 0.05)
  b.ring = ring
  b.halo = b:CreateTexture(nil, "OVERLAY")
  b.halo:SetTexture(T("ui_circlering"))
  b.halo:SetSize(98, 98)
  b.halo:SetPoint("CENTER")
  b.label = b:CreateFontString(nil, "OVERLAY", nil, 2)
  b.label:SetFont(DISP_B, 18, "")
  b.label:SetShadowOffset(1, -2)
  b.label:SetShadowColor(0, 0, 0, 0.9)
  b.label:SetPoint("CENTER", 0, 1)
  b:SetScript("OnClick", function() UI:OnSpinClicked() end)
  b:SetScript("OnMouseDown", function(self) if self:IsEnabled() then self.label:SetPoint("CENTER", 1, -1) end end)
  b:SetScript("OnMouseUp", function(self) self.label:SetPoint("CENTER", 0, 1) end)
  self.spinButton = b
end

function UI:BuildBottom(parent)
  local bot = CreateFrame("Frame", nil, parent)
  bot:SetSize(GRID_W + 40, 64)
  bot:SetPoint("BOTTOM", 0, 14)
  self.bottom = bot

  self.fairText = bot:CreateFontString(nil, "OVERLAY")
  self.fairText:SetFont(BODY, 9, "")
  self.fairText:SetShadowOffset(0, -1)
  self.fairText:SetPoint("BOTTOM", 0, 2)

  local dep = CreateFrame("Frame", nil, bot)
  dep:SetAllPoints()
  self.depositPanel = dep
  local dl = dep:CreateFontString(nil, "OVERLAY")
  dl:SetFont(BODY_B, 10, "")
  dl:SetShadowOffset(0, -1)
  dl:SetPoint("TOPLEFT", 4, -9)
  dl:SetText("DEPOSIT")
  dl:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
  self.depositLabel = dl
  self.depositBoxes = {}
  self.depositRings = {}
  local prev = dl
  for i, unit in ipairs({ "g", "s", "c" }) do
    local eb = CreateFrame("EditBox", nil, dep)
    eb:SetSize(i == 1 and 52 or 26, 22)
    eb:SetAutoFocus(false)
    eb:SetNumeric(true)
    eb:SetMaxLetters(i == 1 and 6 or 2)
    eb:SetFont(BODY_SB, 11, "")
    eb:SetTextColor(0.97, 0.95, 0.9)
    eb:SetJustifyH("CENTER")
    eb:SetScript("OnEscapePressed", eb.ClearFocus)
    eb:SetScript("OnEnterPressed", eb.ClearFocus)
    local bg = box(eb, "BACKGROUND", "ui_round", 8)
    bg:SetColor(0.04, 0.04, 0.05, 0.85)
    local rg = box(eb, "BORDER", "ui_ring", 8)
    rg:SetColor(1, 1, 1, 0.12)
    self.depositRings[i] = rg
    eb:SetPoint("LEFT", prev, "RIGHT", i == 1 and 10 or 4, 0)
    local u = dep:CreateFontString(nil, "OVERLAY")
    u:SetFont(BODY_SB, 10, "")
    u:SetPoint("LEFT", eb, "RIGHT", 3, 0)
    u:SetText(unit)
    u:SetTextColor(unit == "g" and 1 or 0.8, unit == "c" and 0.55 or 0.8, unit == "g" and 0.3 or (unit == "c" and 0.35 or 0.85))
    self.depositBoxes[i] = eb
    prev = u
  end
  self.depBtn = pill(dep, "DEPOSIT", 68, 24, function()
    local b = UI.depositBoxes
    local copper = (tonumber(b[1]:GetText()) or 0) * 10000 + (tonumber(b[2]:GetText()) or 0) * 100 + (tonumber(b[3]:GetText()) or 0)
    ns.ConfirmDeposit(copper, ns.RequestDeposit)
  end, { 0.16, 0.42, 0.2 }, 10)
  self.depBtn:SetPoint("LEFT", prev, "RIGHT", 10, 0)
  self.cashBtn = pill(dep, "CASH OUT", 72, 24, function()
    local s = S()
    if s and s.practice then return ns.RequestCashout() end
    if s and s.balance > 0 then StaticPopup_Show("BILGEWATERCASINO_CASHMODE", ns.Money(s.balance)) else ns.Print("Your balance is empty.") end
  end, { 0.5, 0.38, 0.1 }, 10)
  self.cashBtn:SetPoint("LEFT", self.depBtn, "RIGHT", 6, 0)
  self.leaveBtn = pill(dep, "LEAVE", 54, 24, function() FX.Voice(UI.game, "bye", true) ns.EndSession() end, { 0.45, 0.13, 0.11 }, 10)
  self.leaveBtn:SetPoint("LEFT", self.cashBtn, "RIGHT", 6, 0)
  self.depositHint = dep:CreateFontString(nil, "OVERLAY")
  self.depositHint:SetFont(BODY, 9, "")
  self.depositHint:SetShadowOffset(0, -1)
  self.depositHint:SetPoint("TOPLEFT", dl, "BOTTOMLEFT", 0, -12)
  self.depositHint:SetWidth(GRID_W + 30)
  self.depositHint:SetJustifyH("LEFT")
  self.depositHint:SetTextColor(0.72, 0.7, 0.65)
end

-- paint the bar in a machine's colours
function UI:PaintControls(k)
  local dark = { k.btn[1] * 0.32 + 0.03, k.btn[2] * 0.32 + 0.03, k.btn[3] * 0.32 + 0.035 }
  local bar = self.ledBar
  bar.bg:SetColor(dark[1], dark[2], dark[3], 0.94)
  bar.ring:SetColor(k.ring[1], k.ring[2], k.ring[3], 0.4)
  for _, led in ipairs({ self.creditLED, self.betLED, self.winLED }) do
    led.cap:SetTextColor(k.ledCap[1], k.ledCap[2], k.ledCap[3], 0.9)
  end
  self.winLED.value:SetTextColor(k.lit[1] * 0.4 + 0.6, k.lit[2] * 0.4 + 0.6, k.lit[3] * 0.4 + 0.6)
  for _, btn in ipairs({ self.maxBtn, self.autoBtn, self.turboBtn, self.soundBtn, self.payBtn, self.gameBtn, self.betUp, self.betDown }) do
    btn:SetTint(k.btn, k.lit)
  end
  self.depositLabel:SetTextColor(k.ledCap[1], k.ledCap[2], k.ledCap[3])
  for _, rg in ipairs(self.depositRings) do rg:SetColor(k.ring[1], k.ring[2], k.ring[3], 0.3) end
  local b = self.spinButton
  b.halo:SetVertexColor(k.ring[1], k.ring[2], k.ring[3], 0.85)
end

function UI:BuildIdle(parent)
  local idle = CreateFrame("Frame", nil, parent)
  idle:SetSize(GRID_W + 40, 200)
  idle:SetPoint("TOP", self.window, "BOTTOM", 0, -30)
  self.idlePanel = idle
  local bg = tex(idle, "BACKGROUND", "panel")
  bg:SetAllPoints()
  self.idleBg = bg
  local t = text(idle, FRIZ, 11, "OUTLINE")
  t:SetPoint("TOP", 0, -22)
  t:SetWidth(GRID_W)
  t:SetText("Pull up a stool, friend! Time is money.\n\nSit at a friend's house to play against their gold,\nor try the machine on a practice table with pretend gold.")
  local b = skinButton(idle, "FIND A TABLE", 150, 30, function() ns.Fire("TOGGLE_MENU", "table", true) end, { 0.55, 0.3, 0.08 })
  b:SetPoint("TOPRIGHT", t, "BOTTOM", -8, -18)
  local p = skinButton(idle, "PRACTICE (PRETEND GOLD)", 190, 30, function() ns.StartPractice() end, { 0.15, 0.45, 0.6 })
  p:SetPoint("TOPLEFT", t, "BOTTOM", 8, -18)
  local g = skinButton(idle, "ALL GAMES", 110, 24, function() ns.Fire("TOGGLE_MENU", "games", true) end, { 0.25, 0.35, 0.6 })
  g:SetPoint("TOPRIGHT", t, "BOTTOM", -8, -60)
  local h = skinButton(idle, "MY HOUSE", 110, 24, function() ns.Fire("TOGGLE_MENU", "house", true) end, { 0.4, 0.3, 0.1 })
  h:SetPoint("TOPLEFT", t, "BOTTOM", 8, -60)
end

function UI:BuildOverlays(parent)
  local o = CreateFrame("Frame", nil, parent)
  o:SetPoint("TOPLEFT", self.window, "TOPLEFT", -16, 60)
  o:SetPoint("BOTTOMRIGHT", self.window, "BOTTOMRIGHT", 16, -20)
  o:SetFrameLevel(self.window:GetFrameLevel() + 50)
  o.dark = tex(o, "BACKGROUND")
  o.dark:SetColorTexture(0, 0, 0, 0.72)
  o.dark:SetAllPoints()
  o.rays = tex(o, "BORDER", "rays", "ADD")
  o.rays:SetSize(420, 420)
  o.rays:SetPoint("CENTER", 0, 10)
  o.rays:SetVertexColor(1, 0.7, 0.2)
  local th = CreateFrame("Frame", nil, o)
  th:SetSize(GRID_W + 40, 60)
  th:SetPoint("CENTER", 0, 34)
  o.titleHolder = th
  o.title = text(th, MORPH, 32, "THICKOUTLINE")
  o.title:SetPoint("CENTER")
  o.title:SetWidth(GRID_W + 40)
  o.title:SetTextColor(1, 0.85, 0.25)
  o.sub = text(o, MORPH, 22, "THICKOUTLINE")
  o.sub:SetPoint("CENTER", 0, -22)
  o.sub:SetWidth(GRID_W + 20)
  o.hint = text(o, FRIZ, 9, "OUTLINE")
  o.hint:SetPoint("BOTTOM", 0, 10)
  o.hint:SetTextColor(0.8, 0.8, 0.8)
  o:EnableMouse(true)
  o:SetScript("OnMouseDown", function() if UI.overlayActive then FX.rate = 5 end end)
  o:Hide()
  self.overlay = o
  -- small-win pop-up, centred over whichever machine is showing
  local nice = CreateFrame("Frame", nil, parent)
  nice:SetSize(220, 40)
  nice:SetPoint("CENTER", o, "CENTER", 0, 10)
  nice:SetFrameLevel(o:GetFrameLevel() + 5)
  nice.text = text(nice, MORPH, 26, "THICKOUTLINE")
  nice.text:SetPoint("CENTER")
  nice.text:SetTextColor(1, 0.9, 0.35)
  nice:Hide()
  self.nice = nice
  self:BuildBigWin(parent)
  if ns.Models then ns.Models.Attach(self) end
end

-- Big-win banner: a plaque that climbs a five-step ladder (BIG -> LEGENDARY),
-- in WoW's item-quality colours, over rays in the machine's own colour.
local BW_TIER = {
  ["BIG WIN"] = { 1, { 0.12, 1, 0.2 } },          -- uncommon
  ["HUGE WIN"] = { 2, { 0.2, 0.6, 1 } },          -- rare
  ["MEGA WIN"] = { 3, { 0.95, 0.8, 0.45 } },      -- heirloom gold
  ["EPIC WIN"] = { 4, { 0.75, 0.35, 1 } },        -- epic
  ["LEGENDARY WIN"] = { 5, { 1, 0.5, 0.05 } },    -- legendary
}

function UI:BuildBigWin(parent)
  local o = CreateFrame("Frame", nil, parent)
  o:SetAllPoints(self.overlay)
  o:SetFrameLevel(self.overlay:GetFrameLevel() + 2)
  o.dark = o:CreateTexture(nil, "BACKGROUND")
  o.dark:SetColorTexture(0, 0, 0, 0.78)
  o.dark:SetAllPoints()
  o.rays = tex(o, "BORDER", "rays", "ADD")
  o.rays:SetSize(480, 480)
  o.rays:SetPoint("CENTER", 0, 20)
  o.glow = tex(o, "BORDER", "glow", "ADD", 1)
  o.glow:SetSize(420, 260)
  o.glow:SetPoint("CENTER", 0, 20)

  local h = CreateFrame("Frame", nil, o)
  h:SetSize(340, 136)
  h:SetPoint("CENTER", 0, 20)
  o.holder = h
  o.plate = box(h, "BORDER", "ui_round", 16)
  o.plate:SetColor(INK[1], INK[2], INK[3], 0.96)
  o.ring = box(h, "ARTWORK", "ui_ring", 16)

  -- the ladder: five pips, lit as the count climbs
  o.pips = {}
  for i = 1, 5 do
    local p = h:CreateTexture(nil, "OVERLAY")
    p:SetTexture(T("ui_circle"))
    p:SetSize(8, 8)
    p:SetPoint("TOP", (i - 3) * 16, -12)
    o.pips[i] = p
  end
  o.title = h:CreateFontString(nil, "OVERLAY")
  o.title:SetFont(DISP_B, 32, "")
  o.title:SetShadowOffset(2, -2)
  o.title:SetShadowColor(0, 0, 0, 1)
  o.title:SetPoint("TOP", 0, -26)
  o.amount = h:CreateFontString(nil, "OVERLAY")
  o.amount:SetFont(DISP, 24, "")
  o.amount:SetShadowOffset(1, -2)
  o.amount:SetShadowColor(0, 0, 0, 1)
  o.amount:SetPoint("TOP", o.title, "BOTTOM", 0, -8)
  o.amount:SetTextColor(0.98, 0.96, 0.9)
  o.mult = h:CreateFontString(nil, "OVERLAY")
  o.mult:SetFont(BODY_B, 11, "")
  o.mult:SetPoint("TOP", o.amount, "BOTTOM", 0, -6)
  o.mult:SetTextColor(0.7, 0.68, 0.62)
  o.hint = o:CreateFontString(nil, "OVERLAY")
  o.hint:SetFont(BODY, 9, "")
  o.hint:SetPoint("TOP", h, "BOTTOM", 0, -14)
  o.hint:SetTextColor(0.7, 0.7, 0.7)
  o.hint:SetText("click to skip")
  o:EnableMouse(true)
  o:SetScript("OnMouseDown", function() if UI.overlayActive then FX.rate = 5 end end)
  o:SetScript("OnUpdate", function(self, dt)
    self.rot = (self.rot or 0) + dt * 0.45
    self.rays:SetRotation(self.rot)
    self.t = (self.t or 0) + dt
    self.glow:SetAlpha(0.45 + 0.15 * sin(self.t * 3))
  end)
  o:Hide()
  self.bigWin = o
end

-- set the banner to a tier (by name); returns its colour
function UI:BigWinTier(name)
  local o = self.bigWin
  local d = BW_TIER[name] or BW_TIER["BIG WIN"]
  local c = d[2]
  o.title:SetText(self.skin and self.skin.tierNames and self.skin.tierNames[name] or name)
  o.title:SetTextColor(c[1], c[2], c[3])
  o.ring:SetColor(c[1], c[2], c[3], 0.9)
  o.glow:SetVertexColor(c[1], c[2], c[3])
  for i, p in ipairs(o.pips) do
    if i <= d[1] then p:SetVertexColor(c[1], c[2], c[3], 1) else p:SetVertexColor(1, 1, 1, 0.15) end
  end
  return c
end

function UI:ShowBigWin(name, rayColor)
  local o = self.bigWin
  self:BigWinTier(name)
  o.rays:SetVertexColor(rayColor[1], rayColor[2], rayColor[3])
  o.amount:SetText("")
  o.mult:SetText("")
  o:SetAlpha(0)
  o:Show()
  self.overlayActive = true
  FX.Fade(o, 0, 1, 0.2)
  FX.Pop(o.holder, 0.3, 1, 0.55, Ease.outElastic)
  if self.skin and self.skin.burst then
    local x, y = FX.Pos(o.holder)
    local d = BW_TIER[name] or BW_TIER["BIG WIN"]
    FX.ThemeBurst(self.skin.burst, x, y, 1 + 0.25 * d[1])
  end
  if ns.Models then ns.Models.BigWin(self, name) end
end

function UI:HideBigWin(done)
  local o = self.bigWin
  self.coinFountain = nil
  if ns.Models then ns.Models.HideWin(self) end
  FX.Fade(o, o:GetAlpha(), 0, 0.25, function()
    o:Hide()
    self.overlayActive = false
    if done then done() end
  end)
end

local function wheelLabel(res)
  if res == "GRAND" then return "|cffff3010GRAND|r" end
  if res == "MAJOR" then return "|cffffd100MAJOR|r" end
  local combo = E.COMBOS[res]
  local parts = {}
  for i = 1, 3 do
    local pot = E.POTS[i]
    if combo[pot.key] then
      local c = pot.color
      parts[#parts + 1] = ("|cff%02x%02x%02x%s|r"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255), SHORT[pot.key])
    end
  end
  return "|cffffffffSUPER|r\n" .. table.concat(parts, "\n")
end

function UI:BuildWheel(parent)
  local w = CreateFrame("Frame", nil, parent)
  w:SetPoint("TOPLEFT", self.window, "TOPLEFT", -16, 70)
  w:SetPoint("BOTTOMRIGHT", self.window, "BOTTOMRIGHT", 16, -30)
  w:SetFrameLevel(self.window:GetFrameLevel() + 45)
  w.dark = tex(w, "BACKGROUND")
  w.dark:SetColorTexture(0, 0, 0, 0.82)
  w.dark:SetAllPoints()
  w.rays = tex(w, "BORDER", "rays", "ADD")
  w.rays:SetSize(460, 460)
  w.rays:SetPoint("CENTER", 0, -6)
  w.rays:SetVertexColor(1, 0.55, 0.15)
  w.rays:SetAlpha(0.6)
  local R = 128
  w.R = R
  w.disc = tex(w, "ARTWORK", "glow", "ADD")
  w.disc:SetSize(R * 2.6, R * 2.6)
  w.disc:SetPoint("CENTER", 0, -6)
  w.disc:SetVertexColor(1, 0.35, 0.05)
  w.disc:SetAlpha(0.5)
  w.ring = tex(w, "ARTWORK", "ring", "ADD", 1)
  w.ring:SetSize(R * 2.5, R * 2.5)
  w.ring:SetPoint("CENTER", 0, -6)
  w.ring:SetVertexColor(1, 0.8, 0.3)
  w.hub = tex(w, "ARTWORK", nil, nil, 2)
  w.hub:SetSize(62, 62)
  w.hub:SetPoint("CENTER", 0, -6)
  w.hub:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  w.hub:SetTexture(FX.Icon(E.Symbols[E.WILD].icons))
  w.slots = {}
  for k = 1, #E.WHEEL_SLOTS do
    local s = CreateFrame("Frame", nil, w)
    s:SetSize(64, 44)
    s.bulb = tex(s, "BACKGROUND", "glow", "ADD")
    s.bulb:SetPoint("CENTER")
    s.bulb:SetSize(70, 70)
    s.bulb:SetVertexColor(1, 0.6, 0.2)
    s.bulb:SetAlpha(0.15)
    s.text = text(s, MORPH, 11, "OUTLINE")
    s.text:SetPoint("CENTER")
    s.text:SetText(wheelLabel(E.WHEEL_SLOTS[k]))
    w.slots[k] = s
  end
  w.pointer = tex(w, "OVERLAY", "bulb", nil, 3)
  w.pointer:SetSize(22, 22)
  w.pointer:SetPoint("CENTER", w, "CENTER", 0, -6 + R + 30)
  w.pointerGlow = tex(w, "OVERLAY", "glow", "ADD", 2)
  w.pointerGlow:SetSize(70, 70)
  w.pointerGlow:SetPoint("CENTER", w.pointer, "CENTER")
  w.pointerGlow:SetVertexColor(1, 0.85, 0.3)
  w.title = text(w, MORPH, 20, "THICKOUTLINE")
  w.title:SetPoint("TOP", 0, -10)
  w.title:SetText("|cffffd24aTRADE PRINCE WHEEL|r")
  w.angle = 0
  w:Hide()
  self.wheel = w
  self:LayoutWheel()
end

-- Place the slots around the wheel; returns the slot under the pointer.
function UI:LayoutWheel()
  local w = self.wheel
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

function UI:BuildPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffffd24aPAYTABLE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.5, 0.12, 0.1 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  p.rows = {}
  local y = -58
  for i, s in ipairs(E.PAYING) do
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(FRAME_W - 90, 22)
    row:SetPoint("TOP", 0, y - (i - 1) * 23)
    row.icon = tex(row, "ARTWORK")
    row.icon:SetSize(20, 20)
    row.icon:SetPoint("LEFT", 0, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.icon:SetTexture(FX.Icon(E.Symbols[s].icons))
    row.name = text(row, FRIZ, 10, "OUTLINE")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    row.name:SetText(E.Symbols[s].name)
    row.pays = text(row, LEDF, 12, "OUTLINE")
    row.pays:SetPoint("RIGHT", 0, 0)
    row.sym = s
    p.rows[i] = row
  end
  local rules = text(p, FRIZ, 9, "OUTLINE")
  p.rules = rules
  rules:SetPoint("TOP", 0, y - #E.PAYING * 23 - 6)
  rules:SetWidth(FRAME_W - 80)
  rules:SetJustifyH("LEFT")
  rules:SetSpacing(2)
  rules:SetText(UI.RulesText({
    { "HOW IT PAYS", "ffd100", {
      "243 ways: matching symbols on neighbouring reels, starting from reel 1.",
      "|cffffd100GALLYWIX|r is wild on reels 2-4. When he's part of a win he nudges to fill his reel.",
    } },
    { "POTS", "ff8040", {
      "Pots show a cash prize or a jackpot.",
      "1-3 Pots may start |cffff8040STACK 'N' HEAT|r. 4 or more always do, and so do exactly 3 of one colour.",
      "Every pot colour on the screen joins the feature: |cff59ff59ROCKET FUEL|r 4 spins instead of 3, |cffbf59ffHOT SAUCE|r sauce adds its prize to every kettle, |cffff4d26DOUBLE BATCH|r two grids.",
    } },
    { "STACK 'N' HEAT", "ff8040", {
      "Pots become Gumbo Kettles, topped up to 3-10 kettles.",
      "New kettles or sauce reset the spins. If nothing lands in the opening spins, you get them again (once).",
      "A full column pays at once, clears to make room for more kettles, and lights its |cffff3010G-R-A-N-D|r flame. Light all 5 on a grid for the GRAND.",
    } },
    { "TRADE PRINCE WHEEL", "ffb040", {
      "3 or more Lanterns spin the wheel: the GRAND, the MAJOR, or a SUPER feature where full columns pay x2.",
      "Jackpots are fixed multiples of your bet.",
    } },
    UI.RulesNumbers("5,000", "96%"),
  }))
  self:RulesPage(p)
  p:Hide()
  self.paytable = p
end

-- Every PAYTABLE click: the machine's own toggle, then (if it opened) placed over the
-- machine or pinned beside it, for this bet.
function UI:TogglePaytable()
  self:ToggleGamePaytable()
  local p = self:ShownPaytable()
  if p then
    p.forBet = self:CurrentBet()
    self:PlacePaytable(p)
  end
end

function UI:ToggleGamePaytable()
  if self:MachineCall(self.game, "Toggle%sPaytable") then return end
  local p = self.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Pays shown for your current bet of " .. ns.Money(bet) .. " (3 / 4 / 5: how many reels in a row, from the left)")
  local scale = E.Tune.payScale
  for _, row in ipairs(p.rows) do
    local pay = E.Pays[row.sym]
    row.pays:SetText(("3: %s    4: %s    5: %s"):format(compact(pay[3] * scale * bet), compact(pay[4] * scale * bet), compact(pay[5] * scale * bet)))
  end
  p:Show()
end

---------------------------------------------------------------------------
-- Paytable pages: PAYS (the symbol table) and RULES (every feature, set out
-- as headed sections). The rules shrink their font until they fit the page.
---------------------------------------------------------------------------

-- sections: { { "HEADING", "rrggbb", { "line", "line", ... } }, ... }
function UI.RulesText(sections)
  local out = {}
  for i, s in ipairs(sections) do
    if i > 1 then out[#out + 1] = " " end
    out[#out + 1] = "|cff" .. (s[2] or "ffd100") .. s[1] .. "|r"
    for _, l in ipairs(s[3]) do out[#out + 1] = "|cffffd100-|r " .. l end
  end
  return table.concat(out, "\n")
end

-- the closing section every game shares
function UI.RulesNumbers(maxWin, rtp, how)
  return { "THE NUMBERS", "bbbbbb", {
    "Top win: " .. maxWin .. "x your bet.",
    "Return to player: about " .. rtp .. (how and (", " .. how) or "") .. ".",
    "Every spin is provably fair: the house commits to its seed before you spin, and your client checks every result.",
  } }
end

function UI:RulesPage(p)
  local r = CreateFrame("Frame", nil, p)
  r:SetPoint("TOPLEFT", 8, -56)
  r:SetPoint("BOTTOMRIGHT", -8, 42)
  r:SetFrameLevel(p:GetFrameLevel() + 20)
  r:EnableMouse(true)
  local bg = r:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.05, 0.035, 0.03, 0.97)
  local rules = p.rules
  rules:SetParent(r)
  rules:ClearAllPoints()
  rules:SetPoint("TOPLEFT", 16, -12)
  rules:SetWidth(FRAME_W - 36 - 16 - 32)
  rules:SetJustifyH("LEFT")
  rules:SetJustifyV("TOP")
  r:Hide()
  p.rulesPage = r
  -- biggest font that fits the page
  local function fit()
    local avail = (r:GetHeight() or 0) - 20
    for _, size in ipairs({ 11, 10, 9, 8 }) do
      rules:SetFont(FRIZ, size, "OUTLINE")
      rules:SetSpacing(size >= 10 and 3 or 2)
      local h = rules:GetStringHeight()
      if type(h) ~= "number" or type(avail) ~= "number" or avail <= 0 or h <= avail then break end
    end
  end
  local function page(rulesShown)
    r:SetShown(rulesShown)
    p.paysTab:SetLit(not rulesShown)
    p.rulesTab:SetLit(rulesShown)
    if rulesShown then fit() end
    FX.Sound("click")
  end
  p.paysTab = skinButton(p, "PAYS", 90, 24, function() page(false) end)
  p.paysTab:SetPoint("BOTTOM", -48, 12)
  p.rulesTab = skinButton(p, "RULES", 90, 24, function() page(true) end)
  p.rulesTab:SetPoint("BOTTOM", 48, 12)
  -- PIN: the paytable docks beside the machine and stays open while you play
  p.pinBtn = skinButton(p, "PIN", 64, 22, function() UI:SetPaytablePinned(not (ns.db and ns.db.payPinned)) FX.Sound("click") end)
  p.pinBtn:SetPoint("BOTTOMLEFT", 14, 12)
  p.pinBtn:SetScript("OnEnter", function(bt)
    GameTooltip:SetOwner(bt, "ANCHOR_TOP")
    GameTooltip:AddLine(ns.db and ns.db.payPinned and "Unpin" or "Pin beside the machine", 1, 0.82, 0)
    GameTooltip:AddLine(ns.db and ns.db.payPinned and "Put the paytable back over the machine; it closes when you spin."
      or "Keep the paytable open beside the machine while you spin. It follows you to the next game.", 0.85, 0.85, 0.85, true)
    GameTooltip:Show()
  end)
  p.pinBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  p:HookScript("OnShow", function()
    r:Hide()
    p.paysTab:SetLit(true)
    p.rulesTab:SetLit(false)
    p.forBet = UI:CurrentBet()
    UI:PlacePaytable(p)
  end)
end

-- The paytable showing for the game on the cabinet, if any.
function UI:ShownPaytable()
  local st = self.game ~= "kettles" and self:Stage(self.game)
  local p = st and st.paytable or (self.game == "kettles" and self.paytable)
  return p and p:IsShown() and p or nil
end

-- Over the machine (where it was built), or pinned beside it.
function UI:PlacePaytable(p)
  if not p.home then
    p.home = {}
    local n = p.GetNumPoints and p:GetNumPoints()
    for i = 1, type(n) == "number" and n or 0 do p.home[i] = { p:GetPoint(i) } end
  end
  local pinned = ns.db and ns.db.payPinned
  p.pinBtn.text:SetText(pinned and "UNPIN" or "PIN")
  p.pinBtn:SetLit(pinned and true or false)
  if pinned then
    local w, h = FRAME_W - 36, FRAME_H - 36
    p:ClearAllPoints()
    p:SetSize(w, h)
    -- beside the machine, on whichever side has room
    local right, screen = self.frame:GetRight(), UIParent and UIParent.GetRight and UIParent:GetRight()
    local scale = self.frame:GetEffectiveScale() / ((UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1)
    if type(right) == "number" and type(screen) == "number" and (right + w + 8) * scale > screen then
      p:SetPoint("TOPRIGHT", self.frame, "TOPLEFT", -6, -18)
    else
      p:SetPoint("TOPLEFT", self.frame, "TOPRIGHT", 6, -18)
    end
    p.pinnedOut = true
  elseif p.pinnedOut then
    p:ClearAllPoints()
    for _, pt in ipairs(p.home) do p:SetPoint(unpack(pt)) end
    p.pinnedOut = nil
  end
end

function UI:SetPaytablePinned(on)
  ns.db.payPinned = on and true or nil
  local p = self:ShownPaytable()
  if p then self:PlacePaytable(p) end
end

-- A pinned paytable keeps up with the bet (it shows amounts for the current bet).
function UI:KeepPaytableCurrent()
  local p = ns.db and ns.db.payPinned and self:ShownPaytable()
  if p and p.forBet ~= self:CurrentBet() then
    p:Hide()
    self:TogglePaytable()
  end
end

---------------------------------------------------------------------------
-- Ambient animation (every frame)
---------------------------------------------------------------------------

local function flickerCells(cells, fl, t)
  for i = 1, #cells do
    local c = cells[i]
    if c:IsShown() then
      if c.fire:IsShown() then c.fire:SetAlpha(fl) end
      if c.lock:IsShown() then c.lock:SetAlpha(0.6 + 0.3 * sin(t * 5 + i)) end
      if c.glow:IsShown() then c.glow:SetAlpha(0.55 + 0.45 * sin(t * 8)) end
    end
  end
end

function UI:OnFrame(dt)
  if not self.frame or not self.frame:IsShown() then return end
  for r = 1, 5 do self.reels[r]:Update(dt) end
  self:EachMachine("%sFrame", dt)
  local t = FX.time or 0

  local mode = self.lightMode
  local rate = (mode == "spin" and 16) or (mode == "win" and 9) or (mode == "feature" and 12) or 5
  self.lightPhase = self.lightPhase + dt * rate
  local ph = floor(self.lightPhase)
  for i = 1, #self.bulbs do
    local b = self.bulbs[i]
    local on
    if mode == "win" then on = (ph % 2 == 0) == b.warm
    elseif mode == "feature" then on = ((b.i + ph) % 3) == 0
    else on = ((b.i + ph) % 4) < 1.5 end
    local sk = self.skin or SKINS.kettles
    local col = b.warm and sk.warm or sk.cold
    local r, g, bl = col[1], col[2], col[3]
    if mode == "feature" and self.featureColor then r, g, bl = self.featureColor[1], self.featureColor[2], self.featureColor[3] end
    b.bulb:SetVertexColor(on and r or r * 0.3, on and g or g * 0.3, on and bl or bl * 0.3)
    b.glow:SetVertexColor(r, g, bl)
    b.glow:SetAlpha(on and 0.85 or 0)
  end
  self.marqueeGlow:SetAlpha(0.25 + 0.12 * sin(t * 3))
  if self.emblems then
    for side = 1, 2 do self.emblems[side].glow:SetAlpha(0.35 + 0.2 * sin(t * 2.2 + side)) end
  end
  if self.marqueeMoon and self.marqueeMoon:IsShown() then self.marqueeMoon:SetAlpha(0.24 + 0.06 * sin(t * 0.8)) end
  -- ambient: snow drifting down (wolves), fog and fireflies (worgen), thorns and blood motes tumbling (boars), bubbles rising (murlocs), clouds blowing past (winds), autumn leaves falling (treats), dust blowing across (wanted), embers rising (kettles)
  local amb = self.skin and self.skin.ambient
  self.ambientAcc = (self.ambientAcc or 0) + dt * (amb == "thorn" and 4 or 5)
  while self.ambientAcc >= 1 do
    self.ambientAcc = self.ambientAcc - 1
    if amb == "dust" then
      if random() < 0.75 then
        FX.Emit({ tex = "dust", blend = "BLEND", x = -20, y = 10 + random() * 90, vx = 50 + random() * 50, vy = 4 + random() * 8,
          life = 14, size = 18 + random() * 30, a = 0.22, a2 = 0.02, r = 0.9, g = 0.7, b = 0.45, sub = 1 })
      else
        FX.Emit({ tex = "glow", x = random() * FRAME_W, y = 20 + random() * 60, vx = 30 + random() * 30, vy = 6 + random() * 10,
          life = 9, size = 2 + random() * 2, a = 0.4, a2 = 0.05, r = 1, g = 0.8, b = 0.5, sub = 1 })
      end
    elseif amb == "leaf" then
      if random() < 0.7 then
        local tint = random()
        FX.Emit({ tex = "leaf", blend = "BLEND", x = random() * FRAME_W, y = FRAME_H + 10, vx = (random() - 0.5) * 30 + 10, vy = -22 - random() * 18,
          life = 18, size = 10 + random() * 10, a = 0.75, a2 = 0.15, r = 1, g = 0.45 + tint * 0.35, b = 0.15 + tint * 0.1, sub = 1, rot = random() * 6.28, vrot = (random() - 0.5) * 3 })
      else
        FX.Emit({ tex = "glow", x = random() * FRAME_W, y = 10, vx = (random() - 0.5) * 10, vy = 18 + random() * 20,
          life = 8, size = 2 + random() * 3, a = 0.5, a2 = 0.05, r = 1, g = 0.6, b = 0.2, sub = 1 })
      end
    elseif amb == "wisp" then
      if random() < 0.5 then
        FX.Emit({ tex = "wisp", blend = "BLEND", x = -20, y = 30 + random() * (FRAME_H - 60), vx = 40 + random() * 40, vy = (random() - 0.5) * 6,
          life = 22, size = 30 + random() * 40, a = 0.18, a2 = 0.05, r = 0.75, g = 0.8, b = 1, sub = 1 })
      else
        FX.Emit({ tex = "glow", x = random() * FRAME_W, y = FRAME_H - 10, vx = 20 + random() * 20, vy = -30 - random() * 30,
          life = 12, size = 2 + random() * 3, a = 0.45, a2 = 0.1, r = 0.8, g = 0.85, b = 1, sub = 1 })
      end
    elseif amb == "bubble" then
      FX.Emit({ tex = "bubble", blend = "BLEND", x = 20 + random() * (FRAME_W - 40), y = 14, vx = (random() - 0.5) * 12, vy = 26 + random() * 30,
        life = 14, size = 4 + random() * 9, a = 0.55, a2 = 0.1, r = 0.8, g = 1, b = 1, sub = 1 })
    elseif amb == "thorn" then
      if random() < 0.55 then
        FX.Emit({ tex = "thorn", blend = "BLEND", x = random() * FRAME_W, y = FRAME_H - 10, vx = (random() - 0.5) * 16, vy = -22 - random() * 22,
          life = 18, size = 9 + random() * 7, a = 0.55, a2 = 0.2, r = 0.7, g = 0.75, b = 0.45, rot = random() * 6.28, vrot = (random() - 0.5) * 1.6, sub = 1 })
      else
        FX.Emit({ tex = "glow", x = 20 + random() * (FRAME_W - 40), y = 18, vx = (random() - 0.5) * 10, vy = 14 + random() * 20,
          life = 5 + random() * 3, size = 4 + random() * 3, size2 = 1, a = 0.5, a2 = 0, r = 1, g = 0.12, b = 0.15, sub = 1 })
      end
    elseif amb == "confetti" then
      if random() < 0.65 then
        local hue = random(5)
        local cols = { { 1, 0.35, 0.7 }, { 1, 0.85, 0.3 }, { 0.5, 0.9, 1 }, { 0.6, 1, 0.5 }, { 0.8, 0.5, 1 } }
        local k = cols[hue]
        FX.Emit({ tex = "confetti", blend = "BLEND", x = random() * FRAME_W, y = FRAME_H - 10, vx = (random() - 0.5) * 30, vy = -30 - random() * 25,
          life = 14, size = 5 + random() * 4, a = 0.8, a2 = 0.3, r = k[1], g = k[2], b = k[3], sub = 1, rot = random() * 6.28, vrot = (random() - 0.5) * 8 })
      else
        FX.Emit({ tex = "glow", x = random() * FRAME_W, y = 30 + random() * (FRAME_H - 60), vx = 0, vy = 2,
          life = 3 + random() * 2, size = 3 + random() * 3, size2 = 0.5, a = 0.6, a2 = 0, r = 1, g = 0.85, b = 0.5, sub = 1 })
      end
    elseif amb == "fog" then
      if random() < 0.6 then
        FX.Emit({ tex = "wisp", blend = "BLEND", x = FRAME_W + 20, y = 10 + random() * 120, vx = -25 - random() * 25, vy = (random() - 0.5) * 4,
          life = 24, size = 50 + random() * 50, a = 0.16, a2 = 0.04, r = 0.7, g = 0.85, b = 0.75, sub = 1 })
      else
        FX.Emit({ tex = "glow", x = random() * FRAME_W, y = 20 + random() * (FRAME_H - 40), vx = (random() - 0.5) * 16, vy = (random() - 0.5) * 16,
          life = 6 + random() * 4, size = 2 + random() * 2, a = 0.5, a2 = 0, r = 0.85, g = 1, b = 0.7, sub = 1 })
      end
    elseif amb == "plague" then
      if random() < 0.55 then
        FX.Emit({ tex = "wisp", blend = "BLEND", x = random() * FRAME_W, y = 6, vx = (random() - 0.5) * 10, vy = 10 + random() * 10,
          life = 16, size = 40 + random() * 40, a = 0.14, a2 = 0.02, r = 0.45, g = 0.95, b = 0.35, sub = 1 })
      else
        FX.Emit({ tex = "glow", x = random() * FRAME_W, y = FRAME_H - 10, vx = (random() - 0.5) * 14, vy = -22 - random() * 24,
          life = 14, size = 2 + random() * 3, a = 0.5, a2 = 0.1, r = 0.7, g = 0.92, b = 1, sub = 1 })
      end
    elseif amb == "sand" then
      if random() < 0.6 then
        FX.Emit({ tex = "wisp", blend = "BLEND", x = -30, y = 10 + random() * 140, vx = 50 + random() * 40, vy = (random() - 0.5) * 6,
          life = 16, size = 40 + random() * 50, a = 0.16, a2 = 0.03, r = 1, g = 0.8, b = 0.5, sub = 1 })
      else
        local void = random() < 0.25
        FX.Emit({ tex = "glow", x = random() * FRAME_W, y = 10 + random() * (FRAME_H - 20), vx = 18 + random() * 20, vy = (random() - 0.5) * 8,
          life = 8 + random() * 4, size = 2 + random() * 2, a = 0.55, a2 = 0.05, r = void and 0.75 or 1, g = void and 0.45 or 0.85, b = void and 1 or 0.5, sub = 1 })
      end
    elseif amb == "glint" then
      if random() < 0.45 then
        FX.Emit({ tex = "coin", blend = "BLEND", x = random() * FRAME_W, y = FRAME_H - 10, vx = (random() - 0.5) * 14, vy = -26 - random() * 22,
          life = 16, size = 6 + random() * 5, a = 0.55, a2 = 0.15, r = 1, g = 0.9, b = 0.6, sub = 1, rot = random() * 6.28, vrot = (random() - 0.5) * 4 })
      else
        local k = ({ { 1, 0.4, 0.4 }, { 1, 0.85, 0.3 }, { 0.4, 1, 0.5 }, { 0.4, 0.7, 1 }, { 0.8, 0.45, 1 } })[random(5)]
        FX.Emit({ tex = "glow", x = random() * FRAME_W, y = 20 + random() * (FRAME_H - 40), vx = 0, vy = 3,
          life = 2.5 + random() * 2, size = 3 + random() * 3, size2 = 0.5, a = 0.65, a2 = 0, r = k[1], g = k[2], b = k[3], sub = 1 })
      end
    elseif amb == "snow" then
      FX.Emit({ tex = "glow", x = random() * FRAME_W, y = FRAME_H - 10, vx = (random() - 0.5) * 18, vy = -28 - random() * 30,
        life = 16, size = 3 + random() * 4, a = 0.4, a2 = 0.15, r = 0.85, g = 0.93, b = 1, sub = 1 })
    else
      FX.Emit({ tex = "flame", x = 20 + random() * (FRAME_W - 40), y = 18, vx = (random() - 0.5) * 14, vy = 30 + random() * 35,
        life = 3 + random() * 2, size = 4 + random() * 4, size2 = 1, a = 0.6, a2 = 0, r = 1, g = 0.55, b = 0.15, sub = 1 })
    end
  end

  for _, j in pairs(self.jackpots) do
    j.phase = j.phase + dt
    local cyc = j.phase % 3.2
    j.sweep:ClearAllPoints()
    j.sweep:SetPoint("LEFT", j, "LEFT", -60 + cyc * 120, 0)
  end

  if self.topRow:IsShown() then
    for i = 1, 3 do
      local p = self.pots[i]
      local lvl = p.level
      p.heat:SetAlpha(lvl > 0 and (0.2 + lvl * 0.15 + 0.08 * sin(t * (6 + i))) or 0)
      if lvl > 0 then
        p.emit = p.emit + dt * (4 + lvl * 7)
        while p.emit >= 1 do
          p.emit = p.emit - 1
          local x, y = FX.Pos(p.holder)
          local col = E.POTS[i].color
          FX.Emit({ tex = "flame", x = x + (random() - 0.5) * 30, y = y - 20, vy = 40 + random() * 40 + lvl * 10,
            vx = (random() - 0.5) * 16, life = 0.5 + random() * 0.3, size = 10 + lvl * 4 + random() * 6, size2 = 3,
            a = 0.9, a2 = 0, r = col[1], g = col[2] * 0.8 + 0.2, b = col[3] * 0.5 })
        end
        p.holder:SetScale(lvl == 3 and (1 + 0.05 * sin(t * 14)) or 1)
      end
    end
  end

  local fl = 0.55 + 0.2 * sin(t * 11) + 0.1 * sin(t * 23)
  for r = 1, 5 do flickerCells(self.reels[r].slots, fl, t) end
  for k = 1, 2 do
    local b = self.boards[k]
    if b.frame:IsShown() then
      flickerCells(b.cells, fl, t)
      for idx = 1, 15 do
        local s = b.cells[idx].spinner
        if s:IsShown() then updateSpinner(s, dt) end
      end
      for col = 1, 5 do
        local f = b.flames[col]
        if f.on then f.glow:SetAlpha(0.7 + 0.3 * sin(t * 9 + col)) end
      end
    end
  end

  if self.overlay:IsShown() or self.wheel:IsShown() or self.bigWin:IsShown() then
    self.overlayRot = (self.overlayRot or 0) + dt * 0.5
    self.overlay.rays:SetRotation(self.overlayRot)
    self.wheel.rays:SetRotation(-self.overlayRot * 0.6)
    if self.coinFountain then
      self.fountainAcc = (self.fountainAcc or 0) + dt * self.coinFountain
      local x, y = FX.Pos(self.overlay)
      while self.fountainAcc >= 1 do
        self.fountainAcc = self.fountainAcc - 1
        FX.Emit({ tex = "coin", blend = "BLEND", x = x + (random() - 0.5) * 60, y = y - 130,
          vx = (random() - 0.5) * 380, vy = 420 + random() * 260, ay = -700, life = 1.6,
          size = 14 + random() * 10, a = 1, a2 = 0.5, flip = true, flipSpeed = 6 + random() * 10 })
      end
    end
  end

  local b = self.spinButton
  if b:IsEnabled() and not self.playing then
    b.ring:SetAlpha(0.35 + 0.3 * sin(t * 4))
  else
    b.ring:SetAlpha(self.playing and 0.6 or 0)
  end
end

---------------------------------------------------------------------------
-- State display
---------------------------------------------------------------------------

-- Pot heat is presentation only (as in the original game).
function UI:SetPotLevel(i, lvl)
  local p = self.pots[i]
  p.level = lvl
  p.icon:SetDesaturated(lvl == 0)
  if lvl < 3 then p.holder:SetScale(1) end
end

function UI:Tint(r, g, b, color)
  local cab = self.cabinet
  local r0, g0, b0 = cab:GetVertexColor()
  r0, g0, b0 = r0 or 1, g0 or 1, b0 or 1
  local art = self.cabArt
  FX.Tween(0.6, function(t)
    cab:SetVertexColor(r0 + (r - r0) * t, g0 + (g - g0) * t, b0 + (b - b0) * t)
    art:SetVertexColor(r0 + (r - r0) * t, g0 + (g - g0) * t, b0 + (b - b0) * t)
  end)
  self.featureColor = color
  if color then self.windowGlow:SetVertexColor(color[1], color[2], color[3]) else self.windowGlow:SetVertexColor(1, 0.55, 0.1) end
end

-- Stakes on the table (every game takes the whole ladder).
function UI:BetList()
  return ns.BET_LADDER
end

-- The chosen stake, snapped onto the current game's list.
function UI:BetIndex()
  local list = self:BetList()
  local idx = 1
  for i = 1, #list do if list[i] <= (self.stake or 0) then idx = i end end
  return idx, list
end

function UI:CurrentBet()
  local idx, list = self:BetIndex()
  return list[idx]
end

function UI:ChangeBet(dir)
  if self.playing then return end
  self:EndReplayView()
  local s = S()
  local maxBet
  if s and s.role == "player" then
    local _, m = ns.AllowedBets(s, self.game, self:SpinOpt())
    maxBet = m
  end
  local idx, list = self:BetIndex()
  local i = idx + dir
  if i < 1 or i > #list then return end
  if dir > 0 and maxBet and list[i] > maxBet then return end
  self.stake = list[i]
  self:Refresh()
end

function UI:MaxBet()
  local s = S()
  if self.playing or not s or s.role ~= "player" then return end
  local _, m = ns.AllowedBets(s, self.game, self:SpinOpt())
  local list = self:BetList()
  for i = #list, 1, -1 do
    if list[i] <= m then self.stake = list[i] break end
  end
  self:Refresh()
end

local AUTO_STEPS = { 0, 10, 25, 50, 100 }
function UI:CycleAuto()
  local meta = ns.GAMES[self.game]
  if meta and meta.dealt then
    self.auto = 0
    self.status:SetText("|cffaaaaaaNo autoplay at the blackjack table: every hand is yours to play.|r")
    self:Refresh()
    return
  end
  local nextVal = 0
  for i = 1, #AUTO_STEPS do
    if AUTO_STEPS[i] > self.auto then nextVal = AUTO_STEPS[i] break end
  end
  self.auto = nextVal
  self:Refresh()
  if self.auto > 0 and not self.playing then self:OnSpinClicked(true) end
end

function UI:Refresh()
  if not self.frame then return end
  local s = S()
  local bet = self:CurrentBet()
  self:KeepPaytableCurrent()
  for _, key in ipairs(E.JACKPOT_ORDER) do
    self.jackpots[key].value:SetText(ns.Money(E.JACKPOTS[key] * bet))
  end
  self.turboBtn:SetLit(ns.db.turbo)
  self.soundBtn.text:SetText(ns.db.mute and "MUTED" or "SOUND")
  self.soundBtn:SetLit(not ns.db.mute)
  self.autoBtn.text:SetText(self.auto > 0 and ("AUTO " .. self.auto) or "AUTO")
  self.autoBtn:SetLit(self.auto > 0)

  if not s then
    self:EachMachine("Refresh%s", nil)
    self.subtitle:SetText("|cffaaaaaaNot at a table|r")
    self.ledBar:Hide()
    self.controls:Hide()
    self.bottom:Hide()
    self.status:SetText("")
    self.idlePanel:Show()
    if self.replay then
      -- a replay away from any table: the machine and the record's bet and balance
      self.idlePanel:Hide()
      self.ledBar:Show()
      self:ShowReplayLEDs()
    end
    return
  end
  self.idlePanel:Hide()
  self.ledBar:Show()
  self:SetWinCaption()
  self.controls:Show()
  self.bottom:Show()

  local fair = s.verified
    and ("|cff40ff40Provably fair|r - %d spins verified against the host's seed commitment"):format(s.nonce)
    or "|cffff2020FAIRNESS CHECK FAILED - stop playing and cash out|r"
  self.fairText:SetText(fair)

  local canSpin = false
  local _, maxBet = ns.AllowedBets(s, self.game, self:SpinOpt())
  if s.practice then
    self.subtitle:SetText("|cff40c0ffPRACTICE TABLE|r |cffaaaaaa- pretend gold, nothing real moves|r")
    self.depositHint:SetText("Deposit adds pretend gold to play with.")
  elseif not s.seated then
    self.subtitle:SetText("|cffaaaaaaAt|r |cffffffff" .. ns.ShortName(s.partner) .. "'s|r |cffff8040house - not seated|r")
    self.depositHint:SetText("Reconnecting... or use the Table tab in the menu to rejoin.")
  else
    self.subtitle:SetText("|cffaaaaaaHouse of|r |cffffffff" .. ns.ShortName(s.partner) .. "|r")
    local mailing = 0
    for _, m in ipairs(s.mailSent or {}) do mailing = mailing + m.amount end
    local gMax = ns.SeatGameMax(s, self.game)
    self.depositHint:SetText("Target the host, then Deposit. Max bet: " .. ns.Money(gMax)
      .. ", top win pays up to |cffffd700" .. ns.ShortGold(ns.MaxPayout(self.game, gMax)) .. "|r"
      .. (mailing > 0 and ("  |cffffd100(" .. ns.Money(mailing, true) .. " in the mail)|r") or ""))
  end
  if not self.playing then
    local idx, list = self:BetIndex()
    while idx > 1 and list[idx] > maxBet do idx = idx - 1 end
    self.stake = list[idx]
    bet = self:CurrentBet()
    self.creditLED.value:SetText(ns.Money(s.balance))
  end
  self.creditLED.cap:SetText(s.mismatch and "|cffff4040CREDIT (MISMATCH)|r" or "CREDIT")
  local cost = ns.SpinCost(self.game, bet, false, ns.CleanOpt(self.game, self:SpinOpt()), ns.LevelsFor(s, bet, self.game)) or bet
  canSpin = s.seated and s.verified and not s.pending and bet <= maxBet and cost <= s.balance
  self.betLED.value:SetText(ns.Money(bet))
  -- a mode, a buy or a spread of chips costs a multiple of the bet: say what a spin takes
  self.betLED.cap:SetText((cost and bet > 0 and cost ~= bet)
    and ("BET  |cffffd100x" .. ns.FmtX(cost / bet) .. " = " .. ns.Money(cost, true) .. " A SPIN|r") or "BET")

  local b = self.spinButton
  if self.playing then
    b:Enable()
    b.label:SetText("|cffffffffSKIP|r")
  elseif self.auto > 0 and s.role == "player" then
    b:Enable()
    b.label:SetText("|cffffffffSTOP|r")
  elseif s.role == "player" then
    b:SetEnabled(canSpin)
    b.label:SetText(canSpin and "|cffffffffSPIN|r" or "|cff999999SPIN|r")
  else
    b:Disable()
    b.label:SetText("|cff999999HOUSE|r")
  end
  self.maxBtn:SetEnabled(not self.playing)
  self.gameBtn:SetEnabled(not self.playing and not self.awaiting and not s.pending)
  self:EachMachine("Refresh%s", s)
  if self.replay then self:ShowReplayLEDs() end
end

-- A replay from the spin checker shows the record's own bet, what it cost and
-- the balance it moved, not the table you're sitting at now.
function UI:ShowReplayLEDs()
  local r = self.replay
  if not r then return end
  local cost = r.cost or r.bet or 0
  self.betLED.value:SetText(ns.Money(r.bet or 0))
  self.betLED.cap:SetText(cost ~= (r.bet or 0) and ("BET  |cffffd100STAKED " .. ns.Money(cost, true) .. "|r") or "BET (REPLAY)")
  if not self.playing then self.creditLED.value:SetText(ns.Money(r.to or 0)) end
  if r.watch then
    -- a seat at your house, watched from My house
    if cost == (r.bet or 0) then self.betLED.cap:SetText("THEIR BET") end
    self.creditLED.cap:SetText("|cff80c0ffTHEIR BALANCE|r")
    self.subtitle:SetText("|cff80c0ffWATCHING|r |cffffffff" .. ns.ShortName(r.seat or "?") .. "|r |cffaaaaaa- spin " .. tostring(r.n)
      .. " at your house, display only|r")
    return
  end
  self.creditLED.cap:SetText("|cff40c0ffBALANCE THEN|r")
  self.subtitle:SetText("|cff40c0ffREPLAY of spin " .. tostring(r.n) .. "|r |cffaaaaaa- a re-run of the record, nothing is staked|r")
end

---------------------------------------------------------------------------
-- Spinning
---------------------------------------------------------------------------

-- The WIN LED. A new spin blanks it, but a spin started inside a play (a free spin,
-- a respin, the next round of a bonus) keeps the play's running total on show, so the
-- field never blinks out mid-feature. Every machine's StartReels calls this.
function UI:ClearWinLED()
  if self.playing then
    if self.featureHit then self:SetWinCaption(true) end
    return
  end
  self.winLED.value:SetText("")
  self:SetWinCaption(false)
end

-- The WIN LED's caption: "BONUS WIN" while a feature pays (and after it, until the next
-- spin); otherwise "WIN", plus the last bonus this slot paid at this table.
function UI:SetWinCaption(bonus)
  if bonus ~= nil then self.winBonus = bonus end
  local cap = self.winLED and self.winLED.cap
  if not cap then return end
  local last = self.lastBonus and self.lastBonus[self.game]
  if self.winBonus then
    cap:SetText("BONUS WIN")
  elseif last then
    cap:SetText("WIN  |cff9a9a9a(last bonus|r " .. compact(last.win) .. "|cff9a9a9a)|r")
  else
    cap:SetText("WIN")
  end
end

function UI:StartReels()
  if self:MachineCall(self.game, "%sStartReels") then return end
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("")
  for r = 1, 5 do self.reels[r]:Start((r - 1) * 0.05) end
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = FX.Sound("reel_loop")
end

function UI:OnSpinClicked(fromAuto, buy, opt)
  -- Gadgetzan Deathroll: the button opens, joins or starts a round (PitUI.lua)
  if self.game == "pit" and not self.playing then
    if not fromAuto then self:PitAction() end
    return
  end
  if self.playing then
    -- a deathroll rolled by hand: SPIN is your /roll
    if self.dice and self.dice.waitRoll and not fromAuto then self.dice.waitRoll() return end
    FX.rate = 4
    return
  end
  if self.auto > 0 and not fromAuto then
    self.auto = 0
    self:Refresh()
    return
  end
  self:EndReplayView()
  -- the paytable closes when you spin, unless it's pinned beside the machine
  if not (ns.db and ns.db.payPinned) then
    if self.paytable:IsShown() then self.paytable:Hide() end
    for _, mm in ipairs(UI.MACHINES) do
      local st = self:Stage(mm.id)
      if st and st.paytable:IsShown() then st.paytable:Hide() end
    end
  end
  if self.game == "roulette" and not opt and self:RouletteEmpty() then
    self.status:SetText("|cffff8060Place a chip on the layout first.|r")
    self.auto = 0
    return
  end
  local bet = self:CurrentBet()
  local ok, err = ns.Spin(bet, self.game, buy, self:SpinOpt(opt))
  if not ok then
    if err then ns.Print(err) end
    self.auto = 0
    self:Refresh()
    return
  end
  self.bet = bet
  local s = S()
  if s then self.creditLED.value:SetText(ns.Money(s.balance - (s.pending.cost or bet))) end
  FX.Sound("spin_start")
  self:StartReels()
  self.awaiting = true
  self:Refresh()
  local n = s.pending.n
  C_Timer.After(8, function()
    local s1 = S()
    if s1 and s1.pending and s1.pending.n == n and not s1.pending.seed and not s1.pending.table then
      UI.status:SetText("Host isn't answering... retrying")
      ns.RetrySpin()
      C_Timer.After(8, function()
        local s2 = S()
        if s2 and s2.pending and s2.pending.n == n and not s2.pending.seed and not s2.pending.table then
          ns.CancelSpin()
          UI:AbortSpin("|cffff4040Host didn't answer. Spin cancelled, no gold moved.|r")
        end
      end)
    end
  end)
end

function UI:AbortSpin(msg)
  self.awaiting = false
  self.auto = 0
  FX.StopSound(self.loopSound)
  self:EachMachine("%sAbort")
  for r = 1, 5 do
    local reel = self.reels[r]
    if reel.state == "spin" or reel.state == "windup" then
      local rows = {}
      for row = 1, 3 do rows[row] = pickW(E.BaseReels[r]) end
      reel:Land(rows, nil, nil, 3)
    end
  end
  self.lightMode = "idle"
  self.status:SetText(msg or "")
  self:Refresh()
end

---------------------------------------------------------------------------
-- Presentation helpers
---------------------------------------------------------------------------

local function gridCol(g, r) return { g[r][1], g[r][2], g[r][3] } end
local function valsCol(v, r) return v and { v[r][1], v[r][2], v[r][3] } or nil end

local function describeWins(wins, bet)
  table.sort(wins, function(a, b) return a.x > b.x end)
  local parts = {}
  for i = 1, min(2, #wins) do
    local w = wins[i]
    parts[#parts + 1] = ("%d x %s%s - %s"):format(w.reels, E.Symbols[w.sym].name,
      w.ways > 1 and (" (" .. w.ways .. " ways)") or "", compact(E.Payout(w.x, bet)))
  end
  local s = table.concat(parts, "   ")
  if #parts > 1 and #s > 64 then parts = { parts[1] } end -- too long for one line: keep the biggest
  if #wins > #parts then parts[#parts + 1] = ("+%d more"):format(#wins - #parts) end
  return table.concat(parts, "   ")
end

function UI:HighlightWins(g, wins, expanded)
  local hit = {}
  for w = 1, #wins do
    local win = wins[w]
    for r = 1, win.reels do
      for row = 1, 3 do
        local s = g[r][row]
        if s == win.sym or s == E.WILD then hit[r * 10 + row] = true end
      end
    end
  end
  for r = 1, 5 do
    for row = 1, 3 do
      local c = self:Cell(r, row)
      if c then
        if hit[r * 10 + row] and not (expanded and expanded[r]) then
          c.glow:SetVertexColor(1, 0.85, 0.2)
          c.glow:Show()
          FX.Pop(c.holder, 1.25, 1, 0.35)
          local x, y = FX.Pos(c)
          FX.Sparkles(x, y, 3, 40)
        elseif not hit[r * 10 + row] then
          c.dim:Show()
        end
      end
    end
  end
end

function UI:ClearHighlights()
  for r = 1, 5 do
    for row = 1, 3 do
      local c = self:Cell(r, row)
      if c then c.glow:Hide() c.dim:Hide() end
    end
  end
end

function UI:ShowOverlay(title, sub, color, hint)
  local o = self.overlay
  o.title:SetText(title)
  o.title:SetTextColor(color and color[1] or 1, color and color[2] or 0.85, color and color[3] or 0.25)
  o.rays:SetVertexColor(color and color[1] or 1, color and color[2] or 0.7, color and color[3] or 0.2)
  o.sub:SetText(sub or "")
  o.hint:SetText(hint or "")
  o:SetAlpha(0)
  o:Show()
  self.overlayActive = true
  FX.Fade(o, 0, 1, 0.2)
  FX.Pop(o.titleHolder, 0.2, 1, 0.5, Ease.outElastic)
  if self.skin and self.skin.burst then
    local x, y = FX.Pos(o.titleHolder)
    FX.ThemeBurst(self.skin.burst, x, y, 1)
  end
  if ns.Models then ns.Models.Overlay(self, title) end
end

function UI:HideOverlay(done)
  local o = self.overlay
  self.coinFountain = nil
  if ns.Models then ns.Models.HideOverlay(self) end
  FX.Fade(o, o:GetAlpha(), 0, 0.25, function()
    o:Hide()
    self.overlayActive = false
    if done then done() end
  end)
end

-- A coin (or a coloured blob) arcs from one region to another.
function UI:FlyCoin(fromRegion, toRegion, delay, onArrive, color)
  FX.Wait(delay or 0, function()
    local x0, y0 = FX.Pos(fromRegion)
    local x1, y1 = FX.Pos(toRegion)
    local p
    if color then
      p = FX.Emit({ tex = "glow", x = x0, y = y0, life = 0.5, size = 26, size2 = 18, a = 1, a2 = 1,
        r = color[1], g = color[2], b = color[3] })
    else
      p = FX.Emit({ tex = "coin", blend = "BLEND", x = x0, y = y0, life = 0.5, size = 18, size2 = 12, a = 1, a2 = 1, flip = true, flipSpeed = 14 })
    end
    local g = FX.Emit({ tex = "glow", x = x0, y = y0, life = 0.5, size = 30, a = 0.8, a2 = 0.3,
      r = color and color[1] or 1, g = color and color[2] or 0.8, b = color and color[3] or 0.2 })
    FX.Tween(0.45, function(t)
      local x = x0 + (x1 - x0) * t
      local y = y0 + (y1 - y0) * t + sin(t * pi) * 60
      if p then p.x, p.y, p.vx, p.vy = x, y, 0, 0 end
      if g then g.x, g.y, g.vx, g.vy = x, y, 0, 0 end
    end, onArrive, Ease.inOutSine)
  end)
end

function UI:FlashJackpot(key, dur)
  local j = self.jackpots[key]
  if not j then return end
  FX.Tween(dur or 1.2, function(t) j.flash:SetAlpha(abs(sin(t * pi * 6)) * (1 - t * 0.6)) end,
    function() j.flash:SetAlpha(0) end)
end

---------------------------------------------------------------------------
-- Playback of a spin result
---------------------------------------------------------------------------

-- End of every spin (both games): big-win banner, credit count-up, auto spin.
-- W is the playback's token-guarded wait.
function UI:FinishPlay(st, bet, win, s, balanceBefore, balanceAfter, W)
  local winX = win / (self.tierBase or bet)
  if ns.Models and winX < TIERS[#TIERS].x then ns.Models.HostResult(self, win, bet) end
  if winX >= TIERS[#TIERS].x and FX.Alert then FX.Alert("levelup") end -- a top-tier win
  self.tierBase = nil
  -- what this play really cost (a bought bonus or a paid mode costs more than the bet):
  -- the banner's multiple is of that, so a 100x buy that pays 120x reads 1.2x
  local paid = self.playCost
  self.playCost = nil
  if not paid or paid <= 0 then paid = bet end
  -- a slot's feature: its total stays on the WIN LED as "BONUS WIN" until the next
  -- spin, then the caption keeps it as "last bonus" for this machine (a replay
  -- from the spin checker shows BONUS WIN but isn't remembered)
  local m = MACHINE[self.game]
  if self.featureHit and not (m and m.table) then
    if not self.replay then
      self.lastBonus = self.lastBonus or {}
      self.lastBonus[self.game] = { win = win, bet = bet, cost = paid }
    end
    self:SetWinCaption(true)
  end
  local function wrapUp()
    self.playing = false
    FX.rate = 1
    self.lightMode = win > 0 and "win" or "idle"
    W(2, function() if not UI.playing then UI.lightMode = "idle" end end)
    if st.capped then self.status:SetText("|cffff8000MAX WIN REACHED|r") end
    self.winLED.value:SetText(win > 0 and ns.Money(win) or "")
    local r = self.replay
    if r and self.replayDone then
      -- the spin check was closed mid-replay: back to your own table now
      self:EndReplayView()
    elseif r then
      -- counts up to the record's balance; shows your own again if the replay is left meanwhile
      FX.CountUp(self.creditLED.value, (r.from or 0) - (r.cost or 0), r.to or 0, win > 0 and 0.6 or 0.01, function(v)
        if UI.replay ~= r then local cur = S() return ns.Money(cur and cur.balance or 0) end
        return ns.Money(v)
      end, nil, false)
    elseif s and s.role == "player" then
      FX.CountUp(self.creditLED.value, balanceBefore, balanceAfter, win > 0 and 0.6 or 0.01, ns.Money, nil, false)
    end
    self:Refresh()
    -- auto spin: self.auto counts the spins still to play
    if self.auto > 0 then
      self.auto = self.featureHit and 0 or (self.auto - 1)
      if self.auto > 0 then
        W(0.45, function()
          local cur = S()
          if UI.auto > 0 and not UI.playing and cur and cur.role == "player" then UI:OnSpinClicked(true) end
        end)
      end
      self:Refresh()
    end
    -- a watched seat's next spin may be waiting for the machine (Lobby.lua)
    ns.Fire("PLAY_FINISHED")
  end

  local tier
  for k = 1, #TIERS do if winX >= TIERS[k].x then tier = TIERS[k] break end end
  if tier then
    self.lightMode = "win"
    FX.Sound("win_big")
    FX.Voice(self.game, "bigwin")
    FX.Shake(self.content, 7, 0.5)
    local tierColor = (self.skin and self.skin.tier) or { 1, 0.82, 0.2 }
    -- the banner climbs: BIG WIN, then HUGE, MEGA... as the count passes each tier
    local climb = {}
    for k = #TIERS, 1, -1 do if TIERS[k].x <= tier.x then climb[#climb + 1] = TIERS[k] end end
    self:ShowBigWin(climb[1].name, (self.skin and self.skin.ring) or tierColor)
    self.coinFountain = 25 + climb[1].x / 10
    local count = tier.dur * 0.75 * pace()
    local base = win / winX
    local multOf = paid > bet and "WHAT YOU PAID" or "YOUR BET"
    FX.CountUp(self.bigWin.amount, 0, win, count, ns.Money)
    FX.CountUp(self.bigWin.mult, 0, win, count, function(v) return ("%.1fx " .. multOf):format(v / paid) end, nil, false)
    for k = 2, #climb do
      local t = climb[k]
      -- the count eases out (outQuad): it reaches value v at 1 - sqrt(1 - v) of its time
      local v = min(1, t.x * base / win)
      FX.Wait(count * (1 - math.sqrt(1 - v)), function()
        if not UI.overlayActive then return end
        local o = UI.bigWin
        local c = UI:BigWinTier(t.name)
        if ns.Models then ns.Models.Tier(UI, t.name) end
        FX.Pop(o.holder, 1.25, 1, 0.45, Ease.outElastic)
        local x, y = FX.Pos(o.holder)
        FX.Shockwave(x, y, 160 + k * 40, c[1], c[2], c[3])
        FX.Sparkles(x, y, 14 + k * 4, 160, c[1], c[2], c[3])
        FX.Shake(UI.content, 5 + k * 2, 0.4)
        FX.Sound(k == #climb and "feature" or "win_big")
        UI.coinFountain = 25 + t.x / 10
      end)
    end
    W(tier.dur, function()
      FX.Sound("coin")
      FX.Pop(self.bigWin.holder, 1.12, 1, 0.4)
      self.coinFountain = nil
      W(1.0, function() self:HideBigWin(wrapUp) end)
    end)
  else
    if winX >= 3 and self.nice then
      local n = self.nice
      n.text:SetText(winX >= 6 and "GREAT WIN!" or "NICE WIN!")
      n:SetAlpha(1)
      n:Show()
      FX.Pop(n, 0.4, 1, 0.35, Ease.outBack)
      local x, y = FX.Pos(self.overlay)
      local c = (self.skin and self.skin.ring) or { 1, 0.8, 0.3 }
      FX.Sparkles(x, y, 10, 90, c[1], c[2], c[3])
      FX.Wait(1.1, function() FX.Fade(n, 1, 0, 0.35, function() n:Hide() end) end)
    end
    wrapUp()
  end
end

-- A replay starts from the record's balance with its stake taken off.
function UI:ReplayStartCredit()
  local r = self.replay
  if not r then return end
  self.creditLED.value:SetText(ns.Money((r.from or 0) - (r.cost or 0)))
  self:ShowReplayLEDs()
end

function UI:Play(res, bet, win, n)
  local game = res.game or "kettles"
  if game ~= self.game then self:SetGame(game) end
  self.winLED.value:SetText("")
  self:SetWinCaption(false)
  if self:MachineCall(game, "Play%s", res, bet, win, n) then self:ReplayStartCredit() return end
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end

  self.awaiting = false
  self.playing = true
  self.bet = bet
  self.featureHit = false
  self.overlay:Hide()
  if self.bigWin then self.bigWin:Hide() end
  if ns.Models then ns.Models.HideWin(self) ns.Models.HideOverlay(self) end
  self.wheel:Hide()
  self.overlayActive = false
  for k = 1, 2 do self.boards[k].frame:Hide() end
  self.topRow:Show()
  FX.rate = 1
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end
  self:ReplayStartCredit()

  local anySpinning = false
  for r = 1, 5 do local st = self.reels[r].state if st == "spin" or st == "windup" then anySpinning = true end end
  if not anySpinning then
    FX.Sound("spin_start")
    self:StartReels()
  end

  local running = 0 -- running win (x bet) on the WIN LED
  local function addRunning(x, dur)
    local from = running
    running = running + x
    FX.CountUp(self.winLED.value, E.Payout(from, bet), E.Payout(running, bet), (dur or 0.4) * pace(), ns.Money, nil, false)
  end

  local steps = res.steps
  local i = 0
  local nextStep
  local feat -- current Stack 'N' Heat: { n, spins, super }

  -- run a list of fn(next) one after another
  local function chain(list, done)
    local k = 0
    local function go()
      if token ~= UI.playToken then return end
      k = k + 1
      if list[k] then list[k](go) elseif done then done() end
    end
    go()
  end

  ---------------------------------------------------------------- base spin
  local function landGrid(st, after)
    local g, vals = st.orig, st.vals
    local antic = {}
    local pots, lant = 0, 0
    for r = 1, 5 do
      if r >= 4 and pots >= 3 then antic[r] = "pots" end
      if r >= 3 and lant >= 2 then antic[r] = "lantern" end
      for row = 1, 3 do
        local sy = g[r][row]
        if POT_OF[sy] then pots = pots + 1 elseif sy == E.LANT then lant = lant + 1 end
      end
    end

    local elapsed = GetTime() - (self.spinStarted or GetTime())
    local first = max(0.15, 0.55 - elapsed)
    local gap = 0.2
    local potSounds, stopped = 0, 0
    local function landReel(r)
      local function doLand()
        self.reels[r].antGlow:Hide()
        if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
        local rows = gridCol(g, r)
        self.reels[r]:Land(rows, valsCol(vals, r), function()
          if token ~= UI.playToken then return end
          FX.Sound("reel_stop")
          local hasPot = false
          for row = 1, 3 do
            local c = self:Cell(r, row)
            local sy = rows[row]
            local x, y = FX.Pos(c)
            if POT_OF[sy] then
              hasPot = true
              local col = E.POTS[POT_OF[sy]].color
              FX.FireBurst(x, y - 10, 6, 0.7)
              FX.Shockwave(x, y, 70, col[1], col[2], col[3])
              FX.Pop(c.holder, 1.3, 1, 0.35)
            elseif sy == E.LANT then
              FX.Sparkles(x, y, 10, 50, 1, 0.7, 0.3)
              FX.Pop(c.holder, 1.25, 1, 0.35)
              FX.Sound("kettle")
            elseif sy == E.WILD then
              FX.Sparkles(x, y, 6, 50)
            end
          end
          if hasPot then potSounds = potSounds + 1 FX.Sound("scatter" .. min(3, potSounds)) end
          stopped = stopped + 1
          if stopped == 5 then
            FX.StopSound(self.loopSound)
            self.loopSound = nil
            after()
          end
        end, 4)
        if r < 5 then W(gap, function() landReel(r + 1) end) end
      end
      if antic[r] then
        local reel = self.reels[r]
        local isLant = antic[r] == "lantern"
        reel.antGlow:SetVertexColor(1, isLant and 0.7 or 0.45, isLant and 0.2 or 0.1)
        reel.antGlow:Show()
        FX.Tween(1.3, function(t) reel.antGlow:SetAlpha(0.5 + 0.5 * sin(t * 30)) end)
        self.antSound = FX.Sound("anticipation")
        self.status:SetText(isLant and "|cffffb040One more Lantern...|r" or "|cffff9040The Pots are boiling...|r")
        W(1.3, doLand)
      else
        doLand()
      end
    end
    W(first, function() landReel(1) end)
  end

  local function presentSpin(st, after)
    local list = {}
    if st.mystery and #st.mystery.cells > 0 then
      list[#list + 1] = function(go)
        for k = 1, #st.mystery.cells do
          local r, row = E.RC(st.mystery.cells[k])
          local c = self:Cell(r, row)
          if c then
            local x, y = FX.Pos(c)
            FX.Sparkles(x, y, 5, 50, 0.6, 0.9, 1)
            FX.Pop(c.holder, 1.2, 1, 0.3)
          end
        end
        W(0.3, go)
      end
    end
    if #st.expanded > 0 then
      list[#list + 1] = function(go)
        self.status:SetText("|cffffd100Gallywix nudges to fill the reel!|r")
        local d = 0
        for k = 1, #st.expanded do
          local r = st.expanded[k]
          local w = self.reels[r].wild
          W(d, function()
            w.icon:SetTexture(FX.Icon(E.Symbols[E.WILD].icons))
            w:SetHeight(CELL)
            w:SetAlpha(0)
            w:Show()
            FX.Tween(0.45, function(t) w:SetHeight(CELL + (VIS_H - CELL) * t) w:SetAlpha(min(1, t * 2)) end, nil, Ease.outBounce)
            local x, y = FX.Pos(w)
            FX.Sparkles(x, y, 18, 90)
            FX.Sound("nudge")
          end)
          d = d + 0.35
        end
        FX.Pop(self.mascot.holder, 1.4, 1, 0.5, Ease.outElastic)
        W(d + 0.25, go)
      end
    end
    if st.win > 0 then
      list[#list + 1] = function(go)
        local expandedSet = {}
        for k = 1, #st.expanded do expandedSet[st.expanded[k]] = true end
        self:HighlightWins(st.grid, st.wins, expandedSet)
        self.status:SetText(describeWins(st.wins, bet))
        FX.Sound(st.win >= 5 and "win_big" or "win_small")
        self.lightMode = "win"
        for r = 1, 5 do
          for row = 1, 3 do
            local c = self:Cell(r, row)
            if c and c.glow:IsShown() and random() < 0.5 then
              local x, y = FX.Pos(c)
              FX.CoinBurst(x, y, 3, 0.6)
            end
          end
        end
        addRunning(st.win, 0.6)
        W(st.win >= 5 and 1.4 or 0.9, go)
      end
    end
    -- Pots heat up (presentation only)
    if st.pots > 0 then
      list[#list + 1] = function(go)
        local d = 0
        for r = 1, 5 do
          for row = 1, 3 do
            local pidx = POT_OF[st.grid[r][row]]
            if pidx then
              local c = self:Cell(r, row)
              local pot = self.pots[pidx]
              self:FlyCoin(c, pot.holder, d, function()
                self:SetPotLevel(pidx, min(3, pot.level + 1))
                FX.Pop(pot.holder, 1.4, 1, 0.35, Ease.outElastic)
                local x, y = FX.Pos(pot.holder)
                FX.FireBurst(x, y, 6, 0.6)
              end, E.POTS[pidx].color)
              d = d + 0.12
            end
          end
        end
        FX.Sound("whoosh")
        if not st.triggered then self.status:SetText("|cffff9040The Pots simmer...|r") end
        W(d + 0.55, go)
      end
    end
    if st.lanterns >= 3 then
      list[#list + 1] = function(go)
        for r = 1, 5 do
          for row = 1, 3 do
            if st.grid[r][row] == E.LANT then
              local c = self:Cell(r, row)
              c.glow:SetVertexColor(1, 0.7, 0.2)
              c.glow:Show()
              FX.Pop(c.holder, 1.5, 1, 0.45, Ease.outElastic)
              local x, y = FX.Pos(c)
              FX.FireBurst(x, y, 10, 1)
            end
          end
        end
        FX.Sound("feature")
        self.status:SetText("|cffffb040" .. st.lanterns .. " LANTERNS!|r")
        W(1.1, go)
      end
    end
    chain(list, after)
  end

  ---------------------------------------------------------------- features
  local function trigger(st)
    self.featureHit = true
    self.lightMode = "feature"
    self:ClearHighlights()
    local colors = st.colors
    local firstCol
    for k = 1, 3 do
      local pot = E.POTS[k]
      if colors[pot.key] then
        firstCol = firstCol or pot.color
        local p = self.pots[k]
        local x, y = FX.Pos(p.holder)
        FX.FireBurst(x, y, 18, 1.3)
        FX.Shockwave(x, y, 120, pot.color[1], pot.color[2], pot.color[3])
        FX.Pop(p.holder, 1.8, 1, 0.6, Ease.outElastic)
      end
      self:SetPotLevel(k, 0)
    end
    self:Tint(1.2, 0.8, 0.6, firstCol)
    FX.Sound("freespins")
    FX.Voice("kettles", "feature")
    FX.Shake(self.content, 8, 0.5)
    local desc = {}
    desc[#desc + 1] = (colors.green and "4" or "3") .. " spins"
    if colors.purple then desc[#desc + 1] = "Hot Sauce" end
    if colors.red then desc[#desc + 1] = "2 grids" end
    if st.super then desc[#desc + 1] = "full columns x2" end
    self:ShowOverlay(E.ComboName(colors, st.super), table.concat(desc, "  -  "), firstCol)
    W(2.3, function() self:HideOverlay() nextStep() end)
  end

  local function snhStart(st)
    feat = { n = st.grids, spins = st.spins, super = st.super, colors = st.colors }
    for r = 1, 5 do self.reels[r].wild:Hide() end
    self:ShowBoards(st.grids, bet)
    self.status:SetText("|cffff8040STACK 'N' HEAT|r  |cffaaaaaa- kettles lock, new ones reset the spins|r")
    for g = 1, st.grids do
      local B = self.boards[g]
      B:SetSpins(st.spins, st.spins)
      for k = 1, #st.initial do
        local idx = st.initial[k]
        B:SetKettle(idx, st.board[idx])
      end
    end
    -- the triggering Pots become kettles
    W(0.35, function()
      for g = 1, st.grids do
        local B = self.boards[g]
        for k = 1, #st.initial do
          local c = B.cells[st.initial[k]]
          local x, y = FX.Pos(c)
          FX.FireBurst(x, y, 8, 0.8)
          FX.Pop(c.holder, 1.4, 1, 0.35)
        end
      end
      if #st.initial > 0 then FX.Sound("kettle") end
      -- top up to 3-10 kettles
      local d = 0.35
      for k = 1, #st.added do
        local idx = st.added[k]
        W(d, function()
          for g = 1, st.grids do
            local B = self.boards[g]
            local c = B.cells[idx]
            B:SetKettle(idx, st.board[idx])
            FX.Pop(c.holder, 1.7, 1, 0.35)
            local x, y = FX.Pos(c)
            FX.FireBurst(x, y, 10, 0.9)
          end
          FX.Sound("slam")
        end)
        d = d + 0.18
      end
      W(d + 0.5, nextStep)
    end)
  end

  local function snhCollect(st)
    local B = self.boards[st.grid]
    local col = st.col
    for row = 1, 3 do
      local c = B.cells[(col - 1) * 3 + row]
      c.glow:SetVertexColor(1, 0.8, 0.2)
      c.glow:Show()
      FX.Pop(c.holder, 1.3, 1, 0.3)
      self:FlyCoin(c, self.winLED, 0.1 * row)
    end
    FX.Sound("collect")
    self.status:SetText(("|cffffd100Full column!|r  %s%s"):format(compact(E.Payout(st.amount, bet)),
      st.mult > 1 and "  |cffff8040(SUPER x2)|r" or ""))
    addRunning(st.amount, 0.5)
    B:AddWin(st.amount)
    W(0.7, function()
      for row = 1, 3 do
        local c = B.cells[(col - 1) * 3 + row]
        local x, y = FX.Pos(c)
        FX.FireBurst(x, y, 6, 0.7)
        setEmpty(c)
      end
      if st.lit then
        B:SetFlame(col, true)
        local fl = B.flames[col]
        FX.Pop(fl, 1.8, 1, 0.5, Ease.outElastic)
        local x, y = FX.Pos(fl)
        FX.FireBurst(x, y, 14, 1)
        FX.Shockwave(x, y, 80, 1, 0.5, 0.1)
        FX.Sound("slam")
        self.status:SetText(("|cffff3010%s|r is lit!"):format(GRAND_LETTERS[col]))
      end
      if st.grand then
        W(0.6, function()
          FX.Sound("jackpot")
          FX.Voice("kettles", "bigwin", true)
          FX.Shake(self.content, 12, 0.8)
          self:FlashJackpot("GRAND", 2.5)
          self:ShowOverlay("GRAND JACKPOT!", ns.Money(E.Payout(E.JACKPOTS.GRAND, bet)), { 1, 0.3, 0.1 })
          self.coinFountain = 60
          addRunning(E.JACKPOTS.GRAND, 1.5)
          B:AddWin(E.JACKPOTS.GRAND)
          W(3.4, function() self:HideOverlay() W(0.3, nextStep) end)
        end)
      else
        W(st.lit and 0.6 or 0.3, nextStep)
      end
    end)
  end

  local function snhSpin(st)
    -- every empty spot spins like a little reel, then the columns stop left to right
    local spun, lastSpin = {}, false
    for g = 1, #st.grids do
      if st.grids[g].spun then
        local B = self.boards[g]
        B:SpinEmpties(feat.colors and feat.colors.purple)
        spun[#spun + 1] = g
        if B.left == 1 then lastSpin = true end
      end
    end
    FX.Sound("spin_start")
    FX.StopSound(self.loopSound)
    self.loopSound = FX.Sound("reel_loop")
    local at = 0.55
    for col = 1, 5 do
      local slow = lastSpin and col >= 4
      if slow then at = at + 0.45 end
      if lastSpin and col == 4 then
        W(at - 0.45, function()
          self.antSound = FX.Sound("anticipation")
          self.status:SetText("|cffff8040Last spin...|r")
        end)
      end
      W(at, function()
        local landedHere = false
        for k = 1, #spun do
          local g = spun[k]
          if self.boards[g]:StopColumn(col, st.grids[g].pre) then landedHere = true end
        end
        FX.Sound(landedHere and "slam" or "reel_stop")
        if col == 5 then
          FX.StopSound(self.loopSound)
          self.loopSound = nil
          if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
        end
      end)
      at = at + 0.14
    end
    W(at + 0.1, function()
      local wait, anyLand, anySauce = 0.35, false, false
      for g = 1, #st.grids do
        local gs = st.grids[g]
        local B = self.boards[g]
        if gs.spun then
          if #gs.landed > 0 then anyLand = true end
          for k = 1, #gs.sauce do
            local c = B.cells[gs.sauce[k]]
            local x, y = FX.Pos(c)
            FX.Shockwave(x, y, 100, 0.8, 0.3, 1)
            anySauce = true
          end
          if #gs.sauce > 0 then
            -- pour: sauce flies to every kettle, then values update
            local d = 0.45
            for k = 1, #gs.sauce do
              local from = B.cells[gs.sauce[k]]
              for idx = 1, 15 do
                if gs.pre[idx] and not gs.pre[idx].sauce then
                  self:FlyCoin(from, B.cells[idx], d * pace(), nil, { 0.8, 0.3, 1 })
                end
              end
              d = d + 0.35
            end
            W(d + 0.45, function()
              B:Show(gs.board)
              for idx = 1, 15 do
                if gs.board[idx] then FX.Pop(B.cells[idx].holder, 1.25, 1, 0.3) end
              end
              FX.Sound("collect")
            end)
            wait = max(wait, d + 1.0)
          else
            B:Show(gs.board)
          end
          B:SetSpins(gs.left, feat.spins)
          if gs.extra then
            self.status:SetText("|cffffd100Nothing yet... the spins come round again!|r")
            FX.Sound("freespins")
            wait = max(wait, 1.0)
          end
        end
      end
      if anyLand then
        FX.Shake(self.content, 3, 0.25)
        self.status:SetText("|cffff9040Kettle! Spins reset.|r")
        wait = max(wait, 0.6)
      end
      if anySauce then
        FX.Sound("bribe")
        self.status:SetText("|cffd080ffHOT SAUCE! Every kettle gets hotter.|r")
      end
      W(wait, nextStep)
    end)
  end

  local function snhEnd(st)
    self.status:SetText("|cffffd100Collecting...|r")
    local d = 0.3
    for g = 1, #st.grids do
      local B = self.boards[g]
      local board = st.grids[g].board
      for idx = 1, 15 do
        local v = board[idx]
        if v then
          W(d, function()
            local c = B.cells[idx]
            FX.Pop(c.holder, 1.35, 1, 0.25)
            c.glow:SetVertexColor(1, 0.8, 0.2)
            c.glow:Show()
            local value = E.CellValue(v)
            self:FlyCoin(c, self.winLED, 0, function() addRunning(value, 0.15) end)
            B:AddWin(value)
            FX.Sound("coin")
            if v.jp then
              FX.Sound("jackpot")
              self:FlashJackpot(v.jp)
              self.status:SetText(JP_TEXT[v.jp] .. " |cffffd100JACKPOT!|r")
            end
          end)
          d = d + (v.jp and 0.9 or 0.16)
        end
      end
    end
    W(d + 0.6, function()
      self:ShowOverlay("STACK 'N' HEAT WIN", ns.Money(E.Payout(st.total, bet)), { 1, 0.6, 0.15 })
      FX.Sound("win_big")
      self.coinFountain = 20
      W(2.3, function()
        self:HideOverlay()
        self:HideBoards()
        self:Tint(1, 1, 1, nil)
        self.lightMode = "win"
        feat = nil
        nextStep()
      end)
    end)
  end

  local function wheelSpin(st)
    local w = self.wheel
    w:SetAlpha(0)
    w:Show()
    FX.Fade(w, 0, 1, 0.3)
    self.status:SetText("")
    self.lightMode = "feature"
    FX.Sound("feature")
    local count = #w.slots
    local step = 2 * pi / count
    local desired = (-(st.slot - 1) * step) % (2 * pi)
    local a0 = w.angle
    local target = a0 + 2 * pi * 4 + ((desired - a0) % (2 * pi))
    local nudge = random() < 0.35 -- presentation only
    local stopAt = nudge and (target - step) or target
    local lastTop = self:LayoutWheel()
    W(0.6, function()
      FX.Tween(4.2 * pace(), function(t)
        w.angle = a0 + (stopAt - a0) * t
        local top = self:LayoutWheel()
        if top ~= lastTop then lastTop = top FX.Sound("click") end
      end, function()
        local function landed()
          w.angle = target
          self:LayoutWheel()
          local sl = w.slots[st.slot]
          FX.Pop(sl, 1.8, 1, 0.5, Ease.outElastic)
          local x, y = FX.Pos(sl)
          FX.Sparkles(x, y, 20, 60)
          FX.Shockwave(x, y, 120, 1, 0.8, 0.3)
          if st.result == "GRAND" or st.result == "MAJOR" then
            FX.Sound("jackpot")
            FX.Shake(self.content, st.result == "GRAND" and 12 or 7, 0.7)
            self:FlashJackpot(st.result, 2.5)
            W(1.0, function()
              FX.Fade(w, 1, 0, 0.3, function() w:Hide() end)
              self:ShowOverlay(st.result .. " JACKPOT!", ns.Money(E.Payout(st.win, bet)), JP_COLORS[st.result])
              self.coinFountain = st.result == "GRAND" and 60 or 30
              addRunning(st.win, 1.2)
              W(3.0, function() self:HideOverlay() W(0.3, nextStep) end)
            end)
          else
            FX.Sound("freespins")
            W(1.2, function()
              FX.Fade(w, 1, 0, 0.3, function() w:Hide() end)
              nextStep()
            end)
          end
        end
        if nudge then
          W(0.5, function()
            FX.Sound("nudge")
            self.status:SetText("|cffffd100Gallywix gives it a nudge...|r")
            local a1 = w.angle
            FX.Tween(0.55, function(t) w.angle = a1 + (target - a1) * t self:LayoutWheel() end, landed, Ease.outBack)
          end)
        else
          landed()
        end
      end, Ease.outCubic)
    end)
  end

  ---------------------------------------------------------------- finish
  local function finish(st)
    self:FinishPlay(st, bet, win, s, balanceBefore, balanceAfter, W)
  end

  ---------------------------------------------------------------- dispatcher
  nextStep = function()
    if token ~= UI.playToken then return end
    i = i + 1
    local st = steps[i]
    if not st then return end
    local t = st.type
    if t == "spin" then
      landGrid(st, function() presentSpin(st, nextStep) end)
    elseif t == "trigger" then
      trigger(st)
    elseif t == "snh_start" then
      snhStart(st)
    elseif t == "snh_collect" then
      snhCollect(st)
    elseif t == "snh_spin" then
      snhSpin(st)
    elseif t == "snh_end" then
      snhEnd(st)
    elseif t == "wheel" then
      wheelSpin(st)
    elseif t == "done" then
      finish(st)
    else
      nextStep()
    end
  end
  nextStep()
end

---------------------------------------------------------------------------
-- Trade helper (sits next to the Blizzard trade window)
---------------------------------------------------------------------------

-- The helper's status line: colour and word per state.
UI.TRADE_STATES = {
  ok = { 0.25, 0.9, 0.3, "AGREED" }, wait = { 1, 0.82, 0.2, "WAITING" }, check = { 0.4, 0.75, 1, "CHECK IT" },
  stop = { 1, 0.25, 0.2, "STOP" }, none = { 0.6, 0.6, 0.6, "NOT COUNTED" },
}

-- Beside the trade window on whichever side has room, else under it; never off screen.
function UI.PlaceTradeHelper(h)
  h:ClearAllPoints()
  local w = 228
  local left = TradeFrame.GetLeft and TradeFrame:GetLeft()
  local right = TradeFrame.GetRight and TradeFrame:GetRight()
  local screen = UIParent and UIParent.GetRight and UIParent:GetRight()
  local fitsRight = not (type(right) == "number" and type(screen) == "number") or right + w <= screen
  local fitsLeft = type(left) == "number" and left - w >= 0
  if fitsRight then
    h:SetPoint("TOPLEFT", TradeFrame, "TOPRIGHT", 4, -20)
    return "right"
  elseif fitsLeft then
    h:SetPoint("TOPRIGHT", TradeFrame, "TOPLEFT", -4, -20)
    return "left"
  end
  h:SetPoint("TOP", TradeFrame, "BOTTOM", 0, -4)
  return "below"
end

local helper
local function showTradeHelper(role, partner)
  if not helper then
    -- a note only: Blizzard's own Trade button accepts (an ACCEPT button here did the same
    -- thing and confused people, owner 2026-12-08)
    helper = CreateFrame("Frame", nil, TradeFrame)
    ns.TradeHelper = helper
    helper:SetSize(220, 76)
    local bg = tex(helper, "BACKGROUND", "panel")
    bg:SetAllPoints()
    if helper.SetClampedToScreen then helper:SetClampedToScreen(true) end
    -- the status line: a coloured strip and one word, readable at a glance
    helper.strip = helper:CreateTexture(nil, "ARTWORK")
    helper.strip:SetTexture("Interface\\Buttons\\WHITE8X8")
    helper.strip:SetPoint("TOPLEFT", 6, -6)
    helper.strip:SetPoint("TOPRIGHT", -6, -6)
    helper.strip:SetHeight(3)
    helper.status = text(helper, FRIZ, 10, "OUTLINE")
    helper.status:SetPoint("TOP", 0, -12)
    helper.text = text(helper, FRIZ, 11, "OUTLINE")
    helper.text:SetPoint("TOP", 0, -28)
    helper.text:SetWidth(196)
    -- the gold check: did the agreed amount really go in, and what did they put in
    helper.fill = text(helper, FRIZ, 10, "OUTLINE")
    helper.fill:SetPoint("TOP", helper.text, "BOTTOM", 0, -6)
    helper.fill:SetWidth(196)
    helper.refill = pill(helper, "REFILL", 80, 20, function() ns.RefillTrade() end, { 0.15, 0.45, 0.6 })
    helper.refill:SetPoint("BOTTOM", 0, 8)
    helper.refill:Hide()
  end
  UI.PlaceTradeHelper(helper)
  local txt, state
  if role == "player" then
    local s = S()
    local pd = s and ns.FreshAgreement(s.pendingDeposit)
    local pay = s and ns.IntentOf(partner, "pay")
    local quiet = pd and not pd.acked and GetTime() - pd.t > ns.ANSWER_SECONDS
    state = quiet and "stop" or pd and (pd.acked and "ok" or "wait") or pay and "check" or "none"
    txt = quiet and ("|cffff4040The house's addon hasn't answered.|r\nDon't put gold in: it won't\nbe counted. They need the\naddon on, same version.")
      or pd and ("Depositing " .. ns.Money(pd.amount) .. "\n" .. (pd.acked and "|cff40ff40the house accepted|r" or "|cffffd040waiting for the house to accept|r"))
      or pay and ("Cash-out of " .. ns.Money(pay.amount) .. "\nfrom the house. Check it,\nthen press Trade.")
      or "Not a table trade:\nit won't be counted.\nTo deposit, press DEPOSIT first."
  else
    local pp = ns.db.house.pendingPayout
    local a = ns.db.house.accounts[partner]
    local dep = ns.IntentOf(partner, "dep")
    pp = ns.FreshAgreement(pp)
    local quiet = pp and pp.name == partner and not pp.acked and GetTime() - pp.t > ns.ANSWER_SECONDS
    state = quiet and "stop" or (pp and pp.name == partner) and (pp.acked and "ok" or "wait") or dep and "check" or "none"
    txt = quiet and ("|cffff4040" .. ns.ShortName(partner) .. "'s addon hasn't answered.|r\nDon't put gold in: it won't\nbe counted. They need the\naddon on, same version.")
      or (pp and pp.name == partner) and ("Paying out " .. ns.Money(pp.amount) .. " to " .. ns.ShortName(partner) .. "\n"
        .. (pp.acked and "|cff40ff40they accepted|r" or "|cffffd040waiting for them to accept|r"))
      or dep and (ns.ShortName(partner) .. " is depositing " .. ns.Money(dep.amount) .. ".\nTheir balance after: " .. ns.Money((a and a.balance or 0) + dep.amount) .. ".\nCheck it, then press Trade.")
      or ("Not a table trade:\nit won't be counted")
  end
  helper.text:SetText(txt)
  ns.TradeHelperText = txt
  -- the gold check (Session.lua FillTrade / CheckTradeFill)
  local t = ns.trade
  local lines, refill = {}, false
  if t and t.partner == partner then
    if t.fillWant then
      if t.fillOK == nil then
        lines[#lines + 1] = "|cffaaaaaaPutting in " .. ns.Money(t.fillWant) .. "...|r"
      elseif t.fillOK then
        lines[#lines + 1] = "|cff40ff40" .. ns.Money(t.fillWant) .. " is in. Check it, then press Trade.|r"
      else
        lines[#lines + 1] = "|cffff4040Enter " .. ns.Money(t.fillWant) .. " in your gold box yourself.|r"
          .. ((t.fillHave or 0) > 0 and ("\n|cffff4040It shows " .. ns.Money(t.fillHave) .. " now.|r") or "")
        refill = true
        state = "stop"
      end
    end
    -- what they put in, against what was agreed for them to give
    local want
    if role == "player" then
      local pay = ns.IntentOf(partner, "pay")
      want = pay and pay.amount
    else
      local dep = ns.IntentOf(partner, "dep")
      want = dep and dep.amount
    end
    local got = t.targetMoney or 0
    if want and got > 0 and got ~= want then
      lines[#lines + 1] = "|cffff4040They put in " .. ns.Money(got) .. ", not " .. ns.Money(want) .. ". Don't press Trade.|r"
      state = "stop"
    end
  end
  local fillText = table.concat(lines, "\n")
  helper.fill:SetText(fillText)
  ns.TradeFillText = fillText
  helper.refill:SetShown(refill)
  local nl = select(2, txt:gsub("\n", "")) + 1 + (fillText ~= "" and select(2, fillText:gsub("\n", "")) + 1 or 0)
  local st = UI.TRADE_STATES[state] or UI.TRADE_STATES.none
  helper.strip:SetVertexColor(st[1], st[2], st[3], 0.9)
  helper.status:SetText(("|cff%02x%02x%02x%s|r"):format(floor(st[1] * 255), floor(st[2] * 255), floor(st[3] * 255), st[4]))
  helper.state = state
  helper:SetHeight(max(88, 42 + nl * 14 + (refill and 28 or 0)))
  helper.role, helper.partner = role, partner
  helper:Show()
end

---------------------------------------------------------------------------
-- Popups
---------------------------------------------------------------------------

StaticPopupDialogs["BILGEWATERCASINO_INVITE"] = {
  text = "%s wants to play Bilgewater Casino games with you as the house.\n\nThey'll trade you gold to play with. Max bets are limited so you can always cover the biggest win. Host the game?",
  button1 = "Host",
  button2 = "Decline",
  OnAccept = function(_, data) ns.HouseSeat(data) end,
  OnCancel = function(_, data, reason)
    if reason == "clicked" then ns.Send(data, "DEC", "declined") end
  end,
  timeout = 60, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs["BILGEWATERCASINO_CASHOUT"] = {
  text = "%s wants to cash out %s by trade.\n\nOpen a trade and pay them now? (Target them first.)",
  button1 = "Pay Out",
  button2 = "Later",
  OnAccept = function(_, data) ns.HousePayout(data.name, data.amount) end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs["BILGEWATERCASINO_CASHOUT_MAIL"] = {
  text = "%s wants %s mailed to them.\n\nVisit a mailbox: the House panel there has a Mail button for them.",
  button1 = "OK",
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs["BILGEWATERCASINO_CASHMODE"] = {
  text = ns.TABLE_MAIL and "Cash out %s?\n\nBy trade is instant when you're standing with the host. By mail works from anywhere but can take up to an hour to arrive."
    or "Cash out %s by trade?\n\nStand next to the host and accept their trade. If they're away, it stays on the debt board until they pay.",
  button1 = "By Trade",
  button2 = "Cancel",
  button3 = ns.TABLE_MAIL and "By Mail" or nil,
  OnAccept = function() ns.RequestCashout("trade") end,
  OnAlt = function() ns.RequestCashout("mail") end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

---------------------------------------------------------------------------
-- Wiring
---------------------------------------------------------------------------

ns.On("LOADED", function() UI:Build() UI:Refresh() end)
ns.On("TOGGLE_UI", function(forceShow)
  UI:Build()
  if UI.frame:IsShown() and not forceShow then UI.frame:Hide() else UI.frame:Show() UI:Refresh() end
end)
ns.On("SESSION_CHANGED", function()
  local s = S()
  local seated = s and s.seated
  if seated and not UI.hadSession and UI.game then FX.Voice(UI.game, "hello", true) end
  UI.hadSession = seated and true or false
  if s and not UI.frame:IsShown() then UI.frame:Show() end
  if not s then UI.auto = 0 UI.playing = false end
  if UI.awaiting and not (s and s.pending) then UI:AbortSpin() return end
  UI:Refresh()
end)
ns.On("SPIN_SENT", function() ns.Fair.MarkBusy() UI:Refresh() end)
ns.On("SPIN_RESULT", function(res, bet, win, n)
  ns.Fair.MarkBusy()
  UI.frame:Show()
  UI.stake = bet
  UI.replay, UI.replayDone = nil, nil
  local s = S()
  UI.playCost = s and s.lastSpin and s.lastSpin.n == n and s.lastSpin.cost or nil
  UI:Play(res, bet, win, n)
end)
ns.On("FAIRNESS", function()
  UI:AbortSpin("|cffff2020FAIRNESS CHECK FAILED|r")
end)
ns.On("INVITE", function(sender)
  local dialog = StaticPopup_Show("BILGEWATERCASINO_INVITE", ns.ShortName(sender))
  if dialog then dialog.data = sender end
end)
ns.On("CASHOUT_REQUEST", function(player, amount, mode)
  if mode == "mail" then
    StaticPopup_Show("BILGEWATERCASINO_CASHOUT_MAIL", ns.ShortName(player), ns.Money(amount, true))
    return
  end
  local dialog = StaticPopup_Show("BILGEWATERCASINO_CASHOUT", ns.ShortName(player), ns.Money(amount, true))
  if dialog then dialog.data = { name = player, amount = amount } end
end)
ns.On("TRADE_SHOW", showTradeHelper)
ns.On("TRADE_FILL", function(t)
  if helper and helper:IsShown() and helper.partner == t.partner then showTradeHelper(helper.role, helper.partner) end
end)
ns.On("TRADE_CLOSED", function() if helper then helper:Hide() end end)

-- Auto cash-out stops autospin.
ns.On("AUTO_CASHOUT", function()
  if UI.auto and UI.auto > 0 then
    UI.auto = 0
    if UI.Refresh then UI:Refresh() end
  end
end)
