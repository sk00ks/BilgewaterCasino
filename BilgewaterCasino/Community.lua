-- Bilgewater Net, the people layer: who's online (presence), net chat with a slow
-- mode, the member list, the communities directory, finding other addon users
-- without communities, linked alts, and the owner's archive.
--
-- Record kinds (all signed by their origin, spread by Net.lua):
--   here    level~class~house~communities~world   presence, renewed every 10 minutes (world:
--                                                 "A/Realm" or "H/Realm", ns.MyWorld; older builds
--                                                 send four fields and ignore a fifth)
--   chat    text                                  one line of net chat (slow mode)
--   club    name~ticket~members[,name~ticket~members...]
--                                                 the join codes of the Bilgewater communities
--                                                 the origin may invite to (one entry is the
--                                                 old single-community form)
--   alts    name:pk:sig,name:pk:sig,...           other characters of the same player; each
--                                                 alt signs "BILGEWATER-ALT|<origin>|<alt>"
-- Wire (besides NR records):
--   NP     "is anyone here on Bilgewater Net?" (whisper, guild or group)
--   NPR    "yes" (whisper)
--
-- Communities: Blizzard lets an addon read the member lists of communities you're
-- in, but not create one or post in one. So a community named "Bilgewater..." is a
-- directory only: its online members become peers. Leaders are prompted to make the
-- next one when it fills; invites go out as clickable links.
local ADDON, ns = ...
local tonumber = ns.WireNumber -- strict: no "nan", "inf", hex or exponents off the wire (Core.lua)
local F, N = ns.Fair, ns.Net
local C = {}
ns.Community = C

C.HERE_TTL, C.HERE_EVERY = 1200, 600   -- presence lasts 20 minutes, renewed every 10
C.CHAT_GAP = 10                        -- slow mode: one line every 10 seconds per character
C.CHAT_MAX = 160                       -- characters a signed line (what every client accepts)
C.CHAT_LONG = 480                      -- characters a message: longer ones go out as up to 3 lines
C.CHAT_KEEP = 200                      -- lines kept
C.CHAT_TTL = 1800                      -- a line is handed to latecomers for 30 minutes
C.CLUB_CAP = 1000                      -- members a community can hold
C.CLUB_FULL = 0.9                      -- the leader is asked to make the next one from here
C.CLUB_TTL, C.CLUB_EVERY = 2 * 86400, 6 * 3600
C.SCAN_EVERY = 120                     -- seconds between community member scans
C.PING_EVERY = 600                     -- guild/group "anyone here?" pings
C.MAX_FRIEND_PINGS = 30
C.MAX_ALTS = 6
C.BEACON_TAG = "[Bilgewater Net]"
C.ARCHIVE_MAX = 5000

C.online = {}   -- name -> { level, class, house, clubs = { [name] = true }, exp }
C.clubs = {}    -- community name -> { ticket, count, by, exp } heard over the net
C.CLUB_ENTRIES = 6                     -- communities one club record may carry
C.alts = {}     -- name -> { alt names } proved by the alts' own signatures
C.mine = {}     -- our own Bilgewater communities: { id, name, count, online = {names}, leader }

local function clean(s, max)
  s = tostring(s or ""):gsub("[|~\r\n%c]", ""):gsub("^%s+", ""):gsub("%s+$", "")
  if max and #s > max then s = s:sub(1, max) end
  return s
end
local function cleanClub(s) return (clean(s, 48):gsub("[,:]", "")) end
C.Clean = clean
C.ClubKey = cleanClub

local function db()
  ns.db.net = ns.db.net or {}
  local d = ns.db.net
  d.chat = d.chat or {}
  d.chatSeq = d.chatSeq or {}
  d.muted = d.muted or {}
  d.clubWorld = d.clubWorld or {} -- community name -> the world it's in (see ns.MyWorld)
  return d
end

---------------------------------------------------------------------------
-- Presence and the member list
---------------------------------------------------------------------------

