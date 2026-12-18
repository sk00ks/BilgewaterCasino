-- Multi-client WoW mock for the integration tests. dofile("harness.lua") returns T.
local tunpack = table.unpack or unpack -- Lua 5.3 (Fengari) / 5.1 (run51.lua)
local ROOT = "../BilgewaterCasino/"
local FILES = { "Libs/sha256.lua", "Libs/ed25519.lua", "Core.lua", "Fair.lua", "Engine.lua", "WolfEngine.lua", "WorgenEngine.lua", "FaireEngine.lua", "BassEngine.lua", "HeistEngine.lua", "CrewEngine.lua", "AnubisEngine.lua", "BoarEngine.lua", "FishEngine.lua", "WindsEngine.lua", "TreatsEngine.lua", "WantedEngine.lua", "BootyEngine.lua", "OnyxiaEngine.lua", "KodoEngine.lua", "AzsharaEngine.lua", "VaultEngine.lua", "RouletteEngine.lua", "KenoEngine.lua", "DiceEngine.lua", "BlackjackEngine.lua", "FirelandsEngine.lua", "SmokywoodEngine.lua", "LunarEngine.lua", "PlinkoEngine.lua", "ArenaEngine.lua", "PitEngine.lua", "FX.lua", "Voices.lua", "Models.lua",
  "Session.lua", "House.lua", "Verify.lua", "Mail.lua", "Net.lua", "Board.lua", "Community.lua", "Keys.lua", "Leaderboard.lua", "Sim.lua", "UI.lua", "WolfUI.lua", "WorgenUI.lua", "FaireUI.lua", "BassUI.lua", "HeistUI.lua", "CrewUI.lua", "AnubisUI.lua", "BoarUI.lua", "FishUI.lua", "WindsUI.lua", "TreatsUI.lua", "WantedUI.lua", "BootyUI.lua", "OnyxiaUI.lua", "KodoUI.lua", "AzsharaUI.lua", "VaultUI.lua", "RouletteUI.lua", "KenoUI.lua", "DiceUI.lua", "BlackjackUI.lua", "FirelandsUI.lua", "SmokywoodUI.lua", "LunarUI.lua", "PlinkoUI.lua", "ArenaUI.lua", "PitUI.lua", "Lobby.lua", "Report.lua", "Dispute.lua", "DisputeUI.lua", "TradeWatch.lua", "Pit.lua" }
local T = { clients = {}, list = {}, sounds = {}, now = 0, timers = {}, epoch = os.time() }

-- Generic mock widget: any method call works and returns another mock.
local mockMeta = {}
local function mock() return setmetatable({ scripts = {}, events = {} }, mockMeta) end
local methodFor
local METHODS = {}
mockMeta.__index = function(t, k)
  if type(k) ~= "string" then return nil end
  local m = METHODS[k]
  if m == nil then m = methodFor(k) or false METHODS[k] = m end
  return m or nil
end
-- Frames made by CreateFrame that ever got an OnUpdate, in creation order: the
-- only ones T.run has to tick (walking every frame each tick was half the run time).
local function trackUpdater(f)
  local c = f.__hc
  if not c or f.__ht then return end
  f.__ht = true
  local list = c.updaters
  local i = #list + 1
  while i > 1 and list[i - 1].__hi > f.__hi do list[i] = list[i - 1] i = i - 1 end
  list[i] = f
