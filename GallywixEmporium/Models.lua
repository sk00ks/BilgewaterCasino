-- 3D models from the game client on the big moments: your own character beside
-- the big-win banner and the bonus overlays (cheering, applauding, dancing), the
-- machine's boss or beast on the other side, and a spell effect behind the
-- banner. Everything here is already in the WoW client; nothing ships with us.
--
-- Cosmetic only: no result, payout or message depends on it, and it is off with
-- ns.db.noModels. Every model has a fallback: if the client doesn't have it
-- (nothing loads), the frame stays hidden and the overlay looks as it always did.
--
-- The spell-effect file IDs, the creature display IDs and two client quirks (a
-- model frame must be shown before SetModel on 1.15/Forever; set the camera again
-- in OnModelLoaded) were learned from Gamble Mate, used under its MIT licence:
--   Copyright (c) 2026 Gamble Mate Contributors
--   Permission is hereby granted, free of charge, to any person obtaining a copy of
--   this software and associated documentation files, to deal in the Software
--   without restriction, subject to: the above copyright notice and this permission
--   notice shall be included in all copies or substantial portions of the Software.
--   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND.
-- None of its code is copied; the IDs are facts about the client.
local ADDON, ns = ...
local FX = ns.FX
local M = {}
ns.Models = M

-- Character animations (AnimationData IDs, the same in every client since 1.x)
local A = { STAND = 0, EXCLAIM = 64, BOW = 66, WAVE = 67, CHEER = 68, DANCE = 69, LAUGH = 70,
  ROAR = 74, APPLAUD = 80, FLEX = 82, POINT = 84, SPELL = 54, BATTLEROAR = 55 }
M.ANIM = A

-- Spell-effect models (FileDataIDs) by name. Unverified on Forever: see CHECK list.
local FXM = {
  holySmite = 166328, avengingWrath = 166782, arcaneBurst = 165578, lightning = 165780,
  frostNova = 166210, waterBurst = 166368, frostBurst = 166371, fireBurst = 166119,
  inferno = 166675, breath = 166189, shadowBurst = 166799, shadowFissure = 166791,
  spiritWolves = 165619, roar = 166065, bloodRage = 165665, thunder = 167120, bomb = 165813,
}
M.EFFECTS = FXM

-- The banner's effect climbs with the tier, like its colour (uncommon -> legendary).
M.TIER_FX = {
  ["BIG WIN"] = "holySmite", ["HUGE WIN"] = "lightning", ["MEGA WIN"] = "avengingWrath",
  ["EPIC WIN"] = "shadowFissure", ["LEGENDARY WIN"] = "inferno",
}
-- What your character does at each tier (played in turn, looping).
M.TIER_ANIMS = {
  ["BIG WIN"] = { A.CHEER },
  ["HUGE WIN"] = { A.APPLAUD, A.CHEER },
  ["MEGA WIN"] = { A.FLEX, A.CHEER, A.ROAR },
  ["EPIC WIN"] = { A.DANCE, A.CHEER },
  ["LEGENDARY WIN"] = { A.DANCE, A.LAUGH, A.CHEER, A.DANCE },
}

