local ADDON, ns = ...

ns.PREFIX = "BWCASINO"
-- Table gold moves by trade only (owner, 2026-12-08). Mail can't be verified: the gold
-- landing is seen by one client only, so a tampered addon on either side could claim a
-- mail was sent or deny it arrived, and mail taken with the addon off leaves no trace.
-- Off: no mail deposits, mail payouts or mail cash-outs; gold mailed to a table anyway
-- (an older version) is flagged and never booked. Mail.lua keeps the old code behind this.
ns.TABLE_MAIL = false
ns.PROTOCOL = 8 -- 8 (v0.18.7): agreed trades and mails (TRI/TRA), balance checks (CHK). Everyone at a table needs it.

-- Addon messages are plain text anyone can send. The client's own tonumber also reads
-- "inf", "nan", "0x1F" and "1e9", and a NaN or infinite amount poisons every sum and
-- comparison it touches (NaN is never < or > anything), then sits in the saved data.
-- The files that read addon messages use this instead (local tonumber = ns.WireNumber):
-- plain decimals only ("-12", "3", "1.5", spaces around are fine), finite, within 2^53.
-- Numbers that are already numbers pass if finite. With a base it is the client's own.
-- (security audit, 2026-12-08)
ns.MAX_WIRE = 255 -- the longest addon message the client sends or delivers
local rawToNumber = tonumber
function ns.WireNumber(x, base)
  if base then return rawToNumber(x, base) end
  local n
  if type(x) == "number" then
    n = x
  elseif type(x) == "string" and #x <= 40 then
    local s = x:match("^%s*(.-)%s*$")
    if s:find("^%-?%d+$") or s:find("^%-?%d+%.%d+$") then n = rawToNumber(s) end
  end
  if n and n == n and n <= 9007199254740992 and n >= -9007199254740992 then return n end
  return nil
end

