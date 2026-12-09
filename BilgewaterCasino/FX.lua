-- Effects engine: tweens, timed waits, particles, sounds, shake, count-ups.
-- Everything runs off one OnUpdate driver and respects FX.rate, so "skip" and
-- turbo just speed the clock up.
local ADDON, ns = ...
local FX = {}
ns.FX = FX

FX.MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
FX.rate = 1
local floor, min, max, sin, cos, abs, pi = math.floor, math.min, math.max, math.sin, math.cos, math.abs, math.pi
local random = math.random

function FX.Tex(name) return FX.MEDIA .. name end

---------------------------------------------------------------------------
-- Icons: first candidate the client actually has
---------------------------------------------------------------------------
local iconCache = {}
-- Does the client have this file? (art from later clients may be missing)
function FX.Exists(p)
  if not p or not GetFileIDFromPath then return false end
  return (GetFileIDFromPath(p) or GetFileIDFromPath(p .. ".blp")) and true or false
end

function FX.Icon(list)
  if type(list) ~= "table" then return list end
  local key = list[1]
  local hit = iconCache[key]
  if hit then return hit end
  hit = list[1]
  if GetFileIDFromPath then
    hit = nil
    for i = 1, #list do
      local p = list[i]
      if GetFileIDFromPath(p) or GetFileIDFromPath(p .. ".blp") then hit = p break end
    end
    hit = hit or list[#list]
  end
  iconCache[key] = hit
  return hit
end

---------------------------------------------------------------------------
-- Sound
---------------------------------------------------------------------------
function FX.Sound(name)
  if ns.db and ns.db.mute then return nil end
  local ok, handle = PlaySoundFile(FX.MEDIA .. name .. ".ogg", "SFX")
  return handle
end

-- The client's own alert sounds, for moments you shouldn't miss with the machine in
-- the background: "ready" (ready check: a player offers a deposit at your house),
-- "warning" (raid warning: a table's books disagree and it freezes) and "levelup"
-- (a top-tier win). Sound kit IDs are the Classic ones; SOUNDKIT names win when the
-- client has them. Off with Sound off; one alert per kind every 3 seconds.
FX.ALERTS = {
  ready = { kit = "READY_CHECK", id = 8960 },
  warning = { kit = "RAID_WARNING", id = 8959 },
  levelup = { kit = "LEVELUPSOUND", id = 888 },
}
local lastAlert = {}
function FX.Alert(kind)
  local a = FX.ALERTS[kind]
  if not a or (ns.db and ns.db.mute) or not PlaySound then return false end
  local now = GetTime and GetTime() or 0
  if lastAlert[kind] and now - lastAlert[kind] < 3 then return false end
  lastAlert[kind] = now
  local id = (SOUNDKIT and SOUNDKIT[a.kit]) or a.id
  return pcall(PlaySound, id, "Master") and true or false
end

function FX.StopSound(handle, fadeMs)
  if handle and StopSound then StopSound(handle, fadeMs or 150) end
end

---------------------------------------------------------------------------
-- Easing
---------------------------------------------------------------------------
local Ease = {}
FX.Ease = Ease
function Ease.linear(t) return t end
function Ease.outQuad(t) return 1 - (1 - t) * (1 - t) end
function Ease.inQuad(t) return t * t end
function Ease.inOutSine(t) return -(cos(pi * t) - 1) / 2 end
function Ease.outCubic(t) local u = 1 - t return 1 - u * u * u end
function Ease.outBack(t)
  local c1 = 1.70158 local c3 = c1 + 1
  local u = t - 1
  return 1 + c3 * u * u * u + c1 * u * u
end
function Ease.outElastic(t)
  if t == 0 or t == 1 then return t end
  return 2 ^ (-10 * t) * sin((t * 10 - 0.75) * (2 * pi) / 3) + 1
end
function Ease.outBounce(t)
  local n1, d1 = 7.5625, 2.75
  if t < 1 / d1 then return n1 * t * t
  elseif t < 2 / d1 then t = t - 1.5 / d1 return n1 * t * t + 0.75
  elseif t < 2.5 / d1 then t = t - 2.25 / d1 return n1 * t * t + 0.9375
  else t = t - 2.625 / d1 return n1 * t * t + 0.984375 end
end

---------------------------------------------------------------------------
-- Tweens & waits
---------------------------------------------------------------------------
local tweens = {}
local frameFns = {}

-- fn(p) is called every frame with eased progress 0..1. Returns a handle.
function FX.Tween(dur, fn, done, ease)
  local tw = { t = 0, dur = max(dur or 0, 0.0001), fn = fn, done = done, ease = ease or Ease.outQuad }
  tweens[#tweens + 1] = tw
  if fn then fn(0) end
  return tw
end

function FX.Wait(sec, fn)
  return FX.Tween(sec, nil, fn, Ease.linear)
end

function FX.Cancel(tw) if tw then tw.dead = true end end

-- Group cancel: every tween/wait created with FX.tag set gets that tag.
function FX.CancelTag(tag)
  for i = 1, #tweens do if tweens[i].tag == tag then tweens[i].dead = true end end
end

local _tween = FX.Tween
function FX.Tween(...)
  local tw = _tween(...)
  tw.tag = FX.tag
  return tw
end
local _wait = FX.Wait
function FX.Wait(sec, fn)
  local tw = FX.Tween(sec, nil, fn, Ease.linear)
  return tw
end

-- Persistent per-frame callback: fn(dt). Return true from fn to remove it.
function FX.OnFrame(fn) frameFns[#frameFns + 1] = fn end

---------------------------------------------------------------------------
-- Particles
---------------------------------------------------------------------------
local live, pool = {}, {}
local MAX_PARTICLES = 320

function FX.SetLayer(frame) FX.layer = frame end

-- o: { tex, x, y, vx, vy, ax, ay, life, size, size2, w, h, r, g, b, a, a2,
--      rot, vrot, blend, flip, fadeIn, drag }
function FX.Emit(o)
  if not FX.layer or #live >= MAX_PARTICLES then return end
  local t = table.remove(pool)
  if not t then t = FX.layer:CreateTexture(nil, "OVERLAY") end
  t:SetTexture(o.path or (FX.MEDIA .. (o.tex or "spark")))
  t:SetBlendMode(o.blend or "ADD")
  t:SetVertexColor(o.r or 1, o.g or 1, o.b or 1)
  t:SetDrawLayer("OVERLAY", o.sub or 7)
  t:Show()
  local p = {
    t = t, x = o.x or 0, y = o.y or 0, vx = o.vx or 0, vy = o.vy or 0, ax = o.ax or 0, ay = o.ay or 0,
    life = o.life or 1, age = 0, size = o.size or 16, size2 = o.size2 or o.size or 16,
    w = o.w, h = o.h, a = o.a or 1, a2 = o.a2 or 0, rot = o.rot or 0, vrot = o.vrot or 0,
    flip = o.flip, flipSpeed = o.flipSpeed or 10, fadeIn = o.fadeIn or 0, drag = o.drag or 0,
  }
  live[#live + 1] = p
  return p
end

local function updateParticles(dt)
  local layer = FX.layer
  if not layer then return end
  local n = #live
  local i = 1
  while i <= n do
    local p = live[i]
    p.age = p.age + dt
    if p.age >= p.life then
      p.t:Hide()
      pool[#pool + 1] = p.t
      live[i] = live[n]
      live[n] = nil
      n = n - 1
    else
      local k = p.age / p.life
      if p.drag > 0 then local d = 1 - p.drag * dt p.vx, p.vy = p.vx * d, p.vy * d end
      p.vx, p.vy = p.vx + p.ax * dt, p.vy + p.ay * dt
      p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
      p.rot = p.rot + p.vrot * dt
      local size = p.size + (p.size2 - p.size) * k
      local w, h = p.w and p.w * size / p.size or size, p.h and p.h * size / p.size or size
      if p.flip then w = w * max(0.08, abs(cos(p.age * p.flipSpeed))) end
      local t = p.t
      t:SetSize(w, h)
      t:ClearAllPoints()
      t:SetPoint("CENTER", layer, "BOTTOMLEFT", p.x, p.y)
      if p.rot ~= 0 then t:SetRotation(p.rot) end
      local a = p.a + (p.a2 - p.a) * k
      if p.fadeIn > 0 and p.age < p.fadeIn then a = a * p.age / p.fadeIn end
      t:SetAlpha(max(0, min(1, a)))
      i = i + 1
    end
  end
end

function FX.ClearParticles()
  for i = #live, 1, -1 do
    live[i].t:Hide()
    pool[#pool + 1] = live[i].t
    live[i] = nil
  end
end

-- Centre of a region in particle-layer coordinates.
function FX.Pos(region)
  local layer = FX.layer
  local cx, cy = region:GetCenter()
  if not cx or not layer:GetLeft() then return 0, 0 end
  local s = region:GetEffectiveScale() / layer:GetEffectiveScale()
  return cx * s - layer:GetLeft(), cy * s - layer:GetBottom()
end

---------------------------------------------------------------------------
-- Canned effects
---------------------------------------------------------------------------
function FX.CoinBurst(x, y, count, power)
  power = power or 1
  for _ = 1, count do
    local ang = random() * pi
    local sp = (120 + random() * 220) * power
    FX.Emit({ tex = "coin", blend = "BLEND", x = x, y = y, vx = cos(ang) * sp, vy = sin(ang) * sp + 80 * power,
      ay = -620, life = 0.9 + random() * 0.6, size = 14 + random() * 8, a = 1, a2 = 0.2,
      flip = true, flipSpeed = 8 + random() * 10 })
  end
end

-- The client's own four-point star (the cooldown flash), drawn additive: a sharper
-- twinkle than our soft spark. Every third sparkle is one.
FX.STAR = "Interface\\Cooldown\\star4"
function FX.Stars(x, y, count, spread, r, g, b)
  for _ = 1, count do
    FX.Emit({ path = FX.STAR, blend = "ADD", x = x + (random() - 0.5) * spread, y = y + (random() - 0.5) * spread,
      vx = (random() - 0.5) * 40, vy = (random() - 0.5) * 40 + 15, life = 0.45 + random() * 0.45,
      size = 18 + random() * 22, size2 = 4, a = 1, a2 = 0, fadeIn = 0.08, r = r or 1, g = g or 0.95, b = b or 0.7,
      rot = random() * pi, vrot = (random() - 0.5) * 6 })
  end
end

function FX.Sparkles(x, y, count, spread, r, g, b)
  local stars = math.floor(count / 3)
  if stars > 0 then FX.Stars(x, y, stars, spread, r, g, b) count = count - stars end
  for _ = 1, count do
    FX.Emit({ tex = "spark", x = x + (random() - 0.5) * spread, y = y + (random() - 0.5) * spread,
      vx = (random() - 0.5) * 60, vy = (random() - 0.5) * 60 + 20, life = 0.5 + random() * 0.5,
      size = 10 + random() * 18, size2 = 2, a = 1, a2 = 0, r = r or 1, g = g or 0.9, b = b or 0.5,
      rot = random() * pi, vrot = (random() - 0.5) * 4 })
  end
end

function FX.FireBurst(x, y, count, scale)
  scale = scale or 1
  for _ = 1, count do
    local ang = random() * 2 * pi
    local sp = (40 + random() * 120) * scale
    FX.Emit({ tex = "flame", x = x, y = y, vx = cos(ang) * sp, vy = sin(ang) * sp + 60,
      ay = 140, drag = 1.5, life = 0.45 + random() * 0.35, size = (18 + random() * 14) * scale, size2 = 4,
      a = 0.95, a2 = 0, r = 1, g = 0.6 + random() * 0.3, b = 0.2 })
  end
  FX.Emit({ tex = "glow", x = x, y = y, life = 0.4, size = 30 * scale, size2 = 110 * scale, a = 0.9, a2 = 0, r = 1, g = 0.55, b = 0.1 })
end

function FX.Shockwave(x, y, size, r, g, b)
  FX.Emit({ tex = "ring", x = x, y = y, life = 0.45, size = size * 0.3, size2 = size * 1.6, a = 0.9, a2 = 0,
    r = r or 1, g = g or 0.8, b = b or 0.3 })
end

-- A burst in a game's own colours (SKINS[game].burst): fire and coins have their own
-- particles, the rest are coloured sparkles. Cosmetic only. power: 1 for a bonus
-- trigger, more for a bigger win.
local BURST = {
  frost = { 0.6, 0.85, 1 }, moon = { 0.8, 0.85, 1 }, arcane = { 1, 0.45, 0.9 }, water = { 0.3, 0.7, 1 },
  shadow = { 0.6, 0.4, 1 }, plague = { 0.5, 1, 0.4 }, gold = { 1, 0.8, 0.3 }, blood = { 1, 0.25, 0.2 },
  storm = { 0.5, 0.7, 1 }, fel = { 0.4, 1, 0.3 },
}
FX.BURST = BURST
function FX.ThemeBurst(kind, x, y, power)
  power = power or 1
  if kind == "fire" then
    FX.FireBurst(x, y, math.floor(14 * power), 0.9 + 0.2 * power)
  elseif kind == "coins" then
    FX.CoinBurst(x, y, math.floor(12 * power), 0.8 + 0.2 * power)
  end
  local c = BURST[kind] or (kind == "fire" and { 1, 0.55, 0.15 }) or { 1, 0.85, 0.35 }
  FX.Sparkles(x, y, math.floor(12 * power), 120 + 40 * power, c[1], c[2], c[3])
  FX.Shockwave(x, y, 140 + 60 * power, c[1], c[2], c[3])
end

-- Shake a frame that is anchored with a single SetPoint.
function FX.Shake(frame, mag, dur)
  local point, rel, relPoint, x0, y0 = frame:GetPoint(1)
  if not point then return end
  if frame.__shake then FX.Cancel(frame.__shake) x0, y0 = frame.__shakeX, frame.__shakeY end
  frame.__shakeX, frame.__shakeY = x0, y0
  frame.__shake = FX.Tween(dur or 0.4, function(p)
    local m = (mag or 6) * (1 - p)
    frame:ClearAllPoints()
    frame:SetPoint(point, rel, relPoint, x0 + (random() - 0.5) * 2 * m, y0 + (random() - 0.5) * 2 * m)
  end, function()
    frame:ClearAllPoints()
    frame:SetPoint(point, rel, relPoint, x0, y0)
    frame.__shake = nil
  end, Ease.linear)
end

-- Scale pop on a frame anchored by its CENTER.
function FX.Pop(frame, from, to, dur, ease, done)
  return FX.Tween(dur or 0.35, function(p) frame:SetScale(max(0.01, from + (to - from) * p)) end, done, ease or Ease.outBack)
end

function FX.Fade(region, from, to, dur, done)
  return FX.Tween(dur or 0.3, function(p) region:SetAlpha(from + (to - from) * p) end, done, Ease.linear)
end

-- Count a money value up on a fontstring, ticking coins.
function FX.CountUp(fs, from, to, dur, fmt, done, tickSound)
  local lastTick = 0
  return FX.Tween(dur, function(p)
    fs:SetText(fmt(floor(from + (to - from) * p + 0.5)))
    if tickSound ~= false and p < 1 and p - lastTick > 0.05 then
      lastTick = p
      FX.Sound("coin")
    end
  end, done, Ease.outQuad)
end

---------------------------------------------------------------------------
-- Driver
---------------------------------------------------------------------------
local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function(_, elapsed)
  local dt = min(elapsed, 0.1) * FX.rate
  FX.time = (FX.time or 0) + dt

  local n = #tweens
  local finished
  for i = 1, n do
    local tw = tweens[i]
    if not tw.dead then
      tw.t = tw.t + dt
      local p = tw.t / tw.dur
      if p >= 1 then p = 1 end
      if tw.fn then tw.fn(tw.ease(p)) end
      if p >= 1 then
        tw.dead = true
        if tw.done then finished = finished or {} finished[#finished + 1] = tw.done end
      end
    end
  end
  local j = 0
  for i = 1, #tweens do
    local tw = tweens[i]
    if not tw.dead then j = j + 1 tweens[j] = tw end
  end
  for i = #tweens, j + 1, -1 do tweens[i] = nil end
  if finished then for i = 1, #finished do finished[i]() end end

  local k = 1
  while k <= #frameFns do
    if frameFns[k](dt) then table.remove(frameFns, k) else k = k + 1 end
  end
  updateParticles(dt)
end)
