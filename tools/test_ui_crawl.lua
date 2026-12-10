-- UI crawler (#68): opens every lobby page and every game at the practice table, then clicks
-- (left and right) and hovers every button the addon made, accepting and cancelling any popup
-- it raises. Fails on any Lua error. It checks only that nothing errors; layout and real API
-- fidelity are out of reach of the mock (see #63, #70).   node run_suites.js test_ui_crawl
local T = dofile("harness.lua")
local check = T.check
local GOLD = 10000

local failures, clicks, seen = {}, 0, {}

local function textOf(o)
  if type(o) ~= "table" then return nil end
  local t = rawget(o, "txt")
  if type(t) == "string" and t ~= "" then return t end
  for _, k in ipairs({ "text", "label", "Text", "title" }) do
    local r = rawget(o, k)
    if type(r) == "table" then
      local s = rawget(r, "txt")
      if type(s) == "string" and s ~= "" then return s end
    end
  end
end

local function label(f)
  local s = textOf(f) or ("frame #" .. tostring(rawget(f, "__hi")))
  return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("\n", " "))
end

-- one line per distinct error, with the first place it showed and how often
local function fail(what, err)
  local key = tostring(err)
  if seen[key] then seen[key].n = seen[key].n + 1 return end
  seen[key] = { n = 1 }
  failures[#failures + 1] = { what = what, err = key, rec = seen[key] }
end

local function safe(what, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then fail(what, err) end
  return ok
end

local function settle(c, ctx)
  safe(ctx .. " (timers)", T.run, 0.3, false)
  safe(ctx .. " (messages)", T.pump)
  -- answer any popup a click raised: accept it, then cancel a fresh copy
  while #c.popups > 0 do
    local p = table.remove(c.popups, 1)
    local d = c.env.StaticPopupDialogs[p.which]
    if d then
      local dlg = T.mock()
      dlg.editBox, dlg.data = T.mock(), p.data
      if d.OnShow then safe(ctx .. " popup " .. p.which .. " OnShow", d.OnShow, dlg, p.data) end
      if d.OnAccept then safe(ctx .. " popup " .. p.which .. " OnAccept", d.OnAccept, dlg, p.data) end
      if d.OnCancel then safe(ctx .. " popup " .. p.which .. " OnCancel", d.OnCancel, dlg, p.data) end
    end
    safe(ctx .. " (after popup)", T.run, 0.3, false)
  end
end

-- click and hover every frame in c.frames[from..to] that has a handler
local function crawl(c, ctx, from, to)
  for i = from, to do
    local f = c.frames[i]
    local sc = f and rawget(f, "scripts")
    if sc then
      local name = ctx .. " > " .. label(f)
      if sc.OnEnter then safe(name .. " OnEnter", sc.OnEnter, f) end
      if sc.OnLeave then safe(name .. " OnLeave", sc.OnLeave, f) end
      if sc.OnClick then
        clicks = clicks + 1
        safe(name .. " click", sc.OnClick, f, "LeftButton", false)
        settle(c, name)
        if sc.OnClick then
          safe(name .. " right-click", sc.OnClick, f, "RightButton", false)
          settle(c, name)
        end
      end
    end
  end
end

local p = T.newClient("Nib", 1000 * GOLD)
p.fire("PLAYER_LOGIN")
local ns, UI, L = p.ns, p.ns.UI, p.ns.Lobby
local slash = p.env.SlashCmdList.BILGEWATERCASINO

print("1. practice table opens with a balance")
safe("slash practice", slash, "practice")
T.run(1)
safe("deposit", ns.RequestDeposit, 500 * GOLD)
T.run(6, true)
check(#p.frames > 0, "the addon made " .. #p.frames .. " frames")
local base = #p.frames

print("2. every lobby page, every button")
safe("lobby build", L.Build, L)
local pages = {}
for name in pairs(L.pages or {}) do pages[#pages + 1] = name end
table.sort(pages)
check(#pages >= 5, #pages .. " lobby pages: " .. table.concat(pages, " "))
for _, name in ipairs(pages) do
  safe("open page " .. name, L.Show, L, name, true)
  settle(p, "page " .. name)
  crawl(p, "page " .. name, 1, #p.frames)
end

print("3. every game, every button")
local games = ns.GAME_ORDER or {}
check(#games >= 20, #games .. " games in the lobby")
for _, id in ipairs(games) do
  local before = #p.frames
  safe("open game " .. id, UI.SetGame, UI, id)
  settle(p, "game " .. id)
  UI.awaiting, UI.playing = false, false
  -- the game's own frames first, then the shared cabinet and panel
  crawl(p, "game " .. id, before + 1, #p.frames)
  crawl(p, "game " .. id, 1, base)
  safe("game " .. id .. " (spins finish)", T.run, 30, false)
end

print("4. slash pages")
for _, cmd in ipairs({ "", "stats", "stats house", "history", "board", "net", "debts", "settings", "help", "models", "flags", "deny", "dispute", "version" }) do
  safe("/bilgewater " .. cmd, slash, cmd)
  settle(p, "/bilgewater " .. cmd)
end

for _, f in ipairs(failures) do print("  FAIL " .. f.what .. " (x" .. f.rec.n .. "): " .. f.err) end
check(#failures == 0, clicks .. " clicks across " .. #pages .. " pages and " .. #games .. " games, " .. #failures .. " Lua errors")
print("UI CRAWL PASSED")