---------------------------------------------------------------------------
-- Inbound message gate (issue #12)
---------------------------------------------------------------------------
-- Whispers outside instances aren't throttled by the server, and some messages make us
-- check an Ed25519 signature (about 20 ms of Lua each). Without a limit, one griefer
-- whispering junk could freeze the game. Every addon message we handle (BWCASINO,
-- BWDISPUTE, BWPIT, BWTRADEW) goes through ns.Admit first:
--   * cheap checks first: a string within the client's limit, from a named sender;
--   * each sender has a token bucket, sized by who they are:
--       table    our host, our house's players, our dispute and trade partners: far above
--                anything real play sends (8 seats on autospin, a resync after a /reload,
--                an 8-seat Deathroll, a dispute book swap). Past it they're DELAYED, never
--                dropped, so no game message is ever lost.
--       known    characters whose key we hold, or Bilgewater Net peers we know first-hand
--       stranger anyone else
--     known and stranger senders who run out are dropped: that's flooding;
--   * all non-table senders together get a per-second allowance; past it their messages
--     wait in a bounded queue (dropped when it's full);
--   * queued messages are handled a few per frame, within a time budget, in the order
--     each sender sent them.
-- The numbers were checked against harness rehearsals of the heaviest real traffic
-- (tools/test_gate.lua): real play never touches a limit.
local Gate = { stats = { admitted = 0, delayed = 0, dropped = 0, peakQueue = 0, peakUse = 0 } }
ns.Gate = Gate
Gate.TIERS = {
  table = { rate = 40, burst = 400 },
  known = { rate = 12, burst = 200 },
  stranger = { rate = 4, burst = 40 },
}
Gate.OUTSIDE_PER_SEC = 120  -- messages a second from everyone but table partners, all together
Gate.QUEUE_MAX = 600        -- waiting messages from non-table senders
Gate.TABLE_QUEUE_MAX = 5000 -- waiting messages from table partners (memory guard only)
Gate.FRAME_MS = 8           -- time spent on waiting messages each frame

local buckets, waiting, order = {}, {}, {}
local queued, tableQueued, draining = 0, 0, false
local win = { t0 = 0, n = 0 }

-- Other files add checks for who counts as a table partner (Session, House, Dispute...).
ns.PartnerChecks = {}
function Gate.TierOf(name)
  for _, f in ipairs(ns.PartnerChecks) do
    local ok, yes = pcall(f, name)
    if ok and yes then return "table" end
  end
  local d = ns.db
  if d and d.pins and d.pins[name] then return "known" end
  local peer = d and d.net and d.net.peers and d.net.peers[name]
  if peer and ns.Net and ns.Net.TRUSTED and ns.Net.TRUSTED[peer.src] then return "known" end
  return "stranger"
end

local function bucket(name, tier)
  local now = GetTime()
  local spec = Gate.TIERS[tier]
  local b = buckets[name]
  if not b then
    b = { tokens = spec.burst, t = now }
    buckets[name] = b
  end
  if b.tier and b.tier ~= tier then
    -- moved up (seated, a key pinned): the bigger allowance applies at once; moved down: capped
    b.tokens = b.tokens + math.max(0, spec.burst - Gate.TIERS[b.tier].burst)
  end
  b.tokens = math.min(spec.burst, b.tokens + (now - b.t) * spec.rate)
  b.t, b.tier = now, tier
  return b
end

local function outsideRoom()
  local now = GetTime()
  if now - win.t0 >= 1 then win.t0, win.n = now, 0 end
  return win.n < Gate.OUTSIDE_PER_SEC
end

local drain
local function enqueue(name, tier, item)
  if tier == "table" then
    if tableQueued >= Gate.TABLE_QUEUE_MAX then Gate.stats.dropped = Gate.stats.dropped + 1 return false end
    tableQueued = tableQueued + 1
  else
    if queued >= Gate.QUEUE_MAX then Gate.stats.dropped = Gate.stats.dropped + 1 return false end
    queued = queued + 1
  end
  item.tier = tier
  local q = waiting[name]
  if not q then q = {} waiting[name] = q order[#order + 1] = name end
  q[#q + 1] = item
  Gate.stats.delayed = Gate.stats.delayed + 1
  Gate.stats.peakQueue = math.max(Gate.stats.peakQueue, queued + tableQueued)
  if not draining then draining = true C_Timer.After(0, drain) end
  return true
end

local function run(item)
  local ok, err = pcall(item.fn, item.prefix, item.text, item.channel, item.sender)
  if not ok and ns.Log then ns.Log("Error handling a queued message from %s: %s", tostring(item.sender), tostring(err)) end
end

function drain()
  local start = debugprofilestop and debugprofilestop() or 0
  local progress = true
  while progress and #order > 0 do
    progress = false
    local i = 1
    while i <= #order do
      local name = order[i]
      local q = waiting[name]
      local item = q and q[1]
      if not item then
        waiting[name] = nil
        table.remove(order, i)
      else
        local b = bucket(name, item.tier)
        if b.tokens >= 1 and (item.tier == "table" or outsideRoom()) then
          b.tokens = b.tokens - 1
          if item.tier ~= "table" then win.n = win.n + 1 queued = queued - 1 else tableQueued = tableQueued - 1 end
          table.remove(q, 1)
          Gate.stats.admitted = Gate.stats.admitted + 1
          run(item)
          progress = true
          if debugprofilestop and debugprofilestop() - start > Gate.FRAME_MS then
            C_Timer.After(0, drain)
            return
          end
        end
        i = i + 1
      end
    end
  end
  if #order > 0 then
    -- everyone left is waiting for tokens: look again shortly
    C_Timer.After(0.05, drain)
  else
    draining = false
  end
end

-- Should this message be handled now? false: dropped, or queued (fn runs it later).
function ns.Admit(prefix, text, channel, sender, fn)
  if type(text) ~= "string" or #text > ns.MAX_WIRE or type(sender) ~= "string" or sender == "" then return false end
  local name = ns.FullName and ns.FullName(sender) or sender
  if not name or name == "" then return false end
  if ns.Me and name == ns.Me() then return true end
  local tier = Gate.TierOf(name)
  local b = bucket(name, tier)
  local item = { prefix = prefix, text = text, channel = channel, sender = sender, fn = fn }
  -- a sender with messages already waiting waits behind them (order matters)
  if waiting[name] and waiting[name][1] then
    if tier ~= "table" and b.tokens < 1 then Gate.stats.dropped = Gate.stats.dropped + 1 return false end
    enqueue(name, tier, item)
    return false
  end
  if b.tokens >= 1 and (tier == "table" or outsideRoom()) then
    b.tokens = b.tokens - 1
    if tier ~= "table" then win.n = win.n + 1 end
    Gate.stats.admitted = Gate.stats.admitted + 1
    local use = Gate.TIERS[tier].burst - b.tokens
    if tier == "table" and use > Gate.stats.peakUse then Gate.stats.peakUse = use end
    return true
  end
  if tier == "table" then enqueue(name, tier, item) return false end
  if b.tokens < 1 then
    -- out of allowance and not a table partner: flooding
    Gate.stats.dropped = Gate.stats.dropped + 1
    return false
  end
  enqueue(name, tier, item) -- has allowance, but strangers as a whole are busy: wait
  return false
end

-- Forget buckets of senders quiet for a while (Gate.Tidy runs from the house tick).
function Gate.Tidy()
  local now = GetTime()
  for name, b in pairs(buckets) do
    if now - b.t > 300 and not waiting[name] then buckets[name] = nil end
  end
end
function Gate.Waiting() return queued + tableQueued end
function Gate.Reset() buckets, waiting, order, queued, tableQueued, draining = {}, {}, {}, 0, 0, false win.t0, win.n = 0, 0 end

-- Games. Each engine calls ns.RegisterGame(engine, meta) when it loads; the
-- game-select window lists them in this order.
ns.GAME_ORDER, ns.GAMES = {}, {}
function ns.RegisterGame(engine, meta)
  meta.id, meta.engine = engine.ID, engine
  if not ns.GAMES[engine.ID] then ns.GAME_ORDER[#ns.GAME_ORDER + 1] = engine.ID end
  ns.GAMES[engine.ID] = meta
end
function ns.Game(id)
  local g = ns.GAMES[id] or ns.GAMES[ns.GAME_ORDER[1]]
  return g.engine
end
function ns.IsGame(id) return id ~= nil and ns.GAMES[id] ~= nil end
-- A full copy of a table (game levels), so a spin can be undone or replayed later.
function ns.DeepCopy(t)
  if type(t) ~= "table" then return t end
  local c = {}
  for k, v in pairs(t) do c[k] = ns.DeepCopy(v) end
  return c
end
-- The biggest win any game can pay, as a multiple of the bet. The house sizes
-- max bets from this so it can always cover every seat hitting it at once.
function ns.MaxWinX()
  local m = 0
  for _, g in pairs(ns.GAMES) do m = math.max(m, g.engine.MAX_WIN_X or 0) end
  return m
end
ns.CHAIN_LENGTH = 200

-- Build identity. Two clients only agree on a spin when every game's math is the
-- same, so a seat needs the same build fingerprint, not just the same protocol.
do
  local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  ns.VERSION = meta and meta(ADDON, "Version") or "dev"
end
local COSMETIC = { Symbols = true, BonusSyms = true, JudgeSyms = true }
-- 8 hex digits over every game's strips, pays and tuning (icons and names left out).
-- Lobby.lua takes it once at load, before any spin can touch an engine.
function ns.BuildPrint()
  if ns.buildPrint then return ns.buildPrint end
  local buf, seen = { "p", tostring(ns.PROTOCOL) }, {}
  local function walk(v, depth)
    local t = type(v)
    if t == "number" then buf[#buf + 1] = ("%.12g"):format(v)
    elseif t == "string" then buf[#buf + 1] = "'" .. v
    elseif t == "boolean" then buf[#buf + 1] = v and "T" or "F"
    elseif t == "table" then
      if seen[v] or depth > 8 or v == ns then buf[#buf + 1] = "@" return end
      seen[v] = true
      local keys = {}
      for k, x in pairs(v) do
        local tk, tx = type(k), type(x)
        if (tk == "string" or tk == "number") and not COSMETIC[k] and tx ~= "function" and tx ~= "userdata" then keys[#keys + 1] = k end
      end
      table.sort(keys, function(a, b)
        local ta, tb = type(a), type(b)
        if ta ~= tb then return ta < tb end
        return a < b
      end)
      buf[#buf + 1] = "{"
      for _, k in ipairs(keys) do
        buf[#buf + 1] = tostring(k) .. "="
        walk(v[k], depth + 1)
      end
      buf[#buf + 1] = "}"
    end
  end
  for _, id in ipairs(ns.GAME_ORDER) do
    buf[#buf + 1] = id
    walk(ns.GAMES[id].engine, 0)
  end
  local s = table.concat(buf, ",")
  local h1, h2 = 5381, 7
  local byte = string.byte
  for i = 1, #s, 64 do
    local bytes = { byte(s, i, i + 63) }
    for j = 1, #bytes do
      local b = bytes[j]
      h1 = (h1 * 33 + b) % 4294967296
      h2 = (h2 * 31 + b + h1 % 251) % 4294967296
    end
  end
  local x = (h1 + h2 * 2654435761) % 4294967296
  ns.buildPrint = ("%04x%04x"):format(math.floor(x / 65536), x % 65536)
  ns.buildBytes = #s
  return ns.buildPrint
end
-- "v0.13.0 (1a2b3c4d)"
function ns.BuildName(ver, fp) return ("v%s (%s)"):format(ver or ns.VERSION, fp or ns.BuildPrint()) end

ns.BET_LADDER = {
  1, 2, 5, 10, 20, 50,                       -- copper
  100, 200, 500, 1000, 2000, 5000,           -- silver
  10000, 20000, 50000, 100000, 200000, 500000, 1000000, -- gold
}

-- Every game takes every stake on the ladder; what a seat may actually bet is
-- set by the house: its own max bet (if it set one) and what its bankroll covers.
function ns.GameBets() return ns.BET_LADDER end
function ns.IsBet(bet)
  for i = 1, #ns.BET_LADDER do if ns.BET_LADDER[i] == bet then return true end end
  return false
end
-- The house's max-bet setting: 0 = automatic (bankroll only), or a cap in copper.
ns.MAXBET_STEPS = { 0, 100, 500, 1000, 5000, 10000, 50000, 100000, 500000, 1000000 }

-- Max bets are worked out per game from the gold the house can risk on one seat:
-- a game whose top win is X pays at most X times the bet, the stake already taken,
-- so its max bet is floor(risk / (X - 1)). The house sends that risk ("seat risk")
-- in copper, so a 90c house still offers blackjack (8x) while a 15000x slot waits
-- for a bigger bankroll. The house checks every bet with the same sum.
-- Houses before 0.18.5 sent only a "base" max bet: the bet whose REF_X win they
-- covered. It still goes out for them, and a new client falls back to it.
ns.REF_X = 5000
function ns.RiskFromBase(base) return (tonumber(base) or 0) * (ns.REF_X - 1) end
function ns.GameMaxFromRisk(game, risk)
  local X = ns.Game(game).MAX_WIN_X or ns.REF_X
  return math.floor((risk or 0) / (X - 1))
end
-- Largest bet on a game: what the seat's risk covers, never above the house's cap.
function ns.GameMaxBet(game, risk, cap)
  local m = ns.GameMaxFromRisk(game, risk)
  if cap and cap > 0 and cap < m then m = cap end
  return m
end
-- A seated player's risk: what the house sent, else (an older house) its base.
function ns.SeatRisk(s)
  if not s then return 0 end
  return s.risk or ns.RiskFromBase(s.maxBet)
end
-- Store the limits a house sent: base always, seat risk when it's a 0.18.5+ house.
function ns.SetSeatLimits(s, base, risk)
  s.maxBet = tonumber(base) or s.maxBet or 0
  risk = tonumber(risk)
  if risk then s.risk = risk else s.risk = ns.RiskFromBase(s.maxBet) end
end
function ns.SeatGameMax(s, game)
  -- a player-vs-player game risks none of the house's gold: only its max-bet cap (and your balance) limit a stake
  if ns.GAMES[game] and ns.GAMES[game].pvp then
    local cap = s and s.cap or 0
    return cap > 0 and cap or ns.BET_LADDER[#ns.BET_LADDER]
  end
  return ns.GameMaxBet(game, ns.SeatRisk(s), s and s.cap)
end
-- Games playable at this risk: those whose max bet reaches the smallest stake.
-- Returns how many, and the list of game ids (in lobby order).
function ns.PlayableGames(risk, cap)
  local ids = {}
  for _, id in ipairs(ns.GAME_ORDER) do
    -- player-vs-player games (Gadgetzan Deathroll) put none of the house's gold at risk
    if not ns.GAMES[id].pvp and ns.GameMaxBet(id, risk, cap) >= ns.BET_LADDER[1] then ids[#ids + 1] = id end
  end
  return #ids, ids
end
-- The biggest max bet over all games (the lowest top win gets it), and that game.
function ns.BiggestMaxBet(risk, cap)
  local best, bestGame = 0, nil
  for _, id in ipairs(ns.GAME_ORDER) do
    local b = ns.GAMES[id].pvp and 0 or ns.GameMaxBet(id, risk, cap)
    if b > best then best, bestGame = b, id end
  end
  return best, bestGame
end

-- The most one spin with this option can pay, x the bet. Only roulette's chips
-- change it; every other game pays at most its MAX_WIN_X.
function ns.SpinTopX(game, opt)
  local G = ns.Game(game)
  if G.MaxWinX then return G.MaxWinX(opt) end
  return G.MAX_WIN_X or ns.REF_X
end
-- The biggest bet allowed with this option under a game max bet: no more than the
-- max bet, and no more than the max bet's top win in total (several roulette chips).
function ns.MaxBetFor(game, opt, gameMax)
  local X, top = ns.Game(game).MAX_WIN_X or ns.REF_X, ns.SpinTopX(game, opt)
  if top > X then return math.floor(gameMax * X / top) end
  return gameMax
end
-- The most one spin can pay back (stake included): a game's top win at a bet.
function ns.MaxPayout(game, bet)
  return math.floor((bet or 0) * (ns.Game(game).MAX_WIN_X or 0))
end
-- The biggest single payout anywhere at a house (seat risk, cap): the game
-- whose max bet times its top win is largest. Returns payout, game id, that bet.
function ns.HouseTopPayout(risk, cap)
  local best, bestGame, bestBet = 0, nil, 0
  for _, id in ipairs(ns.GAME_ORDER) do
    local b = ns.GAMES[id].pvp and 0 or ns.GameMaxBet(id, risk, cap)
    local p = ns.MaxPayout(id, b)
    if p > best then best, bestGame, bestBet = p, id, b end
  end
  return best, bestGame, bestBet
end
-- "12,500g" for big sums (silver and copper dropped), full coins below 1g.
function ns.ShortGold(copper)
  copper = math.floor(copper or 0)
  if copper < 10000 then return ns.Money(copper, true) end
  local s = tostring(math.floor(copper / 10000))
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
  return out .. "g"
end

local floor = math.floor

function ns.Print(msg, ...)
  if select("#", ...) > 0 then msg = msg:format(...) end
  DEFAULT_CHAT_FRAME:AddMessage("|cffffb000Bilgewater:|r " .. msg)
end

-- "1g 20s 5c" with WoW coin colours.
function ns.Money(copper, plain)
  copper = floor(copper or 0)
  local neg = copper < 0
  if neg then copper = -copper end
  local g, s, c = floor(copper / 10000), floor(copper / 100) % 100, copper % 100
  local parts = {}
  if plain then
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if s > 0 then parts[#parts + 1] = s .. "s" end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
  else
    if g > 0 then parts[#parts + 1] = "|cffffd700" .. g .. "g|r" end
    if s > 0 then parts[#parts + 1] = "|cffc7c7cf" .. s .. "s|r" end
    if c > 0 or #parts == 0 then parts[#parts + 1] = "|cffeda55f" .. c .. "c|r" end
  end
  return (neg and "-" or "") .. table.concat(parts, " ")
end

-- Tidy a typed or pasted character name into { name, realm }.
-- WoW: Forever names are a first and last name ("Grizzle Gearbolt"), so a single
-- space inside the name is real and kept. Anything else that sneaks in is
-- dropped: colour codes and player links (pasted from chat), [brackets],
-- extra or edge whitespace, and a dangling "-" with no realm after it.
-- Each word starts with a capital, as the client stores names; replies to an
-- invite are matched without regard to case (ns.SameName). Returns nil when nothing usable is left.
local function capWord(w)
  return w:sub(1, 1):upper() .. w:sub(2)
end

-- the realm name the client gives us; WoW: Forever has none (""), and there a
-- character is "First Surname" instead of "Name-Realm"
local function myRealm()
  return GetNormalizedRealmName and GetNormalizedRealmName() or (GetRealmName and GetRealmName() or ""):gsub("%s", "")
end
ns.MyRealm = myRealm

-- Which "world" this character plays in: faction and realm, as "A/Realm" or "H/Realm".
-- Trades, mail and communities don't cross factions or realms, and saved net data is
-- shared by every character on the account, so lists use this to hide what this
-- character can't join. Forever gives no realm name; the realmName setting may.
local FACTION = { Alliance = "A", Horde = "H" }
function ns.MyWorld()
  local f = UnitFactionGroup and FACTION[UnitFactionGroup("player") or ""] or "?"
  local realm = myRealm() or ""
  if realm == "" and GetCVar then
    local ok, v = pcall(GetCVar, "realmName")
    if ok and type(v) == "string" then realm = v end
  end
  return f .. "/" .. realm:gsub("[%s~/,:|]", "")
end

-- Can this character deal with someone in world w? Unknown parts (old records) count as yes.
function ns.SameWorld(w)
  if type(w) ~= "string" then return true end
  local f, realm = w:match("^([AH?]?)/(.*)$")
  if not f then return true end
  local mf, mr = ns.MyWorld():match("^([AH?]?)/(.*)$")
  if f ~= "" and f ~= "?" and mf ~= "?" and f ~= mf then return false end
  if realm ~= "" and mr ~= "" and realm ~= mr then return false end
  return true
end

function ns.CleanName(raw)
  if type(raw) ~= "string" then return nil end
  local s = raw:match("|Hplayer:([^|:]+)") or raw -- a pasted player link: its target
  s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")
  s = s:gsub("[%[%]]", ""):gsub("%s+", " ")
  local name, realm = s, nil
  local dash = s:find("-", 1, true)
  if dash then name, realm = s:sub(1, dash - 1), s:sub(dash + 1) end
  name = name:match("^%s*(.-)%s*$")
  realm = realm and realm:gsub("[%s%-]", "") or ""
  local mine = myRealm()
  if mine == "" then
    -- no realms: what follows a "-" is a surname ("Grizzle-Gearbolt"), or nothing
    if realm ~= "" and not name:find(" ", 1, true) and realm:find("^%a+$") then name = name .. " " .. realm end
    realm = ""
  end
  name = name:gsub("%S+", capWord)
  if name == "" then return nil end
  if realm == "" or realm:lower() == mine:lower() then realm = mine end
  return name, realm
end

-- Always "Name-Realm" so cross-realm comparisons are stable ("First Surname"
-- on a client with no realm name).
function ns.FullName(name)
  local n, realm = ns.CleanName(name)
  if not n then return nil end
  return realm ~= "" and (n .. "-" .. realm) or n
end

-- Who to address a whisper or mail to: the bare name for someone on our own
-- realm (every client takes that), Name-Realm only for another realm. Never
-- a name with a dangling "-".
function ns.WhisperTarget(full)
  local n, realm = ns.CleanName(full)
  if not n then return full end
  if realm == myRealm() then return n end
  return n .. "-" .. realm
end

-- Two names for the same character, whatever the case.
function ns.SameName(a, b)
  return a ~= nil and b ~= nil and a:lower() == b:lower()
end

function ns.ShortName(full)
  if full and myRealm() == "" then return (full:gsub("%-$", "")) end
  return Ambiguate and Ambiguate(full, "short") or (full and full:match("^[^-]+")) or full
end

-- Short name on our own realm, Name-Realm otherwise: what chat would show.
function ns.DisplayName(full)
  if not full then return full end
  local n, realm = full:match("^(.-)%-([^-]*)$")
  if n and realm ~= myRealm() and realm ~= "" then return full end
  return ns.ShortName(full)
end

-- A unit's whole name. On WoW: Forever UnitName gives (first name, surname),
-- where other clients give (name, realm).
function ns.UnitFull(unit)
  local n, second = UnitName(unit)
  if n and second and second ~= "" then
    return myRealm() == "" and (n .. " " .. second) or (n .. "-" .. second)
  end
  return (GetUnitName and GetUnitName(unit, true)) or n
end

function ns.Me()
  return ns.FullName(ns.UnitFull("player"))
end

-- Saved data is shared by every character on the WoW account (SavedVariables), but a
-- house, a seat at someone's table, cash-outs we're owed and what we know of hosts belong
-- to one character: an alt must never host with its main's players or cash out its main's
-- balance (v0.18.7). They live in db.chars[name]; ns.db reads and writes them there
-- for whoever is logged in, and everything else from the shared table.
ns.PER_CHAR = { house = true, session = true, myClaims = true, hostStats = true }

local function houseDefaults(h)
  h.accounts = h.accounts or {}
  h.seats = h.seats or 4               -- players at once
  h.bankroll = h.bankroll or 0         -- most of your own gold at risk (0 = all spare gold)
  h.autoSeat = h.autoSeat or false     -- seat players without asking
  h.autoCollect = h.autoCollect ~= false -- collect mailed deposits when the mailbox opens
  h.idleMinutes = h.idleMinutes or 15
  h.maxBetCap = h.maxBetCap or 0       -- the house's own max bet (0 = automatic, from the bankroll)
  h.betx = nil
  h.feed = h.feed or {}
end

-- Whose are the records saved before v0.18.7 (one set for the whole account)? Every signed
-- statement names its host and player, so the house's and the seat's say whose they are.
local function legacyOwner(db)
  local function field(text, i) return text and select(i, strsplit("|", text)) or nil end
  for _, a in pairs(db.house and db.house.accounts or {}) do
    for _, text in pairs(a.stmts or {}) do local h = field(text, 2) if h and h ~= "" then return h end end
    if a.psig and a.psig.text then local h = field(a.psig.text, 2) if h and h ~= "" then return h end end
  end
  local s = db.session
  for _, r in ipairs(s and s.receipts or {}) do local p = field(r.text, 3) if p and p ~= "" then return p end end
end
ns.LegacyOwner = legacyOwner

-- This character's own records (made, with the old shared set moved in, the first time).
local cMe, cRec
local function charRec(db)
  local me = ns.Me()
  if not me or me == "" then me = "?" end
  if me == cMe and cRec and db.chars and db.chars[me] == cRec then return cRec end
  db.chars = db.chars or {}
  local c = db.chars[me]
  if me ~= "?" then
    local moved
    for k in pairs(ns.PER_CHAR) do if rawget(db, k) ~= nil then moved = true end end
    if moved then
      local owner = legacyOwner(db) or me
      local o = db.chars[owner] or {}
      db.chars[owner] = o
      for k in pairs(ns.PER_CHAR) do
        if o[k] == nil then o[k] = rawget(db, k) end
        rawset(db, k, nil)
      end
      if owner ~= me then
        db.charNotes = db.charNotes or {}
        db.charNotes[#db.charNotes + 1] = ("Your house and table records were %s's: they stay with %s (log in there to use them)."):format(owner, owner)
      end
      c = db.chars[me]
    end
    -- anything parked before the name was known
    local q = db.chars["?"]
    if q and not c then c, db.chars["?"] = q, nil db.chars[me] = c end
  end
  if not c then c = {} db.chars[me] = c end
  c.house = c.house or {}
  houseDefaults(c.house)
  if c.house.open == nil then c.house.open = db.allowHosting end
  c.hostStats = c.hostStats or {}
  cMe, cRec = me, c
  return c
end
ns.CharRecord = function() return charRec(BilgewaterCasinoDB) end

function ns.InitDB()
  BilgewaterCasinoDB = BilgewaterCasinoDB or {}
  local db = BilgewaterCasinoDB
  db.history = db.history or {}
  db.allowHosting = db.allowHosting ~= false
  db.minimap = db.minimap or { angle = 200 }
  db.sessions = nil
  -- the player's own protections (all amounts in copper; 0 = off)
  db.protect = db.protect or {}
  local p = db.protect
  p.warnAt = p.warnAt or 500 * 10000     -- warn before leaving more than this with one host
  p.newWarnAt = p.newWarnAt or 100 * 10000 -- ...or this, with a host that hasn't paid you out yet
  p.autoCashout = p.autoCashout or 0     -- ask for a payout once your balance reaches this
  -- the house, the seat, our cash-out claims and host records: per character (see ns.PER_CHAR)
  ns.db = setmetatable({}, {
    __index = function(_, k) if ns.PER_CHAR[k] then return charRec(db)[k] end return db[k] end,
    __newindex = function(_, k, v) if ns.PER_CHAR[k] then charRec(db)[k] = v else db[k] = v end end,
  })
  charRec(db)
  -- signing keys leave the saved table now and go back at logout (Fair.lua)
  if ns.Fair and ns.Fair.HideKeys then ns.Fair.HideKeys() end
end

---------------------------------------------------------------------------
-- Addon messages
---------------------------------------------------------------------------
-- Whispers outside instances aren't throttled, but group/guild traffic and
-- instanced whispers share a 10-message allowance per prefix that refills at
-- one a second. Anything the server refuses for throttling is queued and
-- retried in order, so a busy house never silently drops a message.
local queue, pumping = {}, false
local THROTTLED = 3 -- Enum.SendAddonMessageResult.AddonMessageThrottle

-- When we last addon-whispered each name (lower case, as sent), so the "No player
-- named ... is currently playing." that a whisper to someone offline bounces back
-- with can be kept out of chat: it's ours, not the player's (ns.IsOurBounce).
ns.whisperedAt = {}
ns.BOUNCE_WINDOW = 10 -- seconds a bounce can take to come back

local function rawSend(msg, channel, target)
  if channel == "WHISPER" then
    target = ns.WhisperTarget(target)
    if type(target) == "string" then ns.whisperedAt[target:lower()] = GetTime() end
  end
  local r = select(-1, C_ChatInfo.SendAddonMessage(ns.PREFIX, msg, channel, target))
  return r ~= THROTTLED and r ~= false
end

local function pump()
  while queue[1] do
    local m = queue[1]
    if not rawSend(m[1], m[2], m[3]) then
      C_Timer.After(1, pump)
      return
    end
    table.remove(queue, 1)
  end
  pumping = false
end

-- The name in a "No player named X is currently playing." line, or nil.
local notFoundPat
function ns.BouncedName(msg)
  if type(msg) ~= "string" or not ERR_CHAT_PLAYER_NOT_FOUND_S then return end
  notFoundPat = notFoundPat or ("^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$")
  return msg:match(notFoundPat)
end

-- Did one of our own addon whispers just bounce off this name?
function ns.IsOurBounce(who)
  if not who then return false end
  local full = ns.FullName(who)
  local t = ns.whisperedAt[who:lower()] or (full and ns.whisperedAt[(ns.WhisperTarget(full) or full):lower()])
  return t ~= nil and GetTime() - t < ns.BOUNCE_WINDOW
end

-- Hide those bounces from chat, whoever they were for (host, players, net peers).
-- Whoever cares (seat, net, house) still hears them through the SYSTEM_MESSAGE event;
-- a seated player gets one plain line instead (Session.lua).
if ChatFrame_AddMessageEventFilter then
  ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", function(_, _, msg)
    return ns.IsOurBounce(ns.BouncedName(msg))
  end)
end

function ns.SendRaw(msg, channel, target)
  if pumping or not rawSend(msg, channel, target) then
    queue[#queue + 1] = { msg, channel, target }
    if not pumping then pumping = true C_Timer.After(1, pump) end
  end
end

-- Appends a line to the permanent audit log (kept across sessions).
function ns.Log(fmt, ...)
  local line = date("%Y-%m-%d %H:%M:%S") .. "  " .. fmt:format(...)
  local h = ns.db.history
  h[#h + 1] = line
  while #h > 2000 do table.remove(h, 1) end
  if ns.Fire then ns.Fire("HISTORY") end
end