function C.MyClubNames()
  local names = {}
  for _, c in ipairs(C.mine) do names[#names + 1] = cleanClub(c.name) end
  return names
end

-- Our communities as "name:members:canInvite" (so everyone learns every community's size,
-- and who online can invite to it).
function C.MyClubEntries()
  local out = {}
  for _, c in ipairs(C.mine) do
    out[#out + 1] = table.concat({ cleanClub(c.name), math.floor(c.count or 0), c.canInvite and 1 or 0 }, ":")
  end
  return out
end

function C.AnnounceHere()
  if not N or not F.CanSign() then return end
  local H = ns.db.house
  local open = H and H.open and ns.db.allowHosting and 1 or 0
  -- (UnitClass gives the class name first, then the token: keep the token, issue #15)
  local class = UnitClass and select(2, UnitClass("player")) or nil
  local body = table.concat({ UnitLevel and UnitLevel("player") or 0, class or "", open, table.concat(C.MyClubEntries(), ","), ns.MyWorld() }, "~")
  return N.Publish("here", body, C.HERE_TTL)
end

N.kinds.here = function(r)
  if r.origin == ns.Me() then return end
  if r.body == "off" then
    C.online[r.origin] = nil
  else
    local level, class, house, clubs, world = strsplit("~", r.body)
    local set, info = {}, {}
    for item in (clubs or ""):gmatch("[^,]+") do
      local name, count, inv = item:match("^([^:]+):?(%d*):?(%d*)$")
      if name then
        set[name] = true
        info[name] = { count = tonumber(count), inv = inv == "1" }
      end
    end
    C.online[r.origin] = { level = tonumber(level) or 0, class = class or "", house = house == "1", clubs = set,
      clubInfo = info, seq = r.seq, exp = r.exp, world = world ~= "" and world or nil }
  end
  ns.Fire("NET_PEOPLE")
end

-- Everyone heard from recently, newest first.
function C.Members()
  local list, t = {}, time()
  for name, p in pairs(C.online) do
    if p.exp > t then list[#list + 1] = { name = name, p = p } else C.online[name] = nil end
  end
  table.sort(list, function(a, b)
    if a.p.house ~= b.p.house then return a.p.house end
    return a.name < b.name
  end)
  return list
end

function C.Level(name)
  local p = C.online[name]
  return p and p.exp > time() and p.level or nil
end

---------------------------------------------------------------------------
-- Net chat
---------------------------------------------------------------------------

local lastSaid = -math.huge
local pending = {}   -- the rest of a long message, one part every CHAT_GAP

-- Seconds until we may speak again (slow mode), counting parts still to go out.
function C.ChatWait()
  local w = math.max(0, math.ceil(C.CHAT_GAP - (GetTime() - lastSaid)))
  if #pending > 0 then w = w + #pending * (C.CHAT_GAP + 1) end
  return w
end

-- Splits a message into parts of at most CHAT_MAX characters, at spaces where it can.
function C.SplitChat(msg)
  local parts = {}
  while #msg > C.CHAT_MAX do
    local cut = C.CHAT_MAX
    local sp = msg:sub(1, C.CHAT_MAX + 1):match("^.*() ")
    if sp and sp > C.CHAT_MAX / 2 then cut = sp - 1
    else
      -- no space: don't cut a UTF-8 letter in half
      while cut > 1 and msg:byte(cut + 1) and msg:byte(cut + 1) >= 128 and msg:byte(cut + 1) < 192 do cut = cut - 1 end
    end
    parts[#parts + 1] = msg:sub(1, cut):gsub("%s+$", "")
    msg = msg:sub(cut + 1):gsub("^%s+", "")
  end
  if msg ~= "" then parts[#parts + 1] = msg end
  return parts
end

local function sendNext()
  local part = table.remove(pending, 1)
  if not part then return end
  lastSaid = GetTime()
  N.Publish("chat", part, C.CHAT_TTL)
  -- one more second than slow mode, so the others' clocks never see two parts too close
  if #pending > 0 then C_Timer.After(C.CHAT_GAP + 1, sendNext) end
end

-- A message up to CHAT_LONG characters. Each signed line still holds at most CHAT_MAX
-- (what every v0.18.7 client accepts), so a long message goes out as parts, one per
-- slow-mode gap. Returns ok, or false and why; the second value is the number of parts.
function C.Say(msg)
  msg = clean(msg, C.CHAT_LONG)
  if msg == "" then return false, "nothing to say" end
  if not F.CanSign() then return false, "net chat needs your signing key (restart the game once after installing)" end
  if #pending > 0 then return false, ("still sending your last message: wait %d s"):format(C.ChatWait()) end
  local wait = C.ChatWait()
  if wait > 0 then return false, ("slow mode: wait %d s"):format(wait) end
  pending = C.SplitChat(msg)
  local n = #pending
  sendNext()
  return true, n
end

-- Slow mode holds for everyone: lines closer together than CHAT_GAP are dropped and not passed on.
N.gate.chat = function(r)
  if #r.body > C.CHAT_MAX or r.body == "" then return false end
  if r.origin == ns.Me() then return true end
  local last = db().chatSeq[r.origin]
  if last and r.seq - last < C.CHAT_GAP then return false end
end

N.kinds.chat = function(r)
  local d = db()
  d.chatSeq[r.origin] = r.seq
  local line = { from = r.origin, text = r.body, t = r.seq }
  -- keep the log in time order (catch-up can deliver older lines late)
  local i = #d.chat
  while i > 0 and d.chat[i].t > line.t do i = i - 1 end
  if d.chat[i] and d.chat[i].t == line.t and d.chat[i].from == line.from then return end
  table.insert(d.chat, i + 1, line)
  while #d.chat > C.CHAT_KEEP do table.remove(d.chat, 1) end
  -- our own lines too, so the chat window shows the whole conversation
  if not d.muted[r.origin] and ns.db.netChatPrint ~= false and DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage(("|cffe0b75a[Bilgewater Net]|r |cffffd100%s|r: %s"):format(ns.ShortName(r.origin), r.body))
  end
  ns.Fire("NET_CHAT", line)
end

function C.Chat()
  local out = {}
  local d = db()
  for _, l in ipairs(d.chat) do if not d.muted[l.from] then out[#out + 1] = l end end
  return out
end

function C.Mute(name, on)
  if not name or name == "" then return end
  name = ns.FullName(name:sub(1, 1):upper() .. name:sub(2))
  db().muted[name] = on and true or nil
  ns.Print("%s %s on net chat.", ns.ShortName(name), on and "is muted" or "is no longer muted")
  ns.Fire("NET_CHAT")
end

---------------------------------------------------------------------------
-- Communities directory
---------------------------------------------------------------------------

local function isNetClub(info)
  if not info or type(info.name) ~= "string" then return false end
  if Enum and Enum.ClubType and info.clubType == Enum.ClubType.Guild then return false end
  return info.name:lower():find("^bilgewater") ~= nil
end

local function onlinePresence(p)
  local E = Enum and Enum.ClubMemberPresence
  if not E then return p == 1 or p == 4 or p == 5 end
  return p == E.Online or p == E.Away or p == E.Busy
end

local function isLeader(role)
  local R = Enum and Enum.ClubRoleIdentifier
  if not R then return role == 1 or role == 2 end
  return role == R.Owner or role == R.Leader
end

C.tickets = {}   -- our communities' invite codes (leaders only)
local warnedFull = {}

-- Read our Bilgewater communities and their online members (no clicks needed).
function C.Scan()
  local mine = {}
  if C_Club and C_Club.GetSubscribedClubs then
    local ok, list = pcall(C_Club.GetSubscribedClubs)
    for _, info in ipairs(ok and list or {}) do
      if isNetClub(info) then
        local c = { id = info.clubId, name = info.name, count = info.memberCount or 0, online = {} }
        local okm, ids = pcall(C_Club.GetClubMembers, info.clubId)
        for _, mid in ipairs(okm and ids or {}) do
          local okI, m = pcall(C_Club.GetMemberInfo, info.clubId, mid)
          if okI and m then
            if m.isSelf then
              c.leader = isLeader(m.role)
            elseif m.name and onlinePresence(m.presence) then
              local full = ns.FullName(m.name)
              c.online[#c.online + 1] = full
              N.AddPeer(full, "club")
            end
          end
        end
        if (info.memberCount or 0) == 0 and okm and ids then c.count = #ids end
        -- may we invite? (the community's own setting; leaders always can)
        c.canInvite = c.leader or false
        if C_Club.GetClubPrivileges then
          local okP, pr = pcall(C_Club.GetClubPrivileges, info.clubId)
          if okP and type(pr) == "table" and pr.canSendInvitation ~= nil then c.canInvite = pr.canSendInvitation and true or false end
        end
        mine[#mine + 1] = c
        if c.canInvite and C_Club.RequestTickets and not C.tickets[c.name] then pcall(C_Club.RequestTickets, c.id) end
      end
    end
  end
  C.mine = mine
  local w = db().clubWorld
  for _, c in ipairs(mine) do
    -- we're in it, so it's in our world: the surest tag there is
    w[cleanClub(c.name)] = ns.MyWorld()
    C.NoteNew(cleanClub(c.name), C.tickets[c.name], true)
  end
  C.CheckFull()
  ns.Fire("NET_PEOPLE")
  return mine
end

function C.NextClubName()
  local top = 1
  for _, c in ipairs(C.mine) do
    local n = tonumber(c.name:match("(%d+)%s*$")) or 1
    top = math.max(top, n)
  end
  for name in pairs(C.clubs) do
    local n = tonumber(name:match("(%d+)%s*$")) or 1
    top = math.max(top, n)
  end
  return "Bilgewater Net " .. (top + 1)
end

-- A community near its cap: its leader is asked to make the next one (once a day).
function C.CheckFull()
  for _, c in ipairs(C.mine) do
    if c.leader and c.count >= C.CLUB_CAP * C.CLUB_FULL and (not warnedFull[c.name] or time() - warnedFull[c.name] > 86400) then
      warnedFull[c.name] = time()
      ns.Print("|cffffd040%s has %d of %d members.|r You lead it: please make the next one, named |cffffd100%s|r " ..
        "(Communities window, + at the bottom, Create), then make it an invite link that never expires. Bilgewater Net finds " ..
        "it by its name and puts it on everyone's communities list with its join code.", c.name, c.count, C.CLUB_CAP, C.NextClubName())
    end
  end
end

-- Invite codes come from Blizzard's own ticket list (anyone who may invite), or
-- /bilgewater invite <code>. An addon can read a community's invite links but not make one:
-- C_Club.CreateTicket is protected (only Blizzard's own Communities window may call it).
-- The best link wins: never expires and unlimited, then never expires, then unlimited,
-- then the one that lasts longest; expired and used-up ones are skipped.
local noCodeTold, emptyReplies = {}, {}
C.ticketSeen = {}   -- community name -> what the last ticket list held, for /bilgewater invite
local function serverNow() return (GetServerTime and GetServerTime()) or time() end

function C.PickTicket(list)
  local best, bestScore
  local now = serverNow()
  for _, t in ipairs(type(list) == "table" and list or {}) do
    local code = type(t) == "table" and (t.ticketId or t.ticketID)
    local allowed, used = tonumber(t.allowedRedeemCount) or 0, tonumber(t.currentRedeemCount) or 0
    local expires = tonumber(t.expirationTime) or 0          -- microseconds; 0 = never
    local left = expires == 0 and math.huge or (expires / 1000000 - now)
    if type(code) == "string" and code:find("^[%w]+$") and #code <= 40 and (allowed == 0 or used < allowed) and left > 60 then
      local score = (expires == 0 and 4 or 0) + (allowed == 0 and 2 or 0)
      if not best or score > bestScore or (score == bestScore and left > best.left) then
        best, bestScore = { code = code, left = left, open = allowed == 0, never = expires == 0 }, score
      end
    end
  end
  return best
end

local function clubById(clubId)
  for _, c in ipairs(C.mine) do
    if c.id == clubId or tostring(c.id) == tostring(clubId) then return c end
  end
end

function C.TakeTicket(c, best, loud)
  local had = C.tickets[c.name]
  C.tickets[c.name] = best.code
  emptyReplies[c.name] = nil
  if had ~= best.code and (loud or C.ready) then
    ns.Print("Bilgewater Net: found the invite link for |cffffd100%s|r (join code |cffffd100%s|r%s) and is sharing it with everyone.",
      c.name, best.code, best.never and best.open and "" or ", |cffffd040it expires or runs out: a never-expiring, unlimited one is better|r")
  end
  C.AnnounceClubs()
end

local function noteTickets(clubId)
  if not (C_Club and C_Club.GetTickets) then return end
  local c = clubById(clubId)
  if not c then return end
  local ok, list = pcall(C_Club.GetTickets, c.id)
  if not ok or type(list) ~= "table" then list = {} end
  local best = C.PickTicket(list)
  C.ticketSeen[c.name] = { n = #list, best = best and best.code, at = time() }
  if best then return C.TakeTicket(c, best) end
  -- The first answer after login can come back empty before the client has loaded the
  -- community's links, so only say there's none after two empty answers.
  emptyReplies[c.name] = (emptyReplies[c.name] or 0) + 1
  if c.leader and not C.tickets[c.name] and emptyReplies[c.name] >= 2
    and (not noCodeTold[c.name] or time() - noCodeTold[c.name] > 86400) then
    noCodeTold[c.name] = time()
    ns.Print("|cffffd040Bilgewater Net can't see an invite link for %s.|r Addons can't make one, so please make it yourself: " ..
      "Communities window, Invite Members, Expires After: Never, Number of Uses: Unlimited, Generate New Link. The addon " ..
      "picks it up by itself. (Already made one? Type /bilgewater invite to see what the addon sees.)", c.name)
  end
end

-- A link just made in the Communities window: its details come with the event.
local function ticketCreated(clubId, info)
  local c = clubById(clubId)
  if not c then return end
  local best = C.PickTicket({ info })
  if best then C.TakeTicket(c, best, true) end
  if C_Club and C_Club.RequestTickets then pcall(C_Club.RequestTickets, c.id) end
end
C.TicketCreated = ticketCreated

-- /bilgewater invite with no code: what the addon sees of each community's links.
function C.InviteStatus()
  if #C.mine == 0 then return ns.Print("You're in no Bilgewater community.") end
  for _, c in ipairs(C.mine) do
    local seen = C.ticketSeen[c.name]
    ns.Print("%s: %s; %s%s", c.name, c.canInvite and "you may invite" or "you can't invite (so its links aren't readable)",
      C.tickets[c.name] and ("sharing join code |cffffd100" .. C.tickets[c.name] .. "|r") or "no join code yet",
      seen and (", last link list had %d link%s"):format(seen.n, seen.n == 1 and "" or "s") or ", no link list read yet")
    if c.canInvite and C_Club and C_Club.RequestTickets then pcall(C_Club.RequestTickets, c.id) end
  end
end

function C.SetInvite(code)
  if tostring(code or ""):find("^%s*$") then return C.InviteStatus() end
  code = tostring(code or ""):match("clubTicket:([%w]+)") or tostring(code or ""):match("/invite/([%w]+)")
    or tostring(code or ""):match("([%w]+)%s*$")
  local led
  for _, c in ipairs(C.mine) do if c.leader then led = c end end
  if not led then for _, c in ipairs(C.mine) do if c.canInvite then led = c end end end
  if not led then return ns.Print("You can't invite to a Bilgewater community, so there's no invite to share.") end
  if not code or #code < 4 then return ns.Print("Usage: /bilgewater invite <invite code or link from the Communities window>") end
  C.tickets[led.name] = code
  C.AnnounceClubs()
  ns.Print("Bilgewater Net now hands out the invite to %s.", led.name)
end

-- One record carries the join code of every Bilgewater community we may invite to (a
-- leader who makes the next one keeps both on the net). Sent only when it changes, or
-- every CLUB_EVERY to keep it alive.
local lastClubBody
function C.ClubBody()
  local out = {}
  for _, c in ipairs(C.mine) do
    local code = c.canInvite and C.tickets[c.name]
    if code and #out < C.CLUB_ENTRIES then out[#out + 1] = table.concat({ cleanClub(c.name), code, math.floor(c.count or 0) }, "~") end
  end
  return #out > 0 and table.concat(out, ",") or nil
end

function C.AnnounceClubs(force)
  local body = C.ClubBody()
  if not body or (body == lastClubBody and not force) then return end
  lastClubBody = body
  N.Publish("club", body, C.CLUB_TTL)
end

-- The entries of a club record, or nil if any of them is malformed.
local function clubEntries(body)
  local out = {}
  for item in (body or ""):gmatch("[^,]+") do
    local name, code, count = item:match("^([^~]+)~([%w]+)~(%d+)$")
    if not name or #code > 40 then return nil end
    name = cleanClub(name)
    if name == "" or not name:lower():find("^bilgewater") then return nil end
    out[#out + 1] = { name = name, code = code, count = tonumber(count) or 0 }
  end
  if #out == 0 or #out > C.CLUB_ENTRIES then return nil end
  return out
end

-- A community seen for the first time (heard over the net, or one we just joined or made):
-- it goes on the list straight away, and once the net is up we say so in chat.
function C.NoteNew(name, code, mine)
  local d = db()
  d.clubsSeen = d.clubsSeen or {}
  if d.clubsSeen[name] then return end
  if not mine and not C.Joinable(name) then return end
  d.clubsSeen[name] = time()
  if not C.ready then return end
  local link = code and ("|cffffd100|HclubTicket:%s|h[Join: %s]|h|r"):format(code, name)
  if mine then
    ns.Print("Bilgewater Net: |cffffd100%s|r is on the communities list%s", name,
      code and (", join code |cffffd100" .. code .. "|r.") or ". Once it has an invite link, everyone gets its join code.")
  else
    ns.Print("Bilgewater Net: a new community, |cffffd100%s|r, join code |cffffd100%s|r%s", name, code or "?", link and (": " .. link) or ".")
  end
end

N.kinds.club = function(r)
  local list = clubEntries(r.body)
  if not list then return end
  local keep = {}
  for _, e in ipairs(list) do
    keep[e.name] = true
    local was = C.clubs[e.name]
    -- another inviter's code for the same community stays unless this one is newer
    if not was or was.by == r.origin or (was.seq or 0) <= r.seq then
      C.clubs[e.name] = { ticket = e.code, count = e.count, by = r.origin, exp = r.exp, seq = r.seq }
    end
    -- which world it's in: the inviter's own word, else where we heard it live
    -- (saved records replayed at login could come from another character's world)
    local o = C.online[r.origin]
    local w = db().clubWorld
    if o and o.exp > time() and o.world then w[e.name] = o.world
    elseif not w[e.name] and not C.restoring then w[e.name] = ns.MyWorld() end
    C.NoteNew(e.name, e.code, false)
  end
  -- a community this inviter no longer lists (they left it, or its code went) is dropped from their record
  for name, c in pairs(C.clubs) do
    if c.by == r.origin and not keep[name] then C.clubs[name] = nil end
  end
  if C.ready and not C.welcomed then C_Timer.After(3, C.Welcome) end
  ns.Fire("NET_PEOPLE")
end
N.gate.club = function(r) return clubEntries(r.body) ~= nil end

-- Club records last two days and are kept in saved data: put them back on the list at login.
function C.RestoreClubs()
  local t = time()
  C.restoring = true
  for _, r in pairs((N.DB().records) or {}) do
    if r.kind == "club" and r.exp > t then pcall(N.kinds.club, r) end
  end
  C.restoring = false
end

-- Can this character join the community? No if we know it's on another faction or realm.
function C.Joinable(name)
  return ns.SameWorld(db().clubWorld[name])
end

-- A community's join code: heard over the net, or our own.
function C.JoinCode(name)
  local c = C.clubs[name]
  if c and c.exp > time() then return c.ticket end
  for _, m in ipairs(C.mine) do if cleanClub(m.name) == name and C.tickets[m.name] then return C.tickets[m.name] end end
end

function C.InviteLink(name)
  local code = C.JoinCode(name)
  if not code then return nil end
  return ("|cffffd100|HclubTicket:%s|h[Join: %s]|h|r"):format(code, name)
end

-- A clickable invite in our own chat, to shift-click into a message for others.
function C.ShareLink(name)
  local link = C.InviteLink(name)
  if not link then return ns.Print("No join code for %s yet.", name) end
  ns.Print("Invite to %s (shift-click it into a message to share it): %s", name, link)
end

-- Join from a click. Redeeming an invite (C_Club.RedeemTicket) is protected: called from
-- addon code WoW blocks it and shows its "blocked from an action" dialog. So we never
-- call it. We put Blizzard's own clickable invite in the chat (clicking it opens WoW's
-- join window, from the player's own click) and show the code in a box to copy.
function C.Join(name)
  local link = C.InviteLink(name)
  if not link then return ns.Print("No invite for %s yet. Ask one of its members.", name) end
  local code = link:match("clubTicket:([%w]+)")
  ns.Print("To join %s, click this invite: %s", name, link)
  if StaticPopup_Show and StaticPopupDialogs and StaticPopupDialogs.BILGEWATERCASINO_NET_JOINCODE then
    StaticPopup_Show("BILGEWATERCASINO_NET_JOINCODE", name, nil, { name = name, code = code })
  end
  return code
end

if StaticPopupDialogs then
  local function editOf(self) return self.editBox or self.EditBox or (self.GetEditBox and self:GetEditBox()) end
  StaticPopupDialogs.BILGEWATERCASINO_NET_JOINCODE = {
    text = "Join |cffffd100%s|r\n\nClick the |cffffd100[Join: ...]|r invite now in your chat window: WoW opens its own " ..
      "join window, then click Accept there.\n\nOr copy this code (Ctrl+C) to share it or paste it into a message:",
    button1 = "Close",
    hasEditBox = true, editBoxWidth = 200,
    OnShow = function(self, data)
      local eb = editOf(self)
      if eb and data then eb:SetText(data.code or "") eb:HighlightText() eb:SetFocus() end
    end,
    EditBoxOnEnterPressed = function(self) self:GetParent():Hide() end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
  }
end

-- What to suggest: a home community if we have none; a second one as a bridge if
-- nobody online links ours to another Bilgewater community.
function C.Suggestion()
  local mine = {}
  for _, c in ipairs(C.mine) do mine[cleanClub(c.name)] = true end
  local t = time()
  local known = {}
  for name, c in pairs(C.clubs) do
    if c.exp > t and not mine[name] and c.count < C.CLUB_CAP and C.Joinable(name) then known[#known + 1] = { name = name, c = c } end
  end
  if #known == 0 then return nil end
  table.sort(known, function(a, b) return a.c.count < b.c.count end)
  if not next(mine) then
    table.sort(known, function(a, b) return a.c.count > b.c.count end)
    return { kind = "home", name = known[1].name }
  end
  local count = 0
  for _ in pairs(mine) do count = count + 1 end
  if count > 1 then return nil end
  local home = next(mine)
  for _, k in ipairs(known) do
    local linked = false
    for _, p in pairs(C.online) do
      if p.exp > t and p.clubs[home] and p.clubs[k.name] then linked = true break end
    end
    if not linked then return { kind = "bridge", name = k.name, home = home } end
  end
end

---------------------------------------------------------------------------
-- The directory: every Bilgewater community we know of, its size, and its relays
---------------------------------------------------------------------------
-- A community stays useful while addon users in it are online (they pass records on),
-- someone online can invite newcomers, and someone online is also in another Bilgewater
-- community (that links them into one net). Nobody can be kept online around the clock
-- (a relay character left running would be a bot), so the addon nudges players online
-- into the gaps instead: bridge prompts, and leaders asked to let members invite.

local function clubNum(name) return tonumber(name:match("(%d+)%s*$")) or 0 end

function C.Directory()
  local t, dir = time(), {}
  local function entry(name)
    local e = dir[name]
    if not e then
      e = { name = name, count = 0, countAt = -1, online = 0, inviters = 0, bridges = 0 }
      dir[name] = e
    end
    return e
  end
  for _, c in ipairs(C.mine) do
    local e = entry(cleanClub(c.name))
    e.count, e.countAt, e.mine = c.count or 0, math.huge, true
    e.online = e.online + 1
    if c.canInvite then e.inviters = e.inviters + 1 end
    if #C.mine > 1 then e.bridges = e.bridges + 1 end
  end
  C.otherWorld = 0
  local hidden = {}
  for name, c in pairs(C.clubs) do
    if c.exp > t and not C.Joinable(name) then
      if not hidden[name] then hidden[name] = true C.otherWorld = C.otherWorld + 1 end
    elseif c.exp > t then
      local e = entry(name)
      e.ticket = c.ticket
      if e.countAt < 0 then e.count, e.countAt = c.count or 0, 0 end
    end
  end
  for _, p in pairs(C.online) do
    if p.exp > t and ns.SameWorld(p.world) then
      local n = 0
      for _ in pairs(p.clubs) do n = n + 1 end
      for name in pairs(p.clubs) do
        local e = entry(name)
        e.online = e.online + 1
        local i = p.clubInfo and p.clubInfo[name]
        if i and i.inv then e.inviters = e.inviters + 1 end
        if i and i.count and (p.seq or 0) > e.countAt then e.count, e.countAt = i.count, p.seq or 0 end
        if n > 1 then e.bridges = e.bridges + 1 end
      end
    end
  end
  local list = {}
  for _, e in pairs(dir) do
    e.ticket = C.JoinCode(e.name)
    list[#list + 1] = e
  end
  table.sort(list, function(a, b)
    if clubNum(a.name) ~= clubNum(b.name) then return clubNum(a.name) < clubNum(b.name) end
    return a.name < b.name
  end)
  return list
end

-- One community's relay health: text and "ok" / "warn" / "bad".
function C.Health(e, total)
  if e.online == 0 then return "nobody on the net right now", "bad" end
  if e.inviters == 0 then return "nobody online can invite", "warn" end
  if (total or 1) > 1 and e.bridges == 0 then return "not linked to the other communities", "warn" end
  if e.online == 1 then return "one player on the net", "warn" end
  return "healthy", "ok"
end

local HEALTH_COL = { ok = "70d070", warn = "ffd040", bad = "ff6040" }

-- One line per community, for the page's tooltip and /bilgewater communities.
function C.DirectoryLines()
  local list, out = C.Directory(), {}
  for _, e in ipairs(list) do
    local text, level = C.Health(e, #list)
    out[#out + 1] = ("%s%s: %d of %d members, %d on the net, %d can invite, %d linking, %s  |cff%s%s|r"):format(
      e.mine and "|cffffd100" or "", e.name .. (e.mine and "|r" or ""), e.count, C.CLUB_CAP, e.online, e.inviters, e.bridges,
      e.ticket and ("join code " .. e.ticket) or "no join code yet", HEALTH_COL[level], text)
  end
  return out, list
end

-- Nudges for the gaps (at most once a day each).
local nudged = {}
local function nudgeOnce(key, ...)
  if nudged[key] and time() - nudged[key] < 86400 then return end
  nudged[key] = time()
  ns.Print(...)
end

function C.Relays()
  local list = C.Directory()
  local byName = {}
  for _, e in ipairs(list) do byName[e.name] = e end
  for _, c in ipairs(C.mine) do
    local e = byName[cleanClub(c.name)]
    -- a leader is the only inviter while other members are online: members can't invite
    if c.leader and e and e.online >= 2 and e.inviters <= 1 then
      nudgeOnce("members:" .. c.name, "|cffffd040%s: only leaders can invite.|r Let members invite too (Communities window, the " ..
        "community's settings) so new players still get invites when you're offline.", c.name)
    end
  end
  local s = C.Suggestion()
  if s and s.kind == "bridge" then
    local link = C.InviteLink(s.name)
    nudgeOnce("bridge:" .. s.name, "Nobody online links %s to %s. Join it too and you'll connect them%s", s.home, s.name,
      link and (": " .. link) or ".")
  end
end

-- First load: a welcome popup offering a community to join (the biggest one with room).
C.welcomed = false
if StaticPopupDialogs then
  StaticPopupDialogs.BILGEWATERCASINO_NET_WELCOME = {
    text = "%s",
    button1 = "Join", button2 = "Not now",
    OnAccept = function(_, name) C.Join(name) end,
    OnCancel = function(_, _, reason) if reason == "clicked" then db().welcomeLater = time() end end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
  }
end

function C.Welcome()
  if C.welcomed or #C.mine > 0 or next(C.offered or {}) then return end
  local d = db()
  if d.welcomeLater and time() - d.welcomeLater < 7 * 86400 then return end
  local s = C.Suggestion()
  if not s or s.kind ~= "home" then return end
  local e
  for _, x in ipairs(C.Directory()) do if x.name == s.name then e = x end end
  C.welcomed = true
  StaticPopup_Show("BILGEWATERCASINO_NET_WELCOME", ("Welcome to |cffffd100Bilgewater Net|r!\n\nJoin |cffffd100%s|r (%d members, %d " ..
    "on the net now) so other addon players can find you: open houses, net chat and the debt board.\n\nYou can leave it " ..
    "any time from the Communities window."):format(s.name, e and e.count or 0, e and e.online or 0), nil, s.name)
end

local function suggest()
  C.Welcome()
  if #C.mine == 0 and not C.Suggestion() and not db().toldNoClub then
    db().toldNoClub = true
    ns.Print("Bilgewater Net: no Bilgewater community found yet. When a member's addon invites you, a Join popup shows up.")
  end
  C.Relays()
end

---------------------------------------------------------------------------
-- Auto-invite: anyone who may invite to a Bilgewater community brings in the addon
-- users heard on the net who are in none. The player only clicks Join.
---------------------------------------------------------------------------

C.INVITE_EVERY = 20          -- seconds between two invites from one client
C.INVITE_AGAIN = 7 * 86400   -- a player who doesn't join isn't asked again for a week
C.INVITE_CLICK = 5           -- invites one click sends when the client blocks automatic ones
C.inviteQueue = {}
C.offered = {}

local function invitedDb()
  local d = db()
  d.invited = d.invited or {}
  return d.invited
end

-- Our community with the most room that we may invite to.
function C.InviteClub()
  local best
  for _, c in ipairs(C.mine) do
    if c.canInvite and c.count < C.CLUB_CAP and (not best or c.count < best.count) then best = c end
  end
  return best
end

-- Addon users online who are in no Bilgewater community and weren't asked this week.
function C.InviteCandidates()
  local t, asked, out, inMine = time(), invitedDb(), {}, {}
  for _, c in ipairs(C.mine) do for _, n in ipairs(c.online) do inMine[n] = true end end
  for name, p in pairs(C.online) do
    if p.exp > t and not next(p.clubs) and not inMine[name] and t - (asked[name] or 0) > C.INVITE_AGAIN then
      out[#out + 1] = name
    end
  end
  table.sort(out)
  return out
end

local function inviteName(full)
  -- same realm (or a client without realm names): the plain name; otherwise Name-Realm
  local realm = full:match("%-(.+)$")
  local mine = (ns.Me() or ""):match("%-(.+)$")
  if not realm or realm == "" or realm == mine then return ns.ShortName(full) end
  return full
end

function C.SendInvite(club, who)
  invitedDb()[who] = time()
  C.lastInvite = { name = who, club = club.name }
  local ok = pcall(C_Club.SendCharacterInvitation, club.id, inviteName(who))
  if ok then C.invitesSent = (C.invitesSent or 0) + 1 end
  return ok
end

local function autoInviteOn() return ns.db.autoInvite ~= false and not db().inviteBlocked end

-- One invite every INVITE_EVERY seconds, automatically while the client allows it.
function C.InviteStep()
  if not (C_Club and C_Club.SendCharacterInvitation) then return end
  if InCombatLockdown and InCombatLockdown() then return end
  local club = C.InviteClub()
  if not club then C.inviteQueue = {} return end
  C.inviteQueue = C.InviteCandidates()
  if not autoInviteOn() then return end
  local who = C.inviteQueue[1]
  if who then
    table.remove(C.inviteQueue, 1)
    C.SendInvite(club, who)
  end
end

-- The INVITE button: used when WoW blocks invites that don't come from a click.
function C.InviteClick()
  local club = C.InviteClub()
  if not club then return ns.Print("You can't invite to any Bilgewater community.") end
  local list, sent = C.InviteCandidates(), 0
  for i = 1, math.min(#list, C.INVITE_CLICK) do
    if C.SendInvite(club, list[i]) then sent = sent + 1 end
  end
  C.inviteQueue = C.InviteCandidates()
  ns.Print("Invited %d player%s to %s.", sent, sent == 1 and "" or "s", club.name)
  ns.Fire("NET_PEOPLE")
end

-- WoW refused an invite that didn't come from a click: stop trying (no more error popups)
-- and hand over to the INVITE button.
function C.InviteBlocked()
  if db().inviteBlocked then return end
  db().inviteBlocked = true
  if C.lastInvite then invitedDb()[C.lastInvite.name] = nil end
  ns.Print("WoW only lets community invites come from a click here. Players waiting for an invite now show on the " ..
    "|cffffd100INVITE|r button of the Bilgewater Net page.")
  ns.Fire("NET_PEOPLE")
end

function C.SetAutoInvite(on)
  ns.db.autoInvite = on and true or false
  if on then db().inviteBlocked = nil end
  ns.Print(on and "Auto-invite is on: addon users in no Bilgewater community get an invite to yours (if you may invite)."
    or "Auto-invite is off. The INVITE button on the Bilgewater Net page still works.")
end

-- The invited player: our own Join / No thanks popup (Blizzard's notice is easy to miss).
if StaticPopupDialogs then
  StaticPopupDialogs.BILGEWATERCASINO_NET_INVITE = {
    text = "You're invited to |cffffd100%s|r, a Bilgewater Net community.\n\nIt lets other addon players find you " ..
      "(open houses, net chat, the debt board). You can leave it any time from the Communities window.",
    button1 = "Join", button2 = "No thanks",
    OnAccept = function(_, clubId)
      C.offered[clubId] = nil
      if C_Club and C_Club.AcceptInvitation then pcall(C_Club.AcceptInvitation, clubId) end
    end,
    OnCancel = function(_, clubId, reason)
      C.offered[clubId] = nil
      if reason == "clicked" and C_Club and C_Club.DeclineInvitation then pcall(C_Club.DeclineInvitation, clubId) end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
  }
end

function C.OfferInvites()
  if not (C_Club and C_Club.GetInvitationsForSelf) then return end
  local ok, list = pcall(C_Club.GetInvitationsForSelf)
  for _, inv in ipairs(ok and type(list) == "table" and list or {}) do
    local club = inv.club
    if club and isNetClub(club) and not C.offered[club.clubId] then
      C.offered[club.clubId] = true
      StaticPopup_Show("BILGEWATERCASINO_NET_INVITE", club.name, nil, club.clubId)
      return
    end
  end
end

---------------------------------------------------------------------------
-- Finding addon users without communities: guild, group, friends, /say
---------------------------------------------------------------------------

local pinged = {}

function C.Ping()
  if IsInGuild and IsInGuild() then ns.SendRaw("NP", "GUILD") end
  if IsInRaid and IsInRaid() then ns.SendRaw("NP", "RAID")
  elseif GetNumGroupMembers and GetNumGroupMembers() > 0 then ns.SendRaw("NP", "PARTY") end
end

function C.PingFriends()
  if not (C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex) then return end
  local sent = 0
  for i = 1, C_FriendList.GetNumFriends() or 0 do
    local ok, f = pcall(C_FriendList.GetFriendInfoByIndex, i)
    if ok and f and f.connected and f.name and sent < C.MAX_FRIEND_PINGS then
      local full = ns.FullName(f.name)
      if not pinged[full] then
        pinged[full] = GetTime()
        N.Out(full, "NP", true)
        sent = sent + 1
      end
    end
  end
end

ns.NetHandlers.NP = function(sender)
  -- (Net.Deliver already counted them as a peer)
  if pinged[sender] and GetTime() - pinged[sender] < 60 then return end
  pinged[sender] = GetTime()
  N.Out(sender, "NPR", true)
end
ns.NetHandlers.NPR = function() end

-- A line in /say for addon users nearby (needs a click: Blizzard only lets /say come from one).
function C.Beacon()
  if SendChatMessage then SendChatMessage(C.BEACON_TAG .. " Bilgewater Casino player here - addon users nearby will find me.", "SAY") end
end

---------------------------------------------------------------------------
-- Linked alts: one player's characters share a reputation, proved by each key
---------------------------------------------------------------------------

local function altText(main, alt) return "BILGEWATER-ALT|" .. main .. "|" .. alt end

-- Sign a link to every other character on this account (their keys live in the same saved data).
function C.AnnounceAlts()
  if not ns.db.altLink or not F.CanSign() then return end
  local E, me, list = ns.Ed25519, ns.Me(), {}
  for name, k in pairs(ns.db.keys or {}) do
    local seed = type(k) == "table" and F.SeedFor(name)
    if name ~= me and seed and F.ValidName(name) and #list < C.MAX_ALTS then
      local key = E.KeyFromSeed(E.FromHex(seed))
      list[#list + 1] = table.concat({ name, E.ToHex(key.pk), E.ToHex(E.Sign(key, altText(me, name))) }, ":")
    end
  end
  if #list == 0 then return end
  return N.Publish("alts", table.concat(list, ","), 7 * 86400)
end

N.kinds.alts = function(r)
  local names = {}
  for entry in r.body:gmatch("[^,]+") do
    local alt, pk, sig = entry:match("^([^:]+):(%x+):(%x+)$")
    if alt and F.ValidName(alt) and alt ~= r.origin and #names < C.MAX_ALTS then
      local held, direct = F.PinnedKey(alt)
      -- the alt's own key, if we hold it, must be the one that signed
      if (not (held and direct) or held == pk) and F.VerifyHex(pk, altText(r.origin, alt), sig) then
        names[#names + 1] = alt
      end
    end
  end
  C.alts[r.origin] = names
  ns.Fire("NET_PEOPLE")
end

-- Characters proved to be the same player as name (both directions).
function C.AltsOf(name)
  local out, seen = {}, { [name] = true }
  for _, a in ipairs(C.alts[name] or {}) do if not seen[a] then seen[a] = true out[#out + 1] = a end end
  for main, list in pairs(C.alts) do
    for _, a in ipairs(list) do
      if a == name and not seen[main] then seen[main] = true out[#out + 1] = main end
    end
  end
  return out
end

-- Our own history with this host or, failing that, with one of their proved alts.
function C.StatsFor(host)
  local st = ns.db.hostStats and ns.db.hostStats[host]
  if st then return st end
  for _, a in ipairs(C.AltsOf(host)) do
    local s2 = ns.db.hostStats and ns.db.hostStats[a]
    if s2 then return s2, a end
  end
end

---------------------------------------------------------------------------
-- The owner's archive (Phase 5): keep every debt record seen, for the website
---------------------------------------------------------------------------

local function archiveDb()
  ns.db.archiveRecs = ns.db.archiveRecs or {}
  return ns.db.archiveRecs
end

table.insert(N.onAccept, function(r)
  if not ns.db.archive then return end
  if r.kind:sub(1, 5) ~= "owed:" and r.kind:sub(1, 5) ~= "paid:" then return end
  local a = archiveDb()
  if a[r.id] then return end
  a[r.id] = { origin = r.origin, kind = r.kind, seq = r.seq, exp = r.exp, body = r.body, sig = r.sig, got = time() }
  local n = 0
  for _ in pairs(a) do n = n + 1 end
  if n > C.ARCHIVE_MAX then
    local oldest
    for id, x in pairs(a) do if not oldest or x.got < a[oldest].got then oldest = id end end
    a[oldest] = nil
  end
end)

-- Settled debts the website already has can go: claims paid (or answered) more than
-- a week ago, and their archived records.
function C.Prune()
  local b, t, gone = ns.db.board or {}, time(), 0
  local B = ns.Board
  for id, c in pairs(b.claims or {}) do
    local st = B and B.Status(c)
    if (c.bal == 0 or st == "answered" or st == "settled") and t - (c.seen or 0) > 7 * 86400 then
      b.claims[id] = nil
      if b.rebuttals then b.rebuttals[id] = nil end
      if b.disputes then b.disputes[id] = nil end
      gone = gone + 1
    end
  end
  for id, x in pairs(archiveDb()) do
    local player, host
    if x.kind:sub(1, 5) == "owed:" then player, host = x.origin, x.kind:sub(6) else host, player = x.origin, x.kind:sub(6) end
    if not (b.claims or {})[player .. "/" .. host] and t - (x.got or 0) > 7 * 86400 then archiveDb()[id] = nil end
  end
  ns.Print("Archive: pruned %d settled debt%s.", gone, gone == 1 and "" or "s")
end

function C.SetArchive(on)
  ns.db.archive = on and true or nil
  ns.Print(on and "Archive mode is on: this character keeps every debt record it hears, for the website. Upload with tools/upload_site.js."
    or "Archive mode is off.")
  if on then N.SyncFromPeers() end
end

---------------------------------------------------------------------------
-- Upkeep, events and commands
---------------------------------------------------------------------------

local function tick()
  C.Scan()
  C.AnnounceHere()
  C.Ping()
  C_Timer.After(C.HERE_EVERY, tick)
end

local lastClubs = 0
local function clubTick()
  C.Scan()
  if time() - lastClubs >= C.CLUB_EVERY then lastClubs = time() C.AnnounceClubs(true) end
  C.Relays()
  C_Timer.After(C.SCAN_EVERY, clubTick)
end

ns.On("LOGIN", function()
  C.RestoreClubs()
  C_Timer.After(10, function()
    C.Scan()
    C.AnnounceHere()
    C.AnnounceAlts()
    C.Ping()
    C.PingFriends()
    C_Timer.After(C.HERE_EVERY, tick)
    C_Timer.After(C.SCAN_EVERY, clubTick)
    local function inviteTick() C.InviteStep() C_Timer.After(C.INVITE_EVERY, inviteTick) end
    C_Timer.After(C.INVITE_EVERY, inviteTick)
    C.OfferInvites()
  end)
  C_Timer.After(60, function() C.ready = true suggest() end)
end)

local ev = CreateFrame("Frame")
for _, e in ipairs({ "CLUB_TICKETS_RECEIVED", "CLUB_MEMBER_PRESENCE_UPDATED", "CLUB_MEMBER_ADDED", "CLUB_ADDED", "CLUB_REMOVED",
  "CLUB_INVITATION_ADDED_FOR_SELF", "CLUB_TICKET_CREATED", "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN", "CHAT_MSG_SAY", "PLAYER_LOGOUT" }) do
  pcall(ev.RegisterEvent, ev, e)
end
local scanSoon = false
ev:SetScript("OnEvent", function(_, e, a1, a2)
  if e == "CLUB_TICKETS_RECEIVED" then
    noteTickets(a1)
  elseif e == "CLUB_TICKET_CREATED" then
    -- a new invite link: take it straight from the event, and read the list again
    ticketCreated(a1, a2)
  elseif e == "CLUB_INVITATION_ADDED_FOR_SELF" then
    C_Timer.After(1, C.OfferInvites)
  elseif e == "ADDON_ACTION_BLOCKED" or e == "ADDON_ACTION_FORBIDDEN" then
    if a1 == ADDON and type(a2) == "string" then
      if a2:find("SendCharacterInvitation", 1, true) then C.InviteBlocked()
      elseif a2:find("AcceptInvitation", 1, true) then
        ns.Print("WoW wants you to accept the invite yourself: open the Communities window (COMMUNITIES button on the Bilgewater Net page) and click Accept there.")
      end
    end
  elseif e == "CLUB_ADDED" or e == "CLUB_REMOVED" then
    -- joined or left: tell the net now, so inviters stop asking
    C_Timer.After(2, function() C.Scan() C.AnnounceHere() end)
  elseif e == "CHAT_MSG_SAY" then
    if type(a1) == "string" and a1:find(C.BEACON_TAG, 1, true) and a2 then
      local who = ns.FullName(a2)
      if who ~= ns.Me() and not pinged[who] then pinged[who] = GetTime() N.Out(who, "NP", true) end
    end
  elseif e == "PLAYER_LOGOUT" then
    -- a goodbye, best effort (a lost one just expires)
    if F.CanSign() and ns.db then pcall(N.Publish, "here", "off", 60) end
  elseif not scanSoon then
    -- presence changes come constantly in a big community: re-read it at most every 20 s
    scanSoon = true
    C_Timer.After(20, function() scanSoon = false C.Scan() end)
  end
end)

local slash = SlashCmdList.BILGEWATERCASINO
SlashCmdList.BILGEWATERCASINO = function(input)
  local cmd, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = (cmd or ""):lower()
  if cmd == "net" or cmd == "people" then
    if ns.Lobby then return ns.Lobby:Show("net", true) end
  elseif cmd == "chat" or cmd == "n" then
    local ok, why = C.Say(rest)
    if not ok then ns.Print("Not sent: %s", why) end
    return
  elseif cmd == "netchat" then
    -- net chat lines in the normal chat window (the page always shows them)
    local v = rest:lower()
    if v == "on" or v == "off" then ns.db.netChatPrint = v == "on" end
    if ns.Lobby and ns.Lobby.netShowChat then ns.Lobby.netShowChat:SetChecked(ns.db.netChatPrint ~= false) end
    return ns.Print("Net chat in your chat window is %s. /bilgewater netchat on|off (or the checkbox on the Bilgewater Net page).",
      ns.db.netChatPrint ~= false and "on" or "off")
  elseif cmd == "mute" then return C.Mute(rest, true)
  elseif cmd == "unmute" then return C.Mute(rest, false)
  elseif cmd == "invite" then return C.SetInvite(rest)
  elseif cmd == "communities" or cmd == "clubs" then
    local lines = C.DirectoryLines()
    if #lines == 0 then return ns.Print("No Bilgewater community known yet.") end
    ns.Print("Bilgewater communities (yours in gold):")
    for _, l in ipairs(lines) do ns.Print("  %s", l) end
    return
  elseif cmd == "autoinvite" then
    if rest == "on" or rest == "off" then return C.SetAutoInvite(rest == "on") end
    local club = C.InviteClub()
    return ns.Print("Auto-invite is %s%s. %d waiting. /bilgewater autoinvite on|off", autoInviteOn() and "on" or "off",
      club and (" (to " .. club.name .. ")") or " (you can't invite to a Bilgewater community)", #C.InviteCandidates())
  elseif cmd == "beacon" then return ns.Print("Use the Say hello button on the Bilgewater Net page (Blizzard only lets /say come from a click).")
  elseif cmd == "archive" then
    if rest == "on" then return C.SetArchive(true) end
    if rest == "off" then return C.SetArchive(false) end
    if rest == "prune" then return C.Prune() end
    local n = 0
    for _ in pairs(archiveDb()) do n = n + 1 end
    return ns.Print("Archive mode is %s (%d records kept). /bilgewater archive on|off|prune", ns.db.archive and "on" or "off", n)
  elseif cmd == "alts" then
    if rest == "on" or rest == "off" then
      ns.db.altLink = rest == "on" or nil
      ns.Print(rest == "on" and "Your characters on this account now share one reputation (each one's key signs the link). This is public: every character on this account, both factions, is posted to Bilgewater Net as yours." or "Your characters no longer announce each other.")
      if rest == "on" then C.AnnounceAlts() end
      return
    end
    return ns.Print("Linked alts are %s. /bilgewater alts on|off", ns.db.altLink and "on" or "off")
  end
  return slash(input)
end
