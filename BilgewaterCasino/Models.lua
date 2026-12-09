-- 3D models from the game client on the big moments: your own character beside
-- the big-win banner and the bonus overlays (cheering, applauding, dancing), the
-- machine's boss or beast on the other side, and a spell effect behind the
-- banner. Everything here is already in the WoW client; nothing ships with us.
--
-- Cosmetic only: no result, payout or message depends on it, and it is off with
-- ns.db.noModels. Every model has a fallback: if the client doesn't have it
-- (nothing loads), the frame stays hidden and the overlay looks as it always did.
--
-- The spell-effect file IDs and creature display IDs are facts about the client.
-- Two client quirks: a model frame must be shown before SetModel on 1.15/Forever,
-- and the camera is set again in OnModelLoaded.
local ADDON, ns = ...
local FX = ns.FX
local M = {}
ns.Models = M

-- Character animations (AnimationData IDs, the same in every client since 1.x)
local A = { STAND = 0, NPC_WELCOME = 34, NPC_GOODBYE = 35, SPELL = 54, BATTLEROAR = 55, TALK = 60,
  EXCLAIM = 64, QUESTION = 65, BOW = 66, WAVE = 67, CHEER = 68, DANCE = 69, LAUGH = 70,
  ROAR = 74, KISS = 76, APPLAUD = 80, SHOUT = 81, FLEX = 82, POINT = 84 }
M.ANIM = A

