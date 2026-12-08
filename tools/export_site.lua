-- Website export (Phase 5). Reads the owner's saved data and prints the site's data file.
--   node export_site.js "<path to SavedVariables\BilgewaterCasino.lua>"   (writes ../website/data.json)
-- export_site.js hands this script the files (SV_SRC, TOC_SRC, ENGINE_*): fengari has no
-- io.open. With no saved data it exports only the game list.
-- Only signed facts leave: debt claims, answers, disputes, and the signing keys the
-- owner got from their owners directly. Nothing else in the saved data is read.

-- the game list, straight from the engines
local games = {}
local ns = { RegisterGame = function(engine, meta) meta.id = engine.ID games[#games + 1] = meta end }
local FILES = { "Engine.lua", "WolfEngine.lua", "WorgenEngine.lua", "FaireEngine.lua", "BassEngine.lua", "HeistEngine.lua", "CrewEngine.lua",
  "AnubisEngine.lua", "BoarEngine.lua", "FishEngine.lua", "WindsEngine.lua", "TreatsEngine.lua", "WantedEngine.lua", "BootyEngine.lua",
  "OnyxiaEngine.lua", "KodoEngine.lua", "AzsharaEngine.lua", "VaultEngine.lua", "RouletteEngine.lua", "KenoEngine.lua", "DiceEngine.lua", "BlackjackEngine.lua", "FirelandsEngine.lua", "SmokywoodEngine.lua", "LunarEngine.lua", "PlinkoEngine.lua", "ArenaEngine.lua" }
for _, f in ipairs(FILES) do
  local chunk = assert(load(_G["ENGINE_" .. f:gsub("%.lua$", "")], f))
  local ok, err = pcall(chunk, "BilgewaterCasino", ns)
  if not ok then print("skipped " .. f .. ": " .. tostring(err)) end
end
local version = TOC_SRC:match("## Version: ([^\r\n]+)") or "?"

-- the board, from the saved data
local board, pins, history = { claims = {}, rebuttals = {}, disputes = {} }, {}, {}
if SV_SRC ~= "" then
  local env = {}
  local chunk = assert(load(SV_SRC, "SavedVariables", "t", env))
  chunk()
  local db = env.BilgewaterCasinoDB or {}
  local b = db.board or {}
  for id, c in pairs(b.claims or {}) do
    board.claims[#board.claims + 1] = { id = id, player = c.player, host = c.host, lc = c.lc, lh = c.lh, bal = c.bal, sig = c.sig,
      hostPk = c.hostPk, asked = c.asked, first = c.first }
  end
  for id, r in pairs(b.rebuttals or {}) do
    board.rebuttals[#board.rebuttals + 1] = { id = id, lc = r.lc, lh = r.lh, bal = r.bal, sig = r.sig, pk = r.pk }
  end
  for id, r in pairs(b.disputes or {}) do
    board.disputes[#board.disputes + 1] = { id = id, lc = r.lc, lh = r.lh, bal = r.bal, sig = r.sig, pk = r.pk }
  end
  for name, p in pairs(db.pins or {}) do
    if p.pk and not p.relayed then pins[#pins + 1] = { name = name, pk = p.pk, first = p.first } end
  end
  -- archive mode (/bilgewater archive on): every debt record heard, as signed, for the history
  for _, r in pairs(db.archiveRecs or {}) do
    history[#history + 1] = { origin = r.origin, kind = r.kind, seq = r.seq, exp = r.exp, body = r.body, sig = r.sig }
  end
  table.sort(history, function(a, b) return a.seq < b.seq end)
end

-- a small JSON writer
local function enc(v)
  local t = type(v)
  if t == "nil" then return "null" end
  if t == "boolean" then return v and "true" or "false" end
  if t == "number" then
    if v ~= v or v == math.huge or v == -math.huge then return "null" end
    if v == math.floor(v) and math.abs(v) < 2 ^ 53 then return ("%.0f"):format(v) end
    return ("%.10g"):format(v)
  end
  if t == "string" then
    return '"' .. v:gsub('[%c"\\]', function(c)
      local map = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
      return map[c] or ("\\u%04x"):format(c:byte())
    end) .. '"'
  end
  if t == "table" then
    if #v > 0 or next(v) == nil then
      local out = {}
      for i = 1, #v do out[i] = enc(v[i]) end
      return "[" .. table.concat(out, ",") .. "]"
    end
    local keys = {}
    for k, x in pairs(v) do if type(k) == "string" and type(x) ~= "function" then keys[#keys + 1] = k end end
    table.sort(keys)
    local out = {}
    for _, k in ipairs(keys) do out[#out + 1] = enc(k) .. ":" .. enc(v[k]) end
    return "{" .. table.concat(out, ",") .. "}"
  end
  return "null"
end

local list = {}
for _, g in ipairs(games) do
  list[#list + 1] = { id = g.id, name = g.name, by = g.by, blurb = g.blurb, tagline = g.tagline, rtp = g.rtp, volatility = g.volatility,
    maxWin = g.maxWin, buy = g.buy and true or false, table = g.table and true or false, tags = g.tags, icon = g.icon and g.icon[1] }
end
EMIT(enc({ generated = os.time(), version = version, demo = false, games = list, board = board, keys = pins, history = history }))