end
methodFor = function(k)
  if not k:match("^%u") then return nil end
  if k == "SetScript" then return function(self, name, fn) self.scripts[name] = fn if name == "OnUpdate" and fn then trackUpdater(self) end end end
  if k == "GetScript" then return function(self, name) return self.scripts[name] end end
  if k == "RegisterEvent" then return function(self, e) self.events[e] = true end end
  if k == "IsShown" then return function(self) return self.shown end end
  if k == "Show" then return function(self) self.shown = true if self.scripts.OnShow then self.scripts.OnShow(self) end end end
  if k == "Hide" then return function(self) self.shown = false end end
  if k == "SetShown" then return function(self, v) self.shown = v and true or false end end
  if k == "GetChecked" then return function() return true end end
  if k == "HasFocus" then return function() return false end end
  if k == "GetText" then return function(self) return self.txt or "" end end
  if k == "SetText" then return function(self, v) self.txt = v end end
  if k == "GetFrameLevel" then return function() return 1 end end
  if k == "GetFont" then return function() return "Fonts\\FRIZQT__.TTF", 12, "" end end
  if k == "GetCenter" then return function() return 200, 300 end end
  if k == "GetLeft" or k == "GetBottom" then return function() return 0 end end
  if k == "GetWidth" or k == "GetHeight" or k == "GetEffectiveScale" or k == "GetScale" or k == "GetAlpha" then
    return function() return 1 end
  end
  if k == "GetVertexColor" then return function() return 1, 1, 1, 1 end end
  if k == "GetPoint" then return function() return "CENTER", nil, "CENTER", 0, 0 end end
  if k == "IsEnabled" then return function(self) return self.enabled ~= false end end
  if k == "SetEnabled" then return function(self, v) self.enabled = v and true or false end end
  if k == "Enable" then return function(self) self.enabled = true end end
  if k == "Disable" then return function(self) self.enabled = false end end
  if k == "CreateTexture" or k == "CreateFontString" then
    return function(self) local t = mock() t.isRegion = true return t end
  end
  return function() return mock() end
end
T.mock = mock

-- The player clicks the newest [Join: ...] invite in their chat: Blizzard's own code redeems it.
function T.clickInvite(c)
  for i = #c.out, 1, -1 do
    local code = c.out[i]:match("|HclubTicket:([%w]+)|h")
    if code then c.blizzard = true c.env.C_Club.RedeemTicket(code) c.blizzard = nil return code end
  end
end

local trade -- { a = client, b = client }

