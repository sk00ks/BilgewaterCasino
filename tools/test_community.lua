-- Bilgewater Net, the people layer: presence and the member list, net chat with its
-- slow mode, the communities directory (scan, invites, full and bridge prompts),
-- finding players without communities, linked alts, the owner's archive, and new
-- communities reaching everyone's list with their join codes.
-- node run.js test_community.lua
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run
local GOLD = 10000

local P = {}
for i = 1, 6 do P[i] = T.newClient("Gob" .. i, 100 * GOLD) end
for _, c in ipairs(P) do c.house().open = false end
-- a chain of contacts: each knows the next
for i = 1, 5 do P[i].ns.Net.AddPeer(P[i + 1].name, "test") P[i + 1].ns.Net.AddPeer(P[i].name, "test") end
P[3].level = 42
for _, c in ipairs(P) do c.fire("PLAYER_LOGIN") end
run(40, true)
local function C(c) return c.ns.Community end

print("1. presence: everyone on the net is in the member list")
do
  local m = C(P[1]).Members()
  check(#m == 5, ("Gob1 sees the 5 others online (%d)"):format(#m))
  check(C(P[1]).Level(P[3].name) == 42, "with their level")
  local who = C(P[1]).online[P[3].name]
  check(who and who.class == "ROGUE", "and their class token (" .. tostring(who and who.class) .. ")") -- issue #15
  P[6].ns.Net.Publish("here", "off", 60)
  run(5, true)
  check(#C(P[1]).Members() == 4, "a goodbye takes them off the list")
end

print("2. net chat reaches everyone; slow mode holds")
do
  local ok = C(P[1]).Say("anyone up for the Kettles?")
  run(5, true)
  check(ok, "Gob1 said something")
  local got = 0
  for i = 2, 6 do
    local lines = C(P[i]).Chat()
    if lines[#lines] and lines[#lines].text == "anyone up for the Kettles?" then got = got + 1 end
  end
  check(got == 5, ("all 5 others have the line (%d)"):format(got))
  check(P[4].out[#P[4].out]:find("anyone up for the Kettles", 1, true), "and see it in chat")
  local mine = false
  for _, m in ipairs(P[1].out) do if m:find("[Bilgewater Net]", 1, true) and m:find("anyone up for the Kettles", 1, true) then mine = true end end
  check(mine, "the sender sees their own line in the chat window too")
  P[4].env.SlashCmdList.BILGEWATERCASINO("netchat off")
  local n4 = #P[4].out
  P[3].ns.Net.Publish("chat", "quiet please", 1800)
  run(1, true)
  local shown = false
  for i = n4 + 1, #P[4].out do if P[4].out[i]:find("quiet please", 1, true) then shown = true end end
  check(not shown and C(P[4]).Chat()[#C(P[4]).Chat()].text == "quiet please", "/bilgewater netchat off keeps net chat out of the chat window (the page still has it)")
  P[4].env.SlashCmdList.BILGEWATERCASINO("netchat on")
  check(P[4].ns.db.netChatPrint == true, "and netchat on brings it back")
  local ok2, why = C(P[1]).Say("spam")
  check(not ok2 and why:find("slow mode"), "a second line within 10 s is held back (" .. tostring(why) .. ")")
  -- a modified client that ignores its own slow mode: the others drop the fast line
  P[2].ns.Net.Publish("chat", "first", 1800)
  run(1, true)
  P[2].ns.Net.Publish("chat", "too fast", 1800)
  run(5, true)
  local last = C(P[5]).Chat()
  check(last[#last].text == "first", "a line sent too soon after another isn't kept or passed on")
  C(P[5]).Mute(P[2].short, true)
  local seen = false
  for _, l in ipairs(C(P[5]).Chat()) do if l.from == P[2].name then seen = true end end
  check(not seen, "muting hides a character's lines")
  check(C(P[1]).Say("bad|cffff0000colour|r~codes") and C(P[1]).Chat()[#C(P[1]).Chat()].text == "badcffff0000colourrcodes", "escape codes are stripped")
end

print("2b. long messages go out as parts, wrapped, nothing cut off")
do
  -- the harness's time() is the wall clock; here it follows the simulated clock, as in game
  local base = os.time() + 20 - T.now
  for _, c in ipairs(P) do c.env.time = function() return math.floor(base + T.now) end end
  run(12, true)
  local words = {}
  for i = 1, 70 do words[i] = "word" .. i end
  local long = table.concat(words, " ")        -- ~ 480 characters
  local parts = C(P[1]).SplitChat(long)
  check(#parts == 4 or #parts == 3, ("a long message splits into parts (%d)"):format(#parts))
  local ok3, n = C(P[1]).Say(long)
  check(ok3 and n >= 3, "a long message is accepted")
  local okMid, whyMid = C(P[1]).Say("butting in")
  check(not okMid and whyMid:find("still sending", 1, true), "no new message while its parts are going out")
  run(3 * 12, true)
  local got = {}
  for _, l in ipairs(C(P[5]).Chat()) do if l.from == P[1].name and l.text:find("^word%d") then got[#got + 1] = l.text end end
  local joined = table.concat(got, " ")
  local cut = C(P[1]).Clean(long, C(P[1]).CHAT_LONG)
  check(joined == cut, ("every part reaches the others, in order, nothing lost (%d of %d chars)"):format(#joined, #cut))
  for _, t in ipairs(got) do check(#t <= C(P[1]).CHAT_MAX and not t:find("word%d+word"), "each part fits one signed line, split at a space") end
  local L = P[5].ns.Lobby
  L:Show("net", true)
  L:RefreshNet()
  check(L.chatShown and L.chatShown >= 3, ("the chat box shows the parts as wrapped messages (%s)"):format(tostring(L.chatShown)))
  check(L.chatLines[1]:GetText():find(got[#got], 1, true), "the newest part is at the bottom, whole")
  L.chatBox:SetText(long)
  L.chatBox.scripts.OnTextChanged(L.chatBox)
  check(L.chatCount:GetText():find("/ 480", 1, true) and L.chatCount:GetText():find("parts", 1, true), "the input shows a character counter and how many parts")
  run(12, true)
end

print("3. the communities directory")
do
  local A, B, Cc = P[1], P[2], P[3]
  local loner = T.newClient("Loner", 10 * GOLD)
  loner.house().open = false
  loner.ns.Net.AddPeer(P[6].name, "test")
  P[6].ns.Net.AddPeer(loner.name, "test")
  T.clubs = { { id = 1, name = "Bilgewater Net 1", members = { A, B, Cc }, leader = A, ticket = "AbCd1234" } }
  A.ns.Community.Scan()
  run(5, true)
  check(A.ns.Net.DB().peers[Cc.name].src ~= nil, "a community's online members become peers")
  check(A.ns.Community.tickets["Bilgewater Net 1"] == "AbCd1234", "the leader's client picked up the invite code")
  A.ns.Community.AnnounceClubs()
  run(10, true)
  local heard = loner.ns.Community.clubs["Bilgewater Net 1"]
  check(heard and heard.ticket == "AbCd1234", "the invite reaches a player in no community")
  local s = loner.ns.Community.Suggestion()
  check(s and s.kind == "home" and s.name == "Bilgewater Net 1", "who is told to join it")
  T.blocked = 0
  loner.popups = {}
  local code = loner.ns.Community.Join("Bilgewater Net 1")
  run(5, true)
  check((T.blocked or 0) == 0, "JOIN calls nothing WoW blocks (no RedeemTicket from addon code)")
  check(code == "AbCd1234" and loner.out[#loner.out]:find("|HclubTicket:AbCd1234|h", 1, true), "JOIN puts a clickable invite in the chat")
  local pop = loner.popups[#loner.popups]
  check(pop and pop.which == "BILGEWATERCASINO_NET_JOINCODE" and pop.data.code == "AbCd1234", "and shows the code in a box to copy")
  check(#loner.ns.Community.mine == 0, "nothing is joined until the player clicks the invite")
  T.clickInvite(loner)
  run(25, true)
  check(#loner.ns.Community.mine == 1, "clicking the invite joins it")
  -- full: its leader is asked to make the next one
  T.clubs[1].count = 950
  A.out = {}
  A.ns.Community.Scan()
  local told = false
  for _, m in ipairs(A.out) do if m:find("Bilgewater Net 2", 1, true) then told = true end end
  check(told, "a nearly full community's leader is asked to make Bilgewater Net 2")
  T.clubs[1].count = nil
  -- a second community nobody online links to ours: suggest a bridge
  local F1 = T.newClient("Faro", 10 * GOLD)
  F1.house().open = false
  F1.ns.Net.AddPeer(P[6].name, "test") P[6].ns.Net.AddPeer(F1.name, "test")
  T.clubs[2] = { id = 2, name = "Bilgewater Net 2", members = { F1 }, leader = F1, ticket = "ZzYy9876" }
  F1.ns.Community.Scan()
  run(5, true)
  F1.ns.Community.AnnounceClubs()
  for _, c in ipairs({ A, B, Cc, P[4], P[5], P[6], loner }) do c.ns.Community.Scan() c.ns.Community.AnnounceHere() end
  run(10, true)
  local sb = B.ns.Community.Suggestion()
  check(sb and sb.kind == "bridge" and sb.name == "Bilgewater Net 2", "with no online link between two communities, a member is asked to bridge them")
  B.ns.Community.Join("Bilgewater Net 2")
  T.clickInvite(B)
  run(5, true)
  B.ns.Community.Scan()
  B.ns.Community.AnnounceHere()
  run(10, true)
  check(Cc.ns.Community.Suggestion() == nil, "once someone bridges them, nobody else is asked")
end

print("4. finding addon users without communities")
do
  T.clubs = {}
  local g1, g2 = T.newClient("Guildy", GOLD), T.newClient("Guildo", GOLD)
  g1.guild, g2.guild = true, true
  g1.ns.Community.Ping()
  run(3, true)
  check(g1.ns.Net.DB().peers[g2.name] and g2.ns.Net.DB().peers[g1.name], "a guild ping finds addon users in the guild, both ways")
  local f1, f2 = T.newClient("Pally", GOLD), T.newClient("Pal", GOLD)
  f1.friends = { f2 }
  f1.ns.Community.PingFriends()
  run(3, true)
  check(f1.ns.Net.DB().peers[f2.name], "online friends with the addon are found")
  -- the /say beacon is gone (#13): a line in /say with the old tag gets no whisper back
  local s1, s2 = T.newClient("Sayer", GOLD), T.newClient("Hearer", GOLD)
  s1.near, s2.near = "Orgrimmar", "Orgrimmar"
  check(s1.ns.Community.Beacon == nil, "no SAY HELLO beacon")
  s1.env.SendChatMessage("[Bilgewater Net] anyone here?", "SAY")
  run(3, true)
  check(not s1.ns.Net.DB().peers[s2.name] and not s2.ns.Net.DB().peers[s1.name], "a /say line finds nobody")
end

print("5. linked alts share a reputation, proved by each key")
do
  local main, alt, other = P[4], P[5], P[1]
  -- the alt's key lives in the same account's saved data
  main.db().keys = main.db().keys or {}
  -- (the addon keeps seeds out of the saved table while it runs and puts them back at
  -- logout, so a shared file holds the alt's seed: copy it the way the file would)
  main.db().keys[alt.name] = { seed = alt.ns.Fair.SeedFor(alt.name), pk = alt.db().keys[alt.name].pk }
  main.db().altLink = true
  main.ns.Community.AnnounceAlts()
  run(10, true)
  local alts = other.ns.Community.AltsOf(main.name)
  check(alts[1] == alt.name, "other players learn the alt, signed by the alt's own key")
  check(other.ns.Community.AltsOf(alt.name)[1] == main.name, "both ways")
  other.db().hostStats[main.name] = { first = os.time() - 86400 * 9, payouts = 4, paid = 0, deposited = 0 }
  local st, via = other.ns.Community.StatsFor(alt.name)
  check(st and st.payouts == 4 and via == main.name, "our history with the main counts for the alt")
  -- a claimed alt whose real key differs is ignored
  local liar = P[6]
  liar.db().keys[P[2].name] = { seed = string.rep("ab", 32) }
  liar.db().altLink = true
  liar.ns.Community.AnnounceAlts()
  run(10, true)
  check(#other.ns.Community.AltsOf(liar.name) == 0, "claiming someone else's character as an alt doesn't work")
end

print("6. the owner's archive keeps debt records")
do
  local owner = P[1]
  owner.ns.Community.SetArchive(true)
  P[3].ns.Net.Publish("owed:" .. P[2].name, "1~x~100~sig~pk~0", 7 * 86400)
  run(10, true)
  local n = 0
  for _ in pairs(owner.db().archiveRecs or {}) do n = n + 1 end
  check(n == 1, "a debt record heard is archived")
  owner.db().board = owner.db().board or { claims = {}, rebuttals = {}, disputes = {} }
  owner.db().board.claims["X-Realm/Y-Realm"] = { player = "X-Realm", host = "Y-Realm", lc = 1, bal = 0, exp = 1, seen = os.time() - 30 * 86400 }
  owner.ns.Board.Tidy()
  check(owner.db().board.claims["X-Realm/Y-Realm"], "archive mode keeps expired claims")
  owner.ns.Community.Prune()
  check(not owner.db().board.claims["X-Realm/Y-Realm"], "prune clears a settled one")
end

print("7. the Bilgewater Net page")
do
  local L = P[2].ns.Lobby
  L:Show("net", true)
  check(L.current == "net" and L.netRows[1]:IsShown(), "it draws, with the member list")
  local any = false
  for _, t in ipairs(L.chatLines) do if (t:GetText() or ""):find("Kettles", 1, true) then any = true end end
  check(any, "and the chat")
  L.chatBox:SetText("hello from the page")
  L.chatBox.scripts.OnEnterPressed(L.chatBox)
  run(5, true)
  local lines = C(P[3]).Chat()
  check(lines[#lines].text == "hello from the page", "typing in the box sends a line")
end

print("8. auto-invite: players in no community get a Join popup")
do
  local A, X, Y = P[1], P[4], P[5]
  T.invites = T.invites or {}
  local function popup(c)
    local inv
    for _, p in ipairs(c.popups) do if p.which == "BILGEWATERCASINO_NET_INVITE" then inv = p end end
    return inv
  end
  local function invitesTo(c)
    local n = 0
    for _, i in ipairs(T.invites) do if i.name == c.short then n = n + 1 end end
    return n
  end
  -- Gob1 leads Bilgewater Net 1 (just Gob1 and Gob2); Gob4 and Gob5 are in no community
  T.clubs = { { id = 1, name = "Bilgewater Net 1", members = { A, P[2] }, leader = A } }
  A.ns.db.net.invited = {}
  T.invites = {}
  for _, c in ipairs(P) do c.popups = {} c.invitations = nil C(c).offered = {} C(c).Scan() C(c).AnnounceHere() end
  run(90, true)
  local inv = popup(X)
  check(inv and inv.a == "Bilgewater Net 1", "Gob4, in no community, got a Join popup from the leader's client")
  X.env.StaticPopupDialogs.BILGEWATERCASINO_NET_INVITE.OnAccept(nil, inv.data)
  run(10, true)
  check(#C(X).mine == 1, "one click on Join puts them in")
  local heard = C(A).online[X.name]
  check(heard and next(heard.clubs), "and the net hears it at once")
  run(120, true)
  check(invitesTo(X) == 1, ("so they're invited once only (%d)"):format(invitesTo(X)))
  local invY = popup(Y)
  check(invY ~= nil, "Gob5 got one too")
  Y.env.StaticPopupDialogs.BILGEWATERCASINO_NET_INVITE.OnCancel(nil, invY.data, "clicked")
  run(300, true)
  check(invitesTo(Y) == 1 and #C(Y).mine == 0, "No thanks: not asked again this week")
  check(not C(P[2]).InviteClub(), "an ordinary member can't invite...")
  T.clubs[1].membersInvite = true
  C(P[2]).Scan()
  check(C(P[2]).InviteClub() ~= nil, "...unless the community lets members invite")
  T.clubs[1].membersInvite = nil
  C(P[2]).Scan()
  for i = 2, 6 do P[i].ns.db.autoInvite = false end

  -- a client that only allows invites from a click: one refusal, then the INVITE button
  T.blockInvites = true
  local Z = T.newClient("Newbie", 10 * GOLD)
  Z.house().open = false
  Z.ns.Net.AddPeer(A.name, "test")
  A.ns.Net.AddPeer(Z.name, "test")
  Z.fire("PLAYER_LOGIN")
  run(60, true)
  check(A.ns.db.net.inviteBlocked, "WoW refusing an automatic invite switches the leader to the button")
  check(T.forbidden == 1, ("after one try (%s)"):format(tostring(T.forbidden)))
  local before = T.forbidden
  run(120, true)
  check(T.forbidden == before, "no more refused tries (no error popups)")
  local cands = C(A).InviteCandidates()
  check(#cands == 1 and cands[1] == Z.name, "Newbie is still waiting")
  local L = A.ns.Lobby
  L:Show("net", true)
  check(L.netInvite:IsShown() and L.netInvite:GetText() == "INVITE (1)", "the page shows INVITE (1)")
  A.clicking = true
  L.netInvite.scripts.OnClick(L.netInvite)
  A.clicking = false
  run(5, true)
  check(popup(Z) and popup(Z).a == "Bilgewater Net 1", "a click sends it, and Newbie gets the popup")
  L:RefreshNet()
  check(not L.netInvite:IsShown(), "the button hides when nobody is waiting")
  T.blockInvites = nil
  A.ns.Community.SetAutoInvite(true)
  check(not A.ns.db.net.inviteBlocked, "/bilgewater autoinvite on tries automatic invites again")
end

print("9. the directory: sizes, relays, and the welcome popup")
do
  for _, c in ipairs(T.list) do c.ns.db.autoInvite = false end
  local L1, M1, L2 = T.newClient("Lead1", 10 * GOLD), T.newClient("Mem1", 10 * GOLD), T.newClient("Lead2", 10 * GOLD)
  local W, W2 = T.newClient("Fresh", 10 * GOLD), T.newClient("Shy", 10 * GOLD)
  local fresh = { L1, M1, L2, W, W2 }
  for _, c in ipairs(fresh) do c.house().open = false c.ns.db.autoInvite = false end
  local function link(a, b) a.ns.Net.AddPeer(b.name, "test") b.ns.Net.AddPeer(a.name, "test") end
  link(L1, M1) link(L1, L2) link(L2, W) link(M1, W) link(W, W2)
  T.clubs = {
    { id = 11, name = "Bilgewater Net 1", members = { L1, M1 }, leader = L1, ticket = "Tick11", count = 412 },
    { id = 12, name = "Bilgewater Net 2", members = { L2 }, leader = L2, ticket = "Tick12" },
  }
  for _, c in ipairs(fresh) do c.fire("PLAYER_LOGIN") end
  run(90, true)
  local byName = {}
  for _, e in ipairs(C(W).Directory()) do byName[e.name] = e end
  local n1, n2 = byName["Bilgewater Net 1"], byName["Bilgewater Net 2"]
  check(n1 and n2, "a newcomer's directory lists both communities")
  check(n1.count == 412, ("with their member counts (%s)"):format(tostring(n1 and n1.count)))
  check(n1.online == 2 and n1.inviters == 1 and n1.bridges == 0, "who is on the net in each, and who can invite")
  check(select(1, C(W).Health(n2, 2)) == "not linked to the other communities", "and spots that nobody links them")
  local pop
  for _, p in ipairs(W.popups) do if p.which == "BILGEWATERCASINO_NET_WELCOME" then pop = p end end
  check(pop and pop.data == "Bilgewater Net 1" and pop.a:find("412 members", 1, true), "first load: a welcome popup offers the biggest one")
  local function said(c, text)
    for _, l in ipairs(c.out) do if l:find(text, 1, true) then return true end end
  end
  check(said(L1, "only leaders can invite"), "a leader whose members can't invite is asked to let them")
  check(said(L1, "Nobody online links Bilgewater Net 1 to Bilgewater Net 2"), "and to join the other community, to link them")
  W.env.StaticPopupDialogs.BILGEWATERCASINO_NET_WELCOME.OnAccept(nil, pop.data)
  T.clickInvite(W)
  run(10, true)
  check(#C(W).mine == 1, "Join, then a click on the invite, puts the newcomer in")
  local again
  for _, e in ipairs(C(L1).Directory()) do if e.name == "Bilgewater Net 1" then again = e end end
  check(again.online == 3, ("and the leader sees 3 on the net there (%d)"):format(again.online))
  W.out = {}
  W.env.SlashCmdList.BILGEWATERCASINO("communities")
  check(said(W, "412 of 1000 members"), "/bilgewater communities lists them")
  local Lb = W.ns.Lobby
  Lb:Show("net", true)
  check((Lb.netClubs:GetText() or ""):find("412 members", 1, true), "the page shows your community's size")

  local shy
  for _, p in ipairs(W2.popups) do if p.which == "BILGEWATERCASINO_NET_WELCOME" then shy = p end end
  check(shy ~= nil, "Shy got the welcome too")
  W2.env.StaticPopupDialogs.BILGEWATERCASINO_NET_WELCOME.OnCancel(nil, shy.data, "clicked")
  C(W2).welcomed = false
  W2.popups = {}
  C(W2).Welcome()
  check(#W2.popups == 0 and #C(W2).mine == 0, "Not now: not asked again for a week")
end

print("10. new communities go on everyone's list with their join code")
do
  local Ld, Far, Mid = T.newClient("Maker", 10 * GOLD), T.newClient("Faraway", 10 * GOLD), T.newClient("Middle", 10 * GOLD)
  local trio = { Ld, Far, Mid }
  for _, c in ipairs(trio) do c.house().open = false c.ns.db.autoInvite = false end
  local function link(a, b) a.ns.Net.AddPeer(b.name, "test") b.ns.Net.AddPeer(a.name, "test") end
  link(Ld, Mid) link(Mid, Far)
  T.clubs = { { id = 21, name = "Bilgewater Net 6", members = { Ld }, leader = Ld, ticket = "Six666" } }
  for _, c in ipairs(trio) do c.fire("PLAYER_LOGIN") end
  run(90, true)
  local function said(c, text)
    for _, l in ipairs(c.out) do if l:find(text, 1, true) then return true end end
  end
  check(C(Far).JoinCode("Bilgewater Net 6") == "Six666", "a community's join code reaches a player two hops away")
  -- the leader makes the next one, with no invite link yet
  Ld.out, Far.out = {}, {}
  T.clubs[2] = { id = 22, name = "Bilgewater Net 7", members = { Ld }, leader = Ld }
  Ld.fire("CLUB_ADDED")
  run(10, true)
  check(not said(Ld, "can't see an invite link for Bilgewater Net 7"), "one empty link list isn't trusted yet (links may still be loading)")
  C(Ld).Scan()
  run(5, true)
  check(said(Ld, "can't see an invite link for Bilgewater Net 7"), "a second empty one: its maker is told how to make a never-expiring, unlimited link")
  check(said(Ld, "Bilgewater Net 7|r is on the communities list"), "and that it's on the list")
  local seen
  for _, e in ipairs(C(Ld).Directory()) do if e.name == "Bilgewater Net 7" then seen = e end end
  check(seen and seen.mine and not seen.ticket, "it's on the maker's list straight away, without a code yet")
  -- they make the link: its code goes out at once, next to the first community's
  T.clubs[2].ticket = "Sev777"
  Ld.fire("CLUB_TICKET_CREATED", 22, { ticketId = "Sev777", allowedRedeemCount = 0, currentRedeemCount = 0, expirationTime = 0 })
  run(10, true)
  check(said(Ld, "found the invite link for |cffffd100Bilgewater Net 7|r (join code |cffffd100Sev777|r)"), "its maker sees the addon found the link")
  check(C(Far).JoinCode("Bilgewater Net 7") == "Sev777", "the new link's join code reaches everyone at once")
  check(C(Far).JoinCode("Bilgewater Net 6") == "Six666", "and a leader of two communities keeps both codes on the net")
  check(said(Far, "a new community, |cffffd100Bilgewater Net 7|r, join code |cffffd100Sev777"), "players hear of the new community in chat")
  check(not said(Far, "a new community, |cffffd100Bilgewater Net 6"), "but not again of one they already knew")
  local Lb = Far.ns.Lobby
  Lb:Show("net", true)
  local row
  for _, r in ipairs(Lb.clubRows) do if r:IsShown() and r.club and r.club.name == "Bilgewater Net 7" then row = r end end
  check(row and (row.code:GetText() or ""):find("Sev777", 1, true), "the Bilgewater Net page lists it with its join code")
  check(row and row.btn:IsShown() and row.btn:GetText() == "JOIN", "and a JOIN button")
  -- a reload: the codes come back from saved data
  C(Far).clubs = {}
  C(Far).RestoreClubs()
  check(C(Far).JoinCode("Bilgewater Net 7") == "Sev777" and C(Far).JoinCode("Bilgewater Net 6") == "Six666", "after a reload the list keeps its codes")
  -- the maker leaves one: its code goes off the net
  table.remove(T.clubs, 1)
  C(Ld).Scan()
  C(Ld).AnnounceClubs()
  run(10, true)
  check(C(Far).clubs["Bilgewater Net 6"] == nil and C(Far).JoinCode("Bilgewater Net 7") == "Sev777", "a community its inviter left loses that inviter's code")
  -- malformed records are dropped
  check(not Far.ns.Net.gate.club({ body = "Bilgewater A~x y~1" }) and not Far.ns.Net.gate.club({ body = "Other~abc~1" }), "malformed club records are refused")
end

print("11. which invite link is shared")
do
  local Ld = T.newClient("Linker", 10 * GOLD)
  Ld.house().open = false
  Ld.ns.db.autoInvite = false
  local now = Ld.env.time()
  local us = function(sec) return (now + sec) * 1e6 end
  T.clubs = { { id = 31, name = "Bilgewater Net 9", members = { Ld }, leader = Ld, tickets = {
    { ticketId = "Short50", allowedRedeemCount = 50, currentRedeemCount = 0, expirationTime = us(29 * 60) },
    { ticketId = "UsedUp", allowedRedeemCount = 5, currentRedeemCount = 5, expirationTime = 0 },
    { ticketId = "Gone", allowedRedeemCount = 0, currentRedeemCount = 0, expirationTime = us(-60) },
    { ticketId = "ApXKLXGhjDb", allowedRedeemCount = 0, currentRedeemCount = 0, expirationTime = 0 },
  } } }
  Ld.fire("PLAYER_LOGIN")
  run(30, true)
  check(C(Ld).tickets["Bilgewater Net 9"] == "ApXKLXGhjDb", "the never-expiring, unlimited link wins over a 29-minute, 50-use one")
  local pick = C(Ld).PickTicket({ T.clubs[1].tickets[1], T.clubs[1].tickets[2], T.clubs[1].tickets[3] })
  check(pick and pick.code == "Short50", "expired and used-up links are skipped")
  Ld.out = {}
  Ld.env.SlashCmdList.BILGEWATERCASINO("invite")
  local st = false
  for _, l in ipairs(Ld.out) do if l:find("sharing join code", 1, true) and l:find("4 links", 1, true) then st = true end end
  check(st, "/bilgewater invite shows what the addon sees")
  C(Ld).tickets["Bilgewater Net 9"] = nil
  Ld.env.SlashCmdList.BILGEWATERCASINO("invite https://www.worldofwarcraft.com/invite/ApXKLXGhjDb?region=US&faction=Alliance")
  check(C(Ld).tickets["Bilgewater Net 9"] == "ApXKLXGhjDb", "a pasted invite web link gives the code, not the faction")
end

print("12. only communities and houses this character can join")
do
  T.clubs = {}
  local Al, Ho = T.newClient("Alli", GOLD), T.newClient("Hordy", GOLD)
  Al.house().open, Ho.house().open = false, false
  Al.ns.Net.AddPeer(Ho.name, "test") Ho.ns.Net.AddPeer(Al.name, "test")
  for _, c in ipairs({ Al, Ho }) do c.fire("PLAYER_LOGIN") end
  run(5, true)
  local SW = Al.ns.SameWorld
  check(Al.ns.MyWorld() == "A/Realm", "a character's world is faction/realm (" .. Al.ns.MyWorld() .. ")")
  check(SW("A/Realm") and SW(nil) and SW("A/") and SW("?/Realm"), "same faction, or unknown parts, count as joinable")
  check(not SW("H/Realm") and not SW("A/Other"), "another faction or realm does not")
  -- an Alliance community heard live, then the same account logs a Horde character in
  T.clubs = { { id = 31, name = "Bilgewater Net 2", members = { Al }, leader = Al, ticket = "AllyOnly1" } }
  C(Al).Scan()
  run(5, true)
  local list = {}
  for _, e in ipairs(C(Al).Directory()) do list[e.name] = e end
  check(list["Bilgewater Net 2"] and C(Al).Joinable("Bilgewater Net 2"), "the Alliance member sees it")
  Al.faction = "Horde"
  T.clubs = {}
  C(Al).Scan()
  hidden = true
  for _, e in ipairs(C(Al).Directory()) do if e.name == "Bilgewater Net 2" then hidden = false end end
  check(hidden and C(Al).otherWorld == 1, "on a Horde character of the same account it's hidden, and counted as hidden")
  check(C(Al).Suggestion() == nil, "and never suggested")
  Al.faction = nil
  -- a club record from someone whose presence says Horde: tagged Horde
  Ho.faction = "Horde"
  C(Ho).AnnounceHere()
  run(5, true)
  check(C(Al).online[Ho.name] and C(Al).online[Ho.name].world == "H/Realm", "presence carries the world")
  -- houses: a Horde house is not listed for an Alliance player
  Al.ns.hostsFound = { [Ho.name] = { free = 1, maxBet = 100, risk = 100, games = "", cap = 0, seen = 0, net = true, exp = os.time() + 600, world = "H/Realm" },
    ["Old Host-Realm"] = { free = 1, maxBet = 100, risk = 100, games = "", cap = 0, seen = 0, net = true, exp = os.time() + 600 } }
  local L = Al.ns.Lobby
  L:Show("table", true)
  L:RefreshTable()
  local shownHorde, shownOld = false, false
  for _, r in ipairs(L.hostRows) do
    if r:IsShown() and r.host == Ho.name then shownHorde = true end
    if r:IsShown() and r.host == "Old Host-Realm" then shownOld = true end
  end
  check(not shownHorde and shownOld, "the houses list hides a house on another faction, keeps one with no world (older build)")
  Ho.house().open = true
  Ho.ns.db.allowHosting = true
  Ho.ns.Net.AnnounceHouse()
  run(5, true)
  local h = Al.ns.hostsFound[Ho.name]
  check(h and h.world == "H/Realm", "a house record carries its world")
end

print("COMMUNITY TESTS PASSED")