-- Each machine's bonus effect, and its boss or beast where one fits the theme.
-- mascot: creature display ID, with its own camera; anims: what it does on a bonus.
M.GAME = {
  kettles = { fx = "bomb" },
  wolves = { fx = "spiritWolves", mascot = { id = 14575, scale = 1.0, z = -0.04, anims = { A.ROAR, A.STAND } } },     -- Timber Wolf
  worgen = { fx = "roar" },
  faire = { fx = "arcaneBurst" },
  bass = { fx = "waterBurst" },
  heist = { fx = "shadowBurst" },
  crew = { fx = "shadowFissure", mascot = { id = 15945, scale = 0.92, z = -0.04, anims = { A.SPELL, A.STAND } } },  -- Kel'Thuzad
  anubis = { fx = "shadowFissure" },
  boars = { fx = "bloodRage" },
  murlocs = { fx = "frostNova", mascot = { id = 617, scale = 0.86, z = -0.02, anims = { A.CHEER, A.STAND } } },     -- Murloc
  winds = { fx = "lightning" },
  treats = { fx = "arcaneBurst" },
  wanted = { fx = "bomb" },
  booty = { fx = "waterBurst" },
  onyxia = { fx = "breath", mascot = { id = 8570, scale = 0.88, z = -0.08, anims = { A.ROAR, A.STAND } } },        -- Onyxia
  kodo = { fx = "thunder", mascot = { id = 14349, scale = 1.18, z = -0.08, anims = { A.ROAR, A.STAND } } },        -- Great Kodo
  azshara = { fx = "frostBurst" },
  vault = { fx = "avengingWrath" },
  roulette = { fx = "holySmite" },
  keno = { fx = "arcaneBurst" },
  dice = { fx = "bloodRage" },
  blackjack = { fx = "holySmite" },
  firelands = { fx = "inferno", mascot = { id = 12129, scale = 0.92, z = -0.04, anims = { A.SPELL, A.STAND } } },  -- Baron Geddon
  plinko = { fx = "holySmite" },
  lunar = { fx = "arcaneBurst" },
  smokywood = { fx = "frostNova" },
  arena = { fx = "thunder", mascot = { id = 15289, scale = 1.05, z = -0.06, anims = { A.ROAR, A.STAND } } },       -- Razzashi Raptor
}

function M.Enabled() return not (ns.db and ns.db.noModels) end

local function try(obj, method, ...)
  local f = obj and obj[method]
  if type(f) ~= "function" then return false end
  return pcall(f, obj, ...)
end