function T.newClient(name, money)
  local c = { name = name .. "-Realm", short = name, money = money, out = {}, tradeMoney = 0, inbox = {}, mail = {}, popups = {} }
  T.clients[c.name] = c
  T.list[#T.list + 1] = c
  local env = setmetatable({}, { __index = _G })
  c.env = env
  env._G = env
  env.bit = bit
  env.print = print
  env.tinsert, env.unpack = table.insert, tunpack
  -- time() follows the harness clock (T.now), so suites don't depend on how fast the runner is:
  -- two events a T.run(2) apart are 2 s apart, as in game. time(tbl) still converts a date.
  env.date = os.date
  -- the Forever client (Classic 1.15-based); numbers here are only shaped like it
  env.GetBuildInfo = function() return "1.15.8", "60000", "Nov 20 2026", 11508 end
  env.GetLocale = function() return "enUS" end
  env.time = function(t) if t ~= nil then return os.time(t) end return T.time() end
  env.GetTime = function() return T.now end
  env.debugprofilestop = function() return T.now * 1000 end
  env.strsplit = function(sep, s)
    local out = {}
    for piece in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = piece end
    return tunpack(out)
  end
  env.GetNormalizedRealmName = function() return "Realm" end
  env.GetRealmName = function() return "Realm" end
  -- c.faction: "Alliance" (default) or "Horde"; c.realm overrides the realm (Forever gives "")
  env.UnitFactionGroup = function() return c.faction or "Alliance" end
  env.Ambiguate = function(n) return (n:match("^[^-]+")) end
  env.UnitName = function(u) if u == "player" then return name end end
  env.GetUnitName = function(u)
    if u == "target" then return c.target and c.target.short end
    if u == "NPC" then return trade and (trade.a == c and trade.b.short or trade.a.short) end
  end
  env.UnitExists = function(u) return u == "target" and c.target ~= nil end
  env.UnitIsPlayer = function() return c.target ~= nil end
  -- a character's permanent ID; tests change c.guid to play a deleted-and-remade character
  c.guid = "Player-1-" .. name
  env.UnitGUID = function(u)
    if u == "player" then return c.guid end
    if u == "target" or u == "NPC" then return c.target and c.target.guid end
  end
  env.GetNumGroupMembers = function() return 0 end
  env.IsInRaid = function() return false end
  env.IsInGuild = function() return c.guild end
  env.UnitLevel = function() return c.level or 60 end
  env.UnitClass = function() return "Rogue", c.class or "ROGUE" end
  -- communities: T.clubs = { { id, name, members = { client, ... }, leader = client } }
  env.Enum = { ClubType = { BattleNet = 0, Character = 1, Guild = 2, Other = 3 },
    ClubMemberPresence = { Unknown = 0, Online = 1, OnlineMobile = 2, Offline = 3, Away = 4, Busy = 5 },
    ClubRoleIdentifier = { Owner = 1, Leader = 2, Moderator = 3, Member = 4 } }
  local function clubOf(id) for _, k in ipairs(T.clubs or {}) do if k.id == id then return k end end end
  env.C_Club = {
    GetSubscribedClubs = function()
      local out = {}
      for _, k in ipairs(T.clubs or {}) do
        for _, m in ipairs(k.members) do
          if m == c then out[#out + 1] = { clubId = k.id, name = k.name, clubType = 1, memberCount = k.count or #k.members } end
        end
      end
      return out
    end,
    GetClubMembers = function(id) local k = clubOf(id) local ids = {} for i in ipairs(k.members) do ids[i] = i end return ids end,
    GetMemberInfo = function(id, i)
      local m = clubOf(id).members[i]
      return { name = m.short, isSelf = m == c, presence = m.offline and 3 or 1, role = clubOf(id).leader == m and 1 or 4 }
    end,
    RequestTickets = function(id) T.later(c, "CLUB_TICKETS_RECEIVED", id) end,
    -- k.tickets: full ticket infos (uses, expiry); k.ticket: one never-expiring, unlimited code
    GetTickets = function(id) local k = clubOf(id) if k.tickets then return k.tickets end return k.ticket and { { ticketId = k.ticket, allowedRedeemCount = 0, currentRedeemCount = 0, expirationTime = 0 } } or {} end,
    -- protected: from addon code WoW blocks it (ADDON_ACTION_BLOCKED + its dialog). Only the
    -- player's own click on a clubTicket link in chat (T.clickInvite) redeems.
    RedeemTicket = function(code)
      if not c.blizzard then T.blocked = (T.blocked or 0) + 1 T.later(c, "ADDON_ACTION_BLOCKED", "BilgewaterCasino", "C_Club.RedeemTicket()") return end
      for _, k in ipairs(T.clubs or {}) do if k.ticket == code then k.members[#k.members + 1] = c end end
      T.later(c, "CLUB_ADDED")
    end,
    -- invitations: k.membersInvite lets every member invite; T.blockInvites makes WoW refuse
    -- invites that don't come from a click (c.clicking marks one)
    GetClubPrivileges = function(id)
      local k = clubOf(id)
      return { canSendInvitation = k.leader == c or k.membersInvite and true or false }
    end,
    SendCharacterInvitation = function(id, name)
      if T.blockInvites and not c.clicking then T.forbidden = (T.forbidden or 0) + 1 T.later(c, "ADDON_ACTION_FORBIDDEN", "BilgewaterCasino", "C_Club.SendCharacterInvitation()") return end
      T.invites = T.invites or {}
      T.invites[#T.invites + 1] = { from = c, club = id, name = name }
      for _, o in ipairs(T.list) do
        if o.short == name or o.name == name then
          o.invitations = o.invitations or {}
          o.invitations[id] = true
          T.later(o, "CLUB_INVITATION_ADDED_FOR_SELF")
        end
      end
    end,
    GetInvitationsForSelf = function()
      local out = {}
      for id in pairs(c.invitations or {}) do
        local k = clubOf(id)
        out[#out + 1] = { club = { clubId = id, name = k.name, clubType = 1 } }
      end
      return out
    end,
    AcceptInvitation = function(id)
      local k = clubOf(id)
      c.invitations[id] = nil
      k.members[#k.members + 1] = c
      T.later(c, "CLUB_ADDED")
    end,
    DeclineInvitation = function(id) c.invitations[id] = nil end,
  }
  env.InCombatLockdown = function() return c.inCombat end
  env.C_FriendList = {
    GetNumFriends = function() return #(c.friends or {}) end,
    GetFriendInfoByIndex = function(i) local f = c.friends[i] return { name = f.short, connected = not f.offline } end,
  }
  env.SendChatMessage = function(msg, chan)
    if chan ~= "SAY" then return end
    for _, o in ipairs(T.list) do if o ~= c and not o.offline and o.near == c.near then T.later(o, "CHAT_MSG_SAY", msg, c.short) end end
  end
  env.GetMoney = function() return c.money end
  env.ERR_TRADE_COMPLETE = "Trade complete."
  env.ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
  env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) c.out[#c.out + 1] = m end }
  -- chat filters: c.chat holds the system lines the player actually sees
  c.chatFilters, c.chat = {}, {}
  env.ChatFrame_AddMessageEventFilter = function(event, fn)
    c.chatFilters[event] = c.chatFilters[event] or {}
    table.insert(c.chatFilters[event], fn)
  end
  env.UISpecialFrames = {}
  env.BackdropTemplateMixin = {}
  env.Mixin = function(t) return t end
  env.UIParent, env.TradeFrame, env.GameTooltip, env.MailFrame = mock(), mock(), mock(), mock()
  env.StaticPopupDialogs = {}
  env.StaticPopup_Show = function(which, a, b, data)
    c.popups[#c.popups + 1] = { which = which, a = a, b = b, data = data }
    return mock()
  end
  env.SlashCmdList = {}
  env.GetFileIDFromPath = function() return 1 end
  env.PlaySoundFile = function(path)
    if type(path) == "number" then T.sounds.fileid = (T.sounds.fileid or 0) + 1 return true, 1 end
    local n = path:match("([%w_]+)%.ogg$")
    T.sounds[n or path] = (T.sounds[n or path] or 0) + 1
    return true, 1
  end
  env.PlaySound = function(id) T.sounds["kit" .. tostring(id)] = (T.sounds["kit" .. tostring(id)] or 0) + 1 return true end
  env.StopSound = function() end
  env.IsControlKeyDown = function() return false end
  env.C_Timer = { After = function(sec, fn) T.timers[#T.timers + 1] = { at = T.now + sec, fn = fn } end }
  env.CreateFrame = function()
    local f = mock()
    c.frames = c.frames or {}
    c.updaters = c.updaters or {}
    c.frames[#c.frames + 1] = f
    f.__hc, f.__hi = c, #c.frames
    return f
  end
  env.C_ChatInfo = {
    RegisterAddonMessagePrefix = function() end,
    SendAddonMessage = function(prefix, msg, channel, target)
      assert(#msg <= 255, "addon message too long: " .. #msg)
      if c.addonOff then return 0 end -- (a test switched this client's addon off: nothing leaves)
      if channel == "WHISPER" then
        -- the server takes a bare name (same realm) or Name-Realm
        local to = T.clients[ns_full(target)]
        if not to or to.offline then -- (a name nobody plays is just offline)
          T.later(c, "CHAT_MSG_SYSTEM", ("No player named '%s' is currently playing."):format(to and to.short or tostring(target):match("^[^-]+")))
        elseif not to.addonOff then
          to.queue = to.queue or {}
          table.insert(to.queue, { prefix, msg, "WHISPER", c.name })
        end
      else
        for _, o in ipairs(T.list) do
          if o ~= c and not o.offline and not o.addonOff and (channel ~= "GUILD" or o.guild) then
            o.queue = o.queue or {}
            table.insert(o.queue, { prefix, msg, channel, c.name })
          end
        end
      end
      return 0
    end,
  }
  -- Trade API
  env.InitiateTrade = function()
    assert(c.target, "no target to trade")
    trade = { a = c, b = c.target }
    c.fire("TRADE_SHOW") c.target.fire("TRADE_SHOW")
  end
  env.SetTradeMoney = function(m)
    c.tradeMoney = m
    c.fire("TRADE_MONEY_CHANGED")
    local o = trade and (trade.a == c and trade.b or trade.a)
    if o then o.fire("TRADE_MONEY_CHANGED") end
  end
  env.GetPlayerTradeMoney = function() return c.tradeMoney end
  env.GetTargetTradeMoney = function()
    local o = trade and (trade.a == c and trade.b or trade.a)
    return o and o.tradeMoney or 0
  end
  env.AcceptTrade = function() c.accepted = true end
  -- Mail API
  env.ClearSendMail = function() c.sendMoney = 0 end
  env.SetSendMailMoney = function(m) c.sendMoney = m return true end
  env.SendMail = function(to, subject, body)
    local r = T.clients[ns_full(to)]
    c.money = c.money - (c.sendMoney or 0) - 30
    r.mail[#r.mail + 1] = { sender = c.short, subject = subject, money = c.sendMoney or 0 }
    c.sendMoney = 0
    c.fire("PLAYER_MONEY")
    c.fire("MAIL_SEND_SUCCESS")
  end
  env.CheckInbox = function() end
  env.GetInboxNumItems = function() return #c.mail end
  env.GetInboxHeaderInfo = function(i)
    local m = c.mail[i]
    if m then return nil, nil, m.sender, m.subject, m.money, 0, 30, nil end
  end
  env.TakeInboxMoney = function(i)
    local m = c.mail[i]
    if not m or m.money <= 0 then return end
    T.after(0.2, function()
      c.money = c.money + m.money
      m.money = 0
      if m.subject:find("Bilgewater") then table.remove(c.mail, i) end
      c.fire("PLAYER_MONEY")
      c.fire("MAIL_INBOX_UPDATE")
    end)
  end

  c.ns = {}
  for _, file in ipairs(FILES) do
    local chunk = assert(loadfile(ROOT .. file, "t", env))
    chunk("BilgewaterCasino", c.ns)
  end
  -- Real Ed25519 is slow under fengari (about 0.4 s a spin for both sides), so
  -- tests get a stand-in with the same interface unless T.realCrypto is set.
  -- test_ed25519.js checks the real thing; test_signatures.lua runs it end to end.
  if not T.realCrypto then
    local real, sha = c.ns.Ed25519, c.ns.sha256
    local function h(s) return real.FromHex(sha(s)) end
    c.ns.Ed25519 = setmetatable({
      KeyFromSeed = function(seed) return { pk = h("pk" .. seed) } end,
      Sign = function(key, m) return h("s1" .. key.pk .. m) .. h("s2" .. key.pk .. m) end,
      Verify = function(pk, m, sig) return #pk == 32 and sig == h("s1" .. pk .. m) .. h("s2" .. pk .. m) end,
    }, { __index = real })
  end
  -- The message gate (Core.lua ns.Admit) refills table partners' allowance with time, but
  -- most suites play hundreds of spins inside one pump with the clock stopped, which no
  -- real table can do. They get an unlimited table allowance; test_gate.lua sets
  -- T.realGateLimits and checks the real numbers with the clock running.
  if not T.realGateLimits and c.ns.Gate then c.ns.Gate.TIERS.table = { rate = 40, burst = 1e9 } end
  c.fire = function(event, ...)
    for _, f in ipairs(c.frames) do
      if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
    if event == "CHAT_MSG_SYSTEM" then
      local hidden = false
      for _, fn in ipairs(c.chatFilters[event] or {}) do
        if fn(nil, event, ...) then hidden = true break end
      end
      if not hidden then c.chat[#c.chat + 1] = (...) end
    end
  end
  c.fire("ADDON_LOADED", "BilgewaterCasino")
  -- ns.db: the saved data as this character sees it (house, seat and claims are per character)
  c.db = function() return c.ns.db end
  c.session = function() return c.ns.db.session end
  c.house = function() return c.ns.db.house end
  c.acct = function(other) return c.ns.db.house.accounts[other.name] end
  return c
end

function ns_full(n) return n:find("-", 1, true) and n or (n .. "-Realm") end

function T.after(sec, fn) T.timers[#T.timers + 1] = { at = T.now + sec, fn = fn } end
function T.later(c, event, ...)
  local args = { ... }
  T.after(0.05, function() c.fire(event, tunpack(args)) end)
end

-- Deliver one queued message to c (returns false if none).
function T.deliverOne(c)
  local m = c.queue and table.remove(c.queue, 1)
  if not m then return false end
  c.fire("CHAT_MSG_ADDON", m[1], m[2], m[3], m[4])
  return true
end

function T.pump()
  local moved = true
  while moved do
    moved = false
    for _, c in ipairs(T.list) do
      while T.deliverOne(c) do moved = true end
    end
  end
end

local FRAME_DT = 0.1
local function tickFrames(dt)
  for _, c in ipairs(T.list) do
    for _, f in ipairs(c.updaters or {}) do
      local fn = f.scripts.OnUpdate
      if fn then fn(f, dt) end
    end
  end
end

-- Advance time: C_Timer callbacks plus OnUpdate frames (the FX driver).
function T.run(seconds, noFrames)
  local stop = T.now + seconds
  while T.now < stop do
    local frameEnd = math.min(stop, T.now + FRAME_DT)
    while true do
      table.sort(T.timers, function(a, b) return a.at < b.at end)
      local t = T.timers[1]
      if not t or t.at > frameEnd then break end
      table.remove(T.timers, 1)
      T.now = math.max(T.now, t.at)
      t.fn()
      T.pump()
    end
    T.now = frameEnd
    if not noFrames then tickFrames(FRAME_DT) end
    T.pump()
  end
end

function T.trade(a, b)
  a.target, b.target = b, a
end

function T.completeTrade()
  assert(trade, "no trade open")
  T.pump() -- the offer and its acceptance cross before anyone clicks Accept
  -- the agreed gold goes in a moment after it is accepted (Session.lua FillTrade): a
  -- person takes longer than that to check it and click Trade
  T.run(0.3, true)
  T.pump()
  local a, b = trade.a, trade.b
  a.fire("TRADE_ACCEPT_UPDATE", 1, 1) b.fire("TRADE_ACCEPT_UPDATE", 1, 1)
  a.money = a.money - a.tradeMoney + b.tradeMoney
  b.money = b.money - b.tradeMoney + a.tradeMoney
  a.fire("TRADE_CLOSED") b.fire("TRADE_CLOSED")
  a.fire("UI_INFO_MESSAGE", 0, "Trade complete.") b.fire("UI_INFO_MESSAGE", 0, "Trade complete.")
  a.tradeMoney, b.tradeMoney, trade = 0, 0, nil
  a.fire("PLAYER_MONEY") b.fire("PLAYER_MONEY")
  T.pump()
end
function T.tradeOpen() return trade ~= nil end
function T.closeTrade() trade = nil end

-- What the addon's time() returns right now (the harness clock). Suites use it instead of os.time().
function T.time() return T.epoch + math.floor(T.now) end

function T.check(cond, msg) assert(cond, msg) print("  ok  " .. msg) end

return T