-- Spell-effect models (FileDataIDs) by name. Unverified on Forever: see CHECK list.
local FXM = {
  holySmite = 166328, avengingWrath = 166782, arcaneBurst = 165578, lightning = 165780,
  frostNova = 166210, waterBurst = 166368, frostBurst = 166371, fireBurst = 166119,
  inferno = 166675, breath = 166189, shadowBurst = 166799, shadowFissure = 166791,
  spiritWolves = 165619, roar = 166065, bloodRage = 165665, thunder = 167120, bomb = 165813,
  -- added 2026-12-09 from the community listfile (all classic-era spells/*.m2 FileDataIDs);
  -- none seen on Forever yet: /bilgewater models lists the ones this client lacks, and a
  -- missing one falls back to FX_FALLBACK[name] (an older effect from the list above)
  fireworks = 166169, fireworksRed = 166167, fireworksBlue = 166165, fireworksGold = 166170,
  snowfall = 165792, blizzard = 165716, frostNovaBig = 166145, scarabs = 166241, sandVortex = 166759,
  plagueCloud = 166642, thorns = 167113, earthShock = 165987, dustNova = 165977, cyclone = 165862,
  waterNova = 167172, wave = 167191, waterCyclone = 165873, rocketBlast = 166739, explosion = 165744,
  cannonDust = 165777, gunSmoke = 165935, heroism = 166307, bloodyExplosion = 165737,
  levelUp = 166934, repLevelUp = 166698, holyNova = 166350, felNova = 166077, felHellfire = 166089,
  felRain = 166095, fireNova = 166147, rainOfFire = 166677, hellfire = 166303, shadowNova = 166803,
  shadowFlame = 166819, lightningNova = 166493,
}
M.EFFECTS = FXM
-- An effect this client lacks is replaced by its fallback (one of the original 17).
M.FX_FALLBACK = {
  fireworks = "arcaneBurst", fireworksRed = "arcaneBurst", fireworksBlue = "arcaneBurst", fireworksGold = "arcaneBurst",
  snowfall = "frostNova", blizzard = "frostBurst", frostNovaBig = "frostNova", scarabs = "shadowFissure",
  sandVortex = "shadowFissure", plagueCloud = "shadowFissure", thorns = "bloodRage", earthShock = "thunder",
  dustNova = "thunder", cyclone = "lightning", waterNova = "waterBurst", wave = "waterBurst",
  waterCyclone = "waterBurst", rocketBlast = "bomb", explosion = "bomb", cannonDust = "bomb", gunSmoke = "bomb",
  heroism = "bloodRage", bloodyExplosion = "bloodRage", levelUp = "holySmite", repLevelUp = "holySmite",
  holyNova = "holySmite", felNova = "fireBurst", felHellfire = "fireBurst", felRain = "inferno",
  fireNova = "fireBurst", rainOfFire = "breath", hellfire = "inferno", shadowNova = "shadowBurst",
  shadowFlame = "shadowBurst", lightningNova = "lightning",
}

-- The banner's effect climbs with the tier, like its colour (uncommon -> legendary).
M.TIER_FX = {
  ["BIG WIN"] = "holySmite", ["HUGE WIN"] = "lightning", ["MEGA WIN"] = "avengingWrath",
  ["EPIC WIN"] = "shadowFissure", ["LEGENDARY WIN"] = "inferno",
}
-- Each machine's own big-win ladder (BIG, HUGE, MEGA, EPIC, LEGENDARY), by theme.
-- A missing effect falls back (FX_FALLBACK), then to the shared ladder above.
local LADDERS = {
  fire = { "fireNova", "breath", "rainOfFire", "hellfire", "inferno" },
  frost = { "frostNova", "waterBurst", "frostBurst", "blizzard", "frostNovaBig" },
  water = { "waterBurst", "waterNova", "wave", "waterCyclone", "frostNovaBig" },
  shadow = { "shadowBurst", "roar", "shadowFlame", "shadowNova", "shadowFissure" },
  fel = { "felNova", "shadowBurst", "felHellfire", "felRain", "shadowFissure" },
  nature = { "thorns", "earthShock", "thunder", "dustNova", "cyclone" },
  storm = { "lightning", "earthShock", "thunder", "lightningNova", "cyclone" },
  sand = { "earthShock", "dustNova", "scarabs", "sandVortex", "shadowFissure" },
  party = { "fireworksRed", "fireworksBlue", "fireworksGold", "fireworks", "repLevelUp" },
  gold = { "holySmite", "levelUp", "holyNova", "avengingWrath", "repLevelUp" },
  blood = { "bloodRage", "bloodyExplosion", "thunder", "heroism", "dustNova" },
  boom = { "bomb", "explosion", "rocketBlast", "fireNova", "inferno" },
}
M.LADDERS = LADDERS
local TIER_ORDER = { "BIG WIN", "HUGE WIN", "MEGA WIN", "EPIC WIN", "LEGENDARY WIN" }
M.TIER_ORDER = TIER_ORDER
-- the effect for a tier on a machine, and the shared one as its last fallback
function M.TierFx(game, tier)
  local base = M.TIER_FX[tier] or "holySmite"
  local g = M.GAME and M.GAME[game]
  local l = g and LADDERS[g.ladder or ""]
  if l then for i, t in ipairs(TIER_ORDER) do if t == tier then return l[i] or base, base end end end
  return base, base
end

-- What your character does at each tier (played in turn, looping).
M.TIER_ANIMS = {
  ["BIG WIN"] = { A.CHEER },
  ["HUGE WIN"] = { A.APPLAUD, A.CHEER },
  ["MEGA WIN"] = { A.FLEX, A.CHEER, A.ROAR },
  ["EPIC WIN"] = { A.DANCE, A.CHEER },
  ["LEGENDARY WIN"] = { A.DANCE, A.LAUGH, A.CHEER, A.KISS, A.DANCE },
}
-- What your character does on a bonus overlay: a trigger (shout, point at it) or a
-- feature's total (applaud, then a bow).
M.MOMENT_ANIMS = {
  trigger = { A.SHOUT, A.POINT, A.CHEER },
  total = { A.APPLAUD, A.BOW, A.CHEER },
}

-- Each machine's bonus effect, and the NPC or creature its theme is named for.
-- mascot.ids: creature display IDs, tried in order (the first one the client draws is
-- kept; a later one is the fallback); scale/z: its camera; anims: what it does.
-- Display IDs are the Classic creature_template ModelId1 of each NPC (mangoszero
-- database, World/Setup/FullDB/creature_template.sql); none is checked on Forever yet.
-- Each NPC reacts per moment: feature (a bonus trigger), win (the big-win banner) and
-- total (a feature's end). A style gives the defaults; a game may name its own moves.
-- A creature model without an animation just stands, so a wrong guess costs nothing.
-- hello / lose / bye are for the host standing at the machine (M.Host*).
local TALK = { feature = { A.EXCLAIM, A.POINT, A.TALK }, win = { A.CHEER, A.LAUGH, A.APPLAUD }, total = { A.APPLAUD, A.BOW },
  hello = { A.NPC_WELCOME, A.TALK }, lose = { A.LAUGH, A.TALK }, bye = { A.WAVE, A.NPC_GOODBYE } }
local BOSS = { feature = { A.SPELL, A.BATTLEROAR }, win = { A.BATTLEROAR, A.SPELL, A.ROAR }, total = { A.SPELL, A.BATTLEROAR },
  hello = { A.BATTLEROAR }, lose = { A.LAUGH, A.STAND }, bye = { A.SPELL } }
local BEAST = { feature = { A.ROAR, A.BATTLEROAR }, win = { A.ROAR, A.STAND }, total = { A.ROAR, A.STAND },
  hello = { A.ROAR }, lose = { A.ROAR }, bye = { A.ROAR } }
local MOMENTS = { "feature", "win", "total", "hello", "lose", "bye" }
M.MOMENTS = MOMENTS
M.STYLES = { TALK = TALK, BOSS = BOSS, BEAST = BEAST }
local function npc(ids, scale, z, style, own)
  style = style or TALK
  own = own or {}
  local n = { ids = ids, scale = scale or 0.95, z = z or -0.05 }
  for _, k in ipairs(MOMENTS) do n[k] = own[k] or style[k] end
  n.anims = n.win -- the big-win list (older callers)
  return n
end
M.GAME = {
  kettles = { fx = "bomb", ladder = "boom", mascot = npc({ 7163, 7164 }, nil, nil, TALK, { win = { A.LAUGH, A.CHEER, A.EXCLAIM } }) }, -- Kebok; Krazek
  wolves = { fx = "spiritWolves", ladder = "frost", mascot = npc({ 11894, 14575 }, 0.95, -0.05, BOSS) }, -- Drek'Thar; Timber Wolf
  worgen = { fx = "roar", ladder = "shadow", mascot = npc({ 11179, 801 }, 0.95, -0.05, BEAST) }, -- Wolf Master Nandos (worgen); Bleak Worg
  faire = { fx = "fireworks", ladder = "party", mascot = npc({ 14855, 14854 }, nil, nil, TALK, { feature = { A.BOW, A.EXCLAIM, A.POINT } }) }, -- Silas Darkmoon; Gelvas Grimegate
  bass = { fx = "waterNova", ladder = "water", mascot = npc({ 13099, 1848 }, nil, nil, TALK, { feature = { A.POINT, A.EXCLAIM }, win = { A.CHEER, A.LAUGH } }) }, -- Nat Pagle; Warg Deepwater (fishing trainer)
  heist = { fx = "shadowBurst", ladder = "shadow", mascot = npc({ 6572, 5907 }, nil, nil, TALK, { feature = { A.POINT, A.TALK }, win = { A.LAUGH, A.CHEER } }) }, -- Lord Jorach Ravenholdt; Ravenholdt Assassin
  crew = { fx = "plagueCloud", ladder = "shadow", mascot = npc({ 15945, 16174 }, 0.92, -0.04, BOSS) }, -- Kel'Thuzad; Patchwerk
  anubis = { fx = "scarabs", ladder = "sand", mascot = npc({ 15347, 15351 }, 1.25, -0.1, BEAST) }, -- Anubisath Guardian; Anubisath Defender
  boars = { fx = "thorns", ladder = "nature", mascot = npc({ 4642, 4647 }, 0.95, -0.05, BOSS) }, -- Charlga Razorflank (quilboar); Razorfen Geomancer
  murlocs = { fx = "wave", ladder = "water", mascot = npc({ 5243, 617 }, 0.86, -0.02, BEAST) }, -- Old Murk-Eye; Murloc
  winds = { fx = "lightning", ladder = "storm", mascot = npc({ 14992, 1068 }, 1.15, -0.06, BOSS) }, -- Prince Thunderaan; Avalanchion
  treats = { fx = "felNova", ladder = "fel", mascot = npc({ 14700, 379 }, 1.1, -0.06, BEAST) }, -- Wickerman Guardian; Harvest Reaper
  wanted = { fx = "gunSmoke", ladder = "boom", mascot = npc({ 2029, 2316 }, nil, nil, TALK, { feature = { A.POINT, A.EXCLAIM }, win = { A.LAUGH, A.FLEX } }) }, -- Edwin VanCleef; Defias Overseer
  booty = { fx = "cannonDust", ladder = "boom", mascot = npc({ 7102, 7164 }, nil, nil, TALK, { feature = { A.POINT, A.EXCLAIM }, win = { A.FLEX, A.LAUGH, A.CHEER } }) }, -- Booty Bay Bruiser; Krazek
  onyxia = { fx = "breath", ladder = "fire", mascot = npc({ 8570, 8769 }, 0.88, -0.08, BEAST, { feature = { A.SPELL, A.ROAR }, win = { A.ROAR, A.BATTLEROAR } }) }, -- Onyxia; Lady Katrana Prestor
  kodo = { fx = "dustNova", ladder = "nature", mascot = npc({ 4307, 14349 }, 0.95, -0.05, BOSS, { feature = { A.BATTLEROAR, A.ROAR }, win = { A.CHEER, A.BATTLEROAR } }) }, -- Cairne Bloodhoof; Great Kodo
  azshara = { fx = "frostBurst", ladder = "water", mascot = npc({ 4979, 4982 }, 0.95, -0.05, BOSS) }, -- Lady Sarevess (naga); Lady Vespira
  vault = { fx = "avengingWrath", ladder = "gold", mascot = npc({ 3597, 1598 }, nil, nil, TALK, { win = { A.CHEER, A.FLEX, A.LAUGH } }) }, -- King Magni Bronzebeard; Ironforge Mountaineer
  roulette = { fx = "rocketBlast", ladder = "boom", mascot = npc({ 7052, 7199 }, nil, nil, TALK, { win = { A.LAUGH, A.APPLAUD }, lose = { A.LAUGH, A.POINT } }) }, -- Gazlowe; Pozzik
  keno = { fx = "repLevelUp", ladder = "gold", mascot = npc({ 7006, 3117 }, nil, nil, TALK, { feature = { A.EXCLAIM, A.POINT }, win = { A.CHEER, A.APPLAUD } }) }, -- High Tinker Mekkatorque; Springspindle Fizzlegear
  dice = { fx = "bloodRage", ladder = "blood", mascot = npc({ 8652, 8658 }, nil, nil, TALK, { win = { A.CHEER, A.LAUGH }, lose = { A.LAUGH, A.CHEER } }) }, -- Plugger Spazzring; Hurley Blackbreath
  blackjack = { fx = "holySmite", ladder = "gold", mascot = npc({ 7167, 7168 }, nil, nil, TALK, { feature = { A.POINT, A.TALK }, win = { A.APPLAUD, A.LAUGH }, lose = { A.LAUGH, A.TALK } }) }, -- Baron Revilgaz; Crank Fizzlebub
  firelands = { fx = "inferno", ladder = "fire", mascot = npc({ 11121, 12129 }, 1.3, -0.1, BOSS) }, -- Ragnaros; Baron Geddon
  plinko = { fx = "fireworksBlue", ladder = "party", mascot = npc({ 14877, 14914 }) }, -- Rinling; Darkmoon Faire Carnie
  lunar = { fx = "fireworksGold", ladder = "party", mascot = npc({ 15625, 15643 }, nil, nil, TALK, { feature = { A.BOW, A.WAVE }, win = { A.CHEER, A.BOW }, total = { A.BOW, A.APPLAUD } }) }, -- Elder Bronzebeard; Elder Stormbrow
  smokywood = { fx = "snowfall", ladder = "frost", mascot = npc({ 13369, 13370 }, nil, nil, TALK, { feature = { A.WAVE, A.LAUGH }, win = { A.LAUGH, A.CHEER, A.WAVE }, hello = { A.WAVE, A.LAUGH }, lose = { A.TALK } }) }, -- Greatfather Winter; Great-father Winter
  arena = { fx = "heroism", ladder = "blood", mascot = npc({ 14561, 15289 }, nil, nil, TALK, { feature = { A.FLEX, A.BATTLEROAR }, win = { A.FLEX, A.CHEER, A.ROAR }, hello = { A.FLEX, A.TALK } }) }, -- Short John Mithril; Razzashi Raptor
  pit = { fx = "sandVortex", ladder = "sand", mascot = npc({ 7185, 8652, 7163 }, nil, nil, TALK, { win = { A.LAUGH, A.CHEER } }) }, -- Marin Noggenfogger (Gadgetzan); Plugger Spazzring; Kebok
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
-- Your own character's voice: when your character cheers or laughs on the banner,
-- your race's real /cheer or /laugh sound plays (once per banner, more on a tier
-- climb). Off with Sound or Voice lines off. FileDataIDs from the community
-- listfile, unverified in Forever until /bilgewater models shows them; a missing
-- file plays nothing. Keys: englishRace from UnitRace, then 2 male / 3 female.
---------------------------------------------------------------------------
M.RACE_VOICE = {
  Human    = { [2] = { cheer = { 540694, 540707 }, laugh = { 540739 } }, [3] = { cheer = { 540628, 540610 }, laugh = { 540540 } } },
  Orc      = { [2] = { cheer = { 541435, 541404 }, laugh = { 541230 } }, [3] = { cheer = { 541328, 541320 }, laugh = { 541153 } } },
  Dwarf    = { [2] = { cheer = { 540024, 540070, 540076 }, laugh = { 539883 } }, [3] = { cheer = { 540014, 539977 }, laugh = { 539798 } } },
  NightElf = { [2] = { cheer = { 541138, 541126 }, laugh = { 540945 } }, [3] = { cheer = { 541043, 541055 }, laugh = { 540877 } } },
  Scourge  = { [2] = { cheer = { 542783, 542781 }, laugh = { 542595 } }, [3] = { cheer = { 542697, 542691 }, laugh = { 542518 } } },
  Tauren   = { [2] = { cheer = { 543078, 543025 }, laugh = { 542898 } }, [3] = { cheer = { 542976, 542985 }, laugh = { 542806 } } },
  Gnome    = { [2] = { cheer = { 540493, 540463 }, laugh = { 540267 } }, [3] = { cheer = { 540434, 540445 }, laugh = { 540268 } } },
  Troll    = { [2] = { cheer = { 543331, 543330, 543326 }, laugh = { 543094 } }, [3] = { cheer = { 543253, 543277 }, laugh = { 543091 } } },
}
M.RACE_VOICE.Undead = M.RACE_VOICE.Scourge

-- The sound list for your character and an emote ("cheer" / "laugh"), or nil.
function M.SelfVoiceIDs(kind)
  if not UnitRace then return nil end
  local _, race = UnitRace("player")
  local sex = UnitSex and UnitSex("player")
  local r = race and M.RACE_VOICE[race]
  local s = r and (r[sex] or r[2])
  return s and s[kind]
end

-- Plays your race's cheer or laugh; true if something played.
function M.SelfVoice(kind)
  if ns.db and (ns.db.mute or ns.db.noVoice) then return false end
  local ids = M.SelfVoiceIDs(kind)
  if not ids then return false end
  local start = math.random(#ids)
  for k = 0, #ids - 1 do
    if PlaySoundFile(ids[(start + k - 1) % #ids + 1], "Dialog") then return true end
  end
  return false
end

-- Called whenever the player actor starts an emote: voices the first cheer or laugh.
local function selfVoiceFor(m, anim)
  if not m.selfVoice or m.voiced then return end
  local kind = (anim == A.CHEER and "cheer") or (anim == A.LAUGH and "laugh")
  if kind then m.voiced = true M.SelfVoice(kind) end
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
    selfVoiceFor(self, self.anims[self.step])
    self.timer = FX.Wait(2.1, function() self:Tick() end)
  end
  return m
end

-- show = "player" or a creature table; anims: list of animation IDs
local function play(m, who, anims, facing)
  if not M.Enabled() or not who then return M.StopActor(m) end
  FX.Cancel(m.timer)
  m.anims, m.step, m.facing = anims or { A.CHEER }, 1, facing or 0
  m.selfVoice, m.voiced = who == "player", nil
  m:Show() -- shown before the model is set (1.15/Forever)
  local ok
  if who == "player" then
    m.cam = nil
    ok = try(m, "SetUnit", "player")
  else
    m.cam = who
    m.idI = 1
    try(m, "ClearModel")
    ok = try(m, "SetDisplayInfo", who.ids[1])
  end
  if not ok then m:Hide() return false end
  m:pose()
  selfVoiceFor(m, m.anims[1])
  m.timer = FX.Wait(2.1, function() m:Tick() end)
  -- the client may not have it: nothing loaded after a moment means try the next one,
  -- then hide (the overlay underneath is complete without it)
  local function check()
    if not m:IsShown() or loaded(m) ~= false then return end
    local ids = m.cam and m.cam.ids
    if ids and ids[m.idI + 1] then
      m.idI = m.idI + 1
      try(m, "ClearModel")
      try(m, "SetDisplayInfo", ids[m.idI])
      m:pose()
      FX.Wait(0.6, check)
    else
      M.StopActor(m)
    end
  end
  FX.Wait(0.6, check)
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
  m.anims, m.step, m.voiced = anims, 1, nil
  try(m, "SetAnimation", anims[1])
  selfVoiceFor(m, anims[1])
end


---------------------------------------------------------------------------
-- Seats at the Deathroll pit: each seated player as their own model when this
-- client can see them (you, your target, party or raid), else just the plaque.
-- A rolled 1 plays the death animation and holds the last frame (SetSequenceTime);
-- the winner cheers.
---------------------------------------------------------------------------
-- The unit token for a player name this client can see, or nil.
function M.UnitFor(name)
  if not name or not UnitName then return nil end
  local short = ns.ShortName and ns.ShortName(name) or name
  local function is(u)
    local n = (not UnitExists or UnitExists(u)) and UnitName(u)
    return n and (n == name or (ns.ShortName and ns.ShortName(n) or n) == short)
  end
  local me = UnitName("player")
  if me and (me == name or (ns.ShortName and ns.ShortName(me) or me) == short) then return "player" end
  for _, u in ipairs({ "target", "mouseover", "focus" }) do if is(u) then return u end end
  for i = 1, 4 do if is("party" .. i) then return "party" .. i end end
  for i = 1, 40 do if is("raid" .. i) then return "raid" .. i end end
end

A.DEATH = 1
M.DEATH_HOLD = 1.5 -- seconds into the death animation that we freeze on (lying down)
function M.NewSeatActor(parent, w, h)
  local m = newActor(parent, w, h)
  m.Tick = function() end -- a seat plays what it's told, once
  m:SetScript("OnUpdate", function(self, el)
    if not self.dead then return end
    self.deadT = (self.deadT or 0) + el
    -- the fall plays out, then stays on its last frame
    if self.deadT >= M.DEATH_HOLD then
      if not try(self, "SetSequenceTime", A.DEATH, M.DEATH_HOLD * 1000) then
        self.anims = { 6 } -- no SetSequenceTime here: the looping "dead" pose instead
        try(self, "SetAnimation", 6)
        self.dead = nil
      end
    end
  end)
  return m
end

-- Shows a seat's player (or hides the model). Returns true when a model is up.
function M.SeatShow(m, name)
  if not m then return false end
  if not M.Enabled() or not name then m.who = nil return M.StopActor(m) end
  if m.who == name and m:IsShown() then return true end
  local u = M.UnitFor(name)
  if not u then m.who = nil M.StopActor(m) return false end
  FX.Cancel(m.timer)
  m.who, m.dead, m.deadT, m.posed = name, nil, nil, nil
  m.anims, m.step, m.facing, m.cam = { A.STAND }, 1, 0.35, nil
  m:Show()
  if not try(m, "SetUnit", u) then m.who = nil m:Hide() return false end
  m:pose()
  return true
end

-- anim: "die" (rolled a 1: fall and stay down), "cheer" (won), or "stand".
function M.SeatEmote(m, what)
  if not m or not m:IsShown() then return end
  if what == "die" then
    if m.dead or (m.anims and m.anims[1] == 6) then return end -- already down
    m.anims, m.step, m.dead, m.deadT = { A.DEATH }, 1, true, 0
    try(m, "SetAnimation", A.DEATH)
  else
    m.dead = nil
    local anim = what == "cheer" and A.CHEER or A.STAND
    if m.anims and m.anims[1] == anim and m.step == 1 and m.posed then return end
    m.anims, m.step, m.posed = { anim }, 1, true
    try(m, "SetAnimation", anim)
  end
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

-- last: the effect to fall back to after FX_FALLBACK[name] (the shared tier effect)
local function effect(e, name, scale, last)
  FX.Cancel(e.timer)
  local file = name and FXM[name]
  if not M.Enabled() or not file then e.file = nil e:Hide() return false end
  e.file, e.name, e.scale = file, name, scale or 1.25
  e:Show() -- shown before SetModel (1.15/Forever)
  burst(e)
  local token = {}
  e.token = token
  FX.Wait(0.6, function()
    if e.token ~= token or not e:IsShown() or loaded(e) ~= false then return end
    -- this client lacks it: the fallback, then the shared one, then nothing
    local nextName = M.FX_FALLBACK[name]
    if nextName == nil or nextName == name then nextName = last end
    if nextName and nextName ~= name then return effect(e, nextName, scale, last ~= nextName and last or nil) end
    M.StopEffect(e)
  end)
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
  M.HostAttach(UI)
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
  if M.HostDo(UI, "win") then M.StopActor(k.boss)
  elseif boss then play(k.boss, boss, boss.win, -0.55) else M.StopActor(k.boss) end
  local fx, base = M.TierFx(UI.game, tier)
  effect(k.fx, fx, nil, base)
end

-- The count passed another tier: bigger reaction, bigger effect.
function M.Tier(UI, tier)
  local k = UI.models and UI.models.win
  if not k or not M.Enabled() then return end
  retarget(k.me, M.TIER_ANIMS[tier] or M.TIER_ANIMS["BIG WIN"])
  if k.fx:IsShown() then
    local fx, base = M.TierFx(UI.game, tier)
    effect(k.fx, fx, nil, base)
  end
end

-- A bonus overlay: a trigger (point and shout) or a feature's total (applaud).
function M.Overlay(UI, title)
  local k = UI.models and UI.models.bonus
  if not k then return end
  if not M.Enabled() then return stopKit(k) end
  local total = type(title) == "string" and (title:find("WIN$") or title:find("PAID$") or title:find("COMPLETE$"))
  play(k.me, "player", total and M.MOMENT_ANIMS.total or M.MOMENT_ANIMS.trigger, 0.45)
  local boss = bossFor(UI.game)
  if M.HostDo(UI, total and "total" or "feature") then M.StopActor(k.boss)
  elseif boss then play(k.boss, boss, total and boss.total or boss.feature, -0.55) else M.StopActor(k.boss) end
  local g = M.GAME[UI.game]
  effect(k.fx, g and g.fx or "holySmite", 1.4, "holySmite")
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
  for _, id in ipairs(games) do out[#out + 1] = ("model  %-14s display %s"):format(id, table.concat(M.GAME[id].mascot.ids, ", then ")) end
  return out
end

---------------------------------------------------------------------------
-- Preview: every tier, then every machine's bonus look, on the open machine.
-- For checking the models in game; plays no spin and moves no gold.
---------------------------------------------------------------------------
function M.Preview(UI)
  UI = UI or ns.UI
  if not UI or not UI.bigWin then return ns.Print("Open the machine first (/bilgewater).") end
  if UI.playing or UI.overlayActive then return ns.Print("Wait for the spin to finish, then try again.") end
  if not M.Enabled() then return ns.Print("Models are off. Turn them on in Settings.") end
  local steps = {}
  for _, t in ipairs({ "BIG WIN", "HUGE WIN", "MEGA WIN", "EPIC WIN", "LEGENDARY WIN" }) do
    steps[#steps + 1] = function()
      UI:ShowBigWin(t, { 1, 0.8, 0.3 })
      UI.bigWin.amount:SetText("PREVIEW")
      local fx = M.TierFx(UI.game, t)
      UI.bigWin.mult:SetText(("effect %s (%d)"):format(fx, FXM[fx]))
    end
  end
  local game = UI.game
  steps[#steps + 1] = function()
    UI.bigWin:Hide()
    M.HideWin(UI)
    local g = M.GAME[game] or {}
    UI:ShowOverlay("PREVIEW", ("effect %s (%d)%s"):format(g.fx or "holySmite", FXM[g.fx or "holySmite"],
      g.mascot and ("\nmodel %s"):format(table.concat(g.mascot.ids, " / ")) or ""), { 1, 0.8, 0.3 }, "bonus look of this machine")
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

---------------------------------------------------------------------------
-- The host: the machine's NPC standing beside the cabinet the whole time. It
-- welcomes you, reacts to bonuses and big wins, laughs when a table hand loses and
-- waves goodbye, then goes back to standing. Off with ns.db.noModels or
-- ns.db.noHost (/bilgewater models host off). If the client has none of its
-- display IDs it stays hidden and the banner shows nothing extra.
---------------------------------------------------------------------------
function M.HostEnabled() return M.Enabled() and not (ns.db and ns.db.noHost) end

function M.HostAttach(UI)
  if UI.host or not UI.frame then return end
  local h = newActor(UI.frame, 230, 340)
  h:SetPoint("BOTTOMLEFT", UI.frame, "BOTTOMRIGHT", -46, 24)
  h:SetFrameLevel(UI.frame:GetFrameLevel() + 2)
  h.Tick = function() end -- the host plays a moment once, then stands (HostDo)
  UI.host = h
  -- a model only loads in a frame that is on screen: (re)place the host whenever the
  -- machine opens
  try(UI.frame, "HookScript", "OnShow", function() h.game = nil M.HostSet(UI) end)
end

local function hostIdle(h)
  FX.Cancel(h.timer)
  h.timer, h.anims, h.moment = nil, { A.STAND }, nil
  try(h, "SetAnimation", A.STAND)
end

-- Put the open machine's NPC beside the cabinet (on opening, and on every game change).
function M.HostSet(UI)
  local h = UI and UI.host
  if not h then return end
  local boss = bossFor(UI.game)
  if not M.HostEnabled() or not boss then h.game = nil return M.StopActor(h) end
  if type(UI.frame.IsVisible) == "function" and not UI.frame:IsVisible() then h.game = nil return M.StopActor(h) end
  if h.game == UI.game and h:IsShown() then return end
  h.game = UI.game
  play(h, boss, { A.STAND }, -0.6)
  hostIdle(h)
end

-- Play one of the host's moments (hello, feature, win, total, lose, bye) once.
-- Returns true when the host is out to do it.
function M.HostDo(UI, moment)
  local h = UI and UI.host
  if not h or not M.HostEnabled() or not h:IsShown() or h.game ~= UI.game then return false end
  local boss = bossFor(UI.game)
  local list = boss and boss[moment]
  if not list then return false end
  FX.Cancel(h.timer)
  h.moment = moment
  local i = 0
  local function nextAnim()
    i = i + 1
    if not h:IsShown() then return end
    if not list[i] then return hostIdle(h) end
    try(h, "SetAnimation", list[i])
    h.timer = FX.Wait(2.1, nextAnim)
  end
  nextAnim()
  return true
end

-- A table hand or roll that didn't make the big-win banner: the host laughs at some
-- losses and claps some wins (not every one, so it doesn't get old).
function M.HostResult(UI, win, bet)
  local m = UI and ns.UI and UI.MACHINES
  local tbl
  for _, mm in ipairs(m or {}) do if mm.id == UI.game then tbl = mm.table end end
  if not tbl then return end
  if win <= 0 then
    if math.random() < 0.4 then M.HostDo(UI, "lose") end
  elseif math.random() < 0.5 then
    M.HostDo(UI, "total")
  end
end

-- The host greets and says goodbye with its voice line (FX.Voice hello / bye).
do
  local voice = FX.Voice
  if voice then
    FX.Voice = function(game, cue, force)
      local played = voice(game, cue, force)
      local UI = ns.UI
      if UI and UI.host and game == UI.game and (cue == "hello" or cue == "bye") then
        if UI.host.game ~= UI.game then M.HostSet(UI) end
        M.HostDo(UI, cue)
      end
      return played
    end
  end
end

---------------------------------------------------------------------------
-- Self-check: /bilgewater models. Loads every creature and spell effect once in
-- a hidden frame and prints which ones this client has. Plays nothing, moves no
-- gold. Results are kept for this session in M.lastCheck.
---------------------------------------------------------------------------
local WAIT = 0.5 -- seconds a model gets to load before we look

function M.SelfCheck(done)
  if M.checking then return ns.Print("Model check already running.") end
  local probe = M.probe
  if not probe then
    probe = CreateFrame("PlayerModel", nil, UIParent)
    probe:SetSize(64, 64)
    probe:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", -200, -200) -- off screen
    try(probe, "SetAlpha", 0)
    M.probe = probe
  end
  if type(probe.GetModelFileID) ~= "function" then
    ns.Print("This client can't say whether a model loaded. Use Settings > PREVIEW WIN EFFECTS and look instead.")
    return
  end
  -- the work list: every display ID of every machine, then every spell effect
  local jobs, seen = {}, {}
  local games = {}
  for id in pairs(M.GAME) do games[#games + 1] = id end
  table.sort(games)
  for _, id in ipairs(games) do
    local g = M.GAME[id]
    for _, d in ipairs(g.mascot and g.mascot.ids or {}) do
      if not seen["d" .. d] then seen["d" .. d] = true jobs[#jobs + 1] = { kind = "display", id = d } end
    end
  end
  local names = {}
  for name in pairs(FXM) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do jobs[#jobs + 1] = { kind = "effect", id = FXM[name], name = name } end

  M.checking = true
  ns.Print("Checking %d models (about %d seconds)...", #jobs, math.ceil(#jobs * WAIT))
  probe:Show()
  local ok = {}
  local i = 0
  local function finish()
    M.checking = nil
    try(probe, "ClearModel")
    probe:Hide()
    -- per machine: which NPC it will show, or none
    local none, fallback, good = {}, {}, 0
    for _, id in ipairs(games) do
      local g = M.GAME[id]
      local ids = g.mascot and g.mascot.ids or {}
      local first
      for k, d in ipairs(ids) do if ok["d" .. d] then first = k break end end
      if not first then none[#none + 1] = id .. " (" .. table.concat(ids, "/") .. ")"
      elseif first > 1 then fallback[#fallback + 1] = id .. " uses " .. ids[first]
      else good = good + 1 end
    end
    local missFx = {}
    for _, name in ipairs(names) do if not ok["e" .. FXM[name]] then missFx[#missFx + 1] = name .. " " .. FXM[name] end end
    M.lastCheck = { none = none, fallback = fallback, missFx = missFx, good = good }
    ns.Print("Models: %d of %d machines show their first NPC.", good, #games)
    if #fallback > 0 then ns.Print("Fallback NPC: %s", table.concat(fallback, ", ")) end
    if #none > 0 then ns.Print("|cffff8040No NPC loads|r: %s", table.concat(none, ", ")) end
    if #missFx > 0 then ns.Print("|cffff8040Spell effects missing|r: %s", table.concat(missFx, ", "))
    else ns.Print("All %d spell effects load.", #names) end
    if done then done(M.lastCheck) end
  end
  local function step()
    i = i + 1
    local j = jobs[i]
    if not j then return finish() end
    try(probe, "ClearModel")
    if j.kind == "display" then try(probe, "SetDisplayInfo", j.id) else try(probe, "SetModel", j.id) end
    FX.Wait(WAIT, function()
      if loaded(probe) then ok[(j.kind == "display" and "d" or "e") .. j.id] = true end
      step()
    end)
  end
  step()
end

-- /bilgewater models (and /bilgewater models preview)
local hook = CreateFrame("Frame")
hook:RegisterEvent("PLAYER_LOGIN")
hook:SetScript("OnEvent", function()
  local slash = SlashCmdList.BILGEWATERCASINO
  if not slash then return end
  SlashCmdList.BILGEWATERCASINO = function(input)
    local cmd, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
    if (cmd or ""):lower() == "models" then
      local r = (rest or ""):lower()
      if r == "preview" then return M.Preview() end
      if r == "host off" or r == "host on" then
        ns.db.noHost = r == "host off" or nil
        if ns.UI then M.HostSet(ns.UI) end
        return ns.Print("The host beside the machine is %s.", ns.db.noHost and "off" or "on")
      end
      return M.SelfCheck()
    end
    return slash(input)
  end
end)