-- Did the model frame actually get a model? (nil when the client can't say)
local function loaded(m)
  if type(m.GetModelFileID) ~= "function" then return nil end
  local ok, id = pcall(m.GetModelFileID, m)
  if not ok then return nil end
  return (type(id) == "number" and id > 0) or (type(id) ~= "number" and id ~= nil)
end

-- Still on screen? (its overlay may have been hidden under it)
local function visible(f)
  if type(f.IsVisible) == "function" then return f:IsVisible() and true or false end
  return f:IsShown() and true or false
end

---------------------------------------------------------------------------
-- A character slot: your own character or a creature, playing a list of anims
---------------------------------------------------------------------------
local function newActor(parent, w, h)
  local m = CreateFrame("PlayerModel", nil, parent)
  m:SetSize(w, h)
  try(m, "SetKeepModelOnHide", true)
  m:Hide()
  m.pose = function(self)
    try(self, "SetPortraitZoom", 0)
    if self.cam then
      try(self, "SetPosition", 0, 0, self.cam.z or 0)
      try(self, "SetCamDistanceScale", self.cam.scale or 1)
    else
      try(self, "SetCamDistanceScale", 1.15)
    end
    try(self, "SetFacing", self.facing or 0)
    if self.anims then try(self, "SetAnimation", self.anims[self.step or 1] or A.STAND) end
  end
  try(m, "SetScript", "OnModelLoaded", function(self) self:pose() end)
  -- an emote plays once: step to the next one about every 2 seconds, looping
  m.Tick = function(self)
    if not self.anims then return end
    if not visible(self) then return M.StopActor(self) end
    self.step = (self.step or 1) % #self.anims + 1
    try(self, "SetAnimation", self.anims[self.step])
    self.timer = FX.Wait(2.1, function() self:Tick() end)
  end
  return m
end

-- show = "player" or a creature table; anims: list of animation IDs
local function play(m, who, anims, facing)
  if not M.Enabled() or not who then return M.StopActor(m) end
  FX.Cancel(m.timer)
  m.anims, m.step, m.facing = anims or { A.CHEER }, 1, facing or 0
  m:Show() -- shown before the model is set (1.15/Forever)
  local ok
  if who == "player" then
    m.cam = nil
    ok = try(m, "SetUnit", "player")
  else
    m.cam = who
    try(m, "ClearModel")
    ok = try(m, "SetDisplayInfo", who.id)
  end
  if not ok then m:Hide() return false end
  m:pose()
  m.timer = FX.Wait(2.1, function() m:Tick() end)
  -- the client may not have it: nothing loaded after a moment means hide (the overlay
  -- underneath is complete without it)
  FX.Wait(0.6, function() if m:IsShown() and loaded(m) == false then M.StopActor(m) end end)
  return true
end

function M.StopActor(m)
  if not m then return end
  FX.Cancel(m.timer)
  m.timer, m.anims = nil, nil
  m:Hide()
end

-- Re-aim the current loop at a new list of anims (a tier climbed).
local function retarget(m, anims)
  if not m:IsShown() then return end
  m.anims, m.step = anims, 1
  try(m, "SetAnimation", anims[1])
end

---------------------------------------------------------------------------
-- A spell effect, replayed while it's up (most effects play once)
---------------------------------------------------------------------------
local function newEffect(parent, size)
  local e = CreateFrame("PlayerModel", nil, parent)
  e:SetSize(size, size)
  e:Hide()
  local function cam(self)
    try(self, "SetPortraitZoom", 0)
    try(self, "SetPosition", 0, 0, 0)
    try(self, "SetCamDistanceScale", self.scale or 1.25)
    try(self, "SetFacing", 0)
    try(self, "SetAnimation", 0)
  end
  e.cam = cam
  try(e, "SetScript", "OnModelLoaded", cam)
  return e
end

local function burst(e)
  if not e.file then return end
  if not visible(e) then return M.StopEffect(e) end
  try(e, "ClearModel")
  try(e, "SetModel", e.file)
  e:cam()
  e.timer = FX.Wait(1.6, function() burst(e) end)
end

local function effect(e, name, scale)
  FX.Cancel(e.timer)
  local file = name and FXM[name]
  if not M.Enabled() or not file then e.file = nil e:Hide() return false end
  e.file, e.name, e.scale = file, name, scale or 1.25
  e:Show() -- shown before SetModel (1.15/Forever)
  burst(e)
  FX.Wait(0.6, function() if e:IsShown() and loaded(e) == false then M.StopEffect(e) end end)
  return true
end

function M.StopEffect(e)
  if not e then return end
  FX.Cancel(e.timer)
  e.file, e.timer = nil, nil
  e:Hide()
end

---------------------------------------------------------------------------
-- Wiring into the machine's overlays (UI.lua calls these)
---------------------------------------------------------------------------

-- Build the model frames on the big-win banner and the bonus overlay.
function M.Attach(UI)
  local function kit(o, anchor)
    local base = o:GetFrameLevel()
    local k = {}
    k.fx = newEffect(o, 320)
    k.fx:SetPoint("CENTER", anchor, "CENTER", 0, 0)
    k.fx:SetFrameLevel(base + 1)
    k.me = newActor(o, 170, 230)
    k.me:SetPoint("RIGHT", anchor, "LEFT", 28, -10)
    k.me:SetFrameLevel(base + 1)
    k.boss = newActor(o, 190, 230)
    k.boss:SetPoint("LEFT", anchor, "RIGHT", -28, -10)
    k.boss:SetFrameLevel(base + 1)
    if anchor.SetFrameLevel then anchor:SetFrameLevel(base + 3) end
    return k
  end
  UI.models = { win = kit(UI.bigWin, UI.bigWin.holder), bonus = kit(UI.overlay, UI.overlay.titleHolder) }
end

local function stopKit(k)
  if not k then return end
  M.StopActor(k.me)
  M.StopActor(k.boss)
  M.StopEffect(k.fx)
end

local function bossFor(game) local g = M.GAME[game] return g and g.mascot end

-- The big-win banner opened at a tier.
function M.BigWin(UI, tier)
  local k = UI.models and UI.models.win
  if not k then return end
  if not M.Enabled() then return stopKit(k) end
  play(k.me, "player", M.TIER_ANIMS[tier] or M.TIER_ANIMS["BIG WIN"], 0.45)
  local boss = bossFor(UI.game)
  if boss then play(k.boss, boss, boss.anims, -0.55) else M.StopActor(k.boss) end
  effect(k.fx, M.TIER_FX[tier] or "holySmite")
end

-- The count passed another tier: bigger reaction, bigger effect.
function M.Tier(UI, tier)
  local k = UI.models and UI.models.win
  if not k or not M.Enabled() then return end
  retarget(k.me, M.TIER_ANIMS[tier] or M.TIER_ANIMS["BIG WIN"])
  if k.fx:IsShown() then effect(k.fx, M.TIER_FX[tier]) end
end

-- A bonus overlay: a trigger (point and shout) or a feature's total (applaud).
function M.Overlay(UI, title)
  local k = UI.models and UI.models.bonus
  if not k then return end
  if not M.Enabled() then return stopKit(k) end
  local total = type(title) == "string" and (title:find("WIN$") or title:find("PAID$") or title:find("COMPLETE$"))
  play(k.me, "player", total and { A.APPLAUD, A.CHEER } or { A.EXCLAIM, A.CHEER }, 0.45)
  local boss = bossFor(UI.game)
  if boss then play(k.boss, boss, boss.anims, -0.55) else M.StopActor(k.boss) end
  local g = M.GAME[UI.game]
  effect(k.fx, g and g.fx or "holySmite", 1.4)
end

function M.HideWin(UI) stopKit(UI.models and UI.models.win) end
function M.HideOverlay(UI) stopKit(UI.models and UI.models.bonus) end

-- Everything to check in game, one line each (for the guide and the in-game check).
function M.CheckList()
  local out = {}
  local names = {}
  for name in pairs(FXM) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do out[#out + 1] = ("effect %-14s %d"):format(name, FXM[name]) end
  local games = {}
  for id, g in pairs(M.GAME) do if g.mascot then games[#games + 1] = id end end
  table.sort(games)
  for _, id in ipairs(games) do out[#out + 1] = ("model  %-14s display %d"):format(id, M.GAME[id].mascot.id) end
  return out
end

---------------------------------------------------------------------------
-- Preview: every tier, then every machine's bonus look, on the open machine.
-- For checking the models in game; plays no spin and moves no gold.
---------------------------------------------------------------------------
function M.Preview(UI)
  UI = UI or ns.UI
  if not UI or not UI.bigWin then return ns.Print("Open the machine first (/gallywix).") end
  if UI.playing or UI.overlayActive then return ns.Print("Wait for the spin to finish, then try again.") end
  if not M.Enabled() then return ns.Print("Models are off. Turn them on in Settings.") end
  local steps = {}
  for _, t in ipairs({ "BIG WIN", "HUGE WIN", "MEGA WIN", "EPIC WIN", "LEGENDARY WIN" }) do
    steps[#steps + 1] = function()
      UI:ShowBigWin(t, { 1, 0.8, 0.3 })
      UI.bigWin.amount:SetText("PREVIEW")
      UI.bigWin.mult:SetText(("effect %s (%d)"):format(M.TIER_FX[t], FXM[M.TIER_FX[t]]))
    end
  end
  local game = UI.game
  steps[#steps + 1] = function()
    UI.bigWin:Hide()
    M.HideWin(UI)
    local g = M.GAME[game] or {}
    UI:ShowOverlay("PREVIEW", ("effect %s (%d)%s"):format(g.fx or "holySmite", FXM[g.fx or "holySmite"],
      g.mascot and ("\nmodel %d"):format(g.mascot.id) or ""), { 1, 0.8, 0.3 }, "bonus look of this machine")
  end
  ns.Print("Previewing character and effects: five big-win tiers, then this machine's bonus look. Anything that stays blank is missing from this client.")
  local i = 0
  local function nextStep()
    i = i + 1
    if steps[i] then
      steps[i]()
      FX.Wait(4, nextStep)
    else
      UI:HideOverlay()
    end
  end
  nextStep()
end
