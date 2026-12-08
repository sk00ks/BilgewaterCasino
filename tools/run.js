// Runs a Lua file under fengari (Lua 5.3 in JS) with a WoW-style `bit` library.
// Usage: node run.js script.lua [args...]
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require("fengari");

const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);

// fengari has no io library. Tools (check_syntax.lua) read a text file with
// HARNESS_READ(path) -> string or nil. Addon code never sees it in game, so don't use it there.
lua.lua_pushjsfunction(L, (L) => {
  const p = to_jsstring(lauxlib.luaL_checkstring(L, 1));
  try { lua.lua_pushstring(L, to_luastring(require("fs").readFileSync(p, "latin1"), true)); }
  catch (e) { lua.lua_pushnil(L); }
  return 1;
});
lua.lua_setglobal(L, to_luastring("HARNESS_READ"));

// WoW's `bit` (LuaBitOp) returns SIGNED 32-bit results; mimic that so the
// addon's normalisation is exercised. Defined via load() so the addon source
// itself never contains 5.3-only operators.
const prelude = `
-- fengari integers are 32-bit signed, which matches LuaBitOp's results.
local function s(x) return x end
local function i(x)
  x = math.floor(x) % 4294967296
  if x >= 2147483648 then x = x - 4294967296 end
  return math.tointeger(x)
end
bit = {
  band = function(a, b, c) local r = i(a) & i(b) if c then r = r & i(c) end return s(r) end,
  bor  = function(a, b, c) local r = i(a) | i(b) if c then r = r | i(c) end return s(r) end,
  bxor = function(a, b, c) local r = i(a) ~ i(b) if c then r = r ~ i(c) end return s(r) end,
  bnot = function(a) return s(~i(a)) end,
  rshift = function(a, n) return s((i(a) & 0xFFFFFFFF) >> n) end,
  lshift = function(a, n) return s((i(a) << n) & 0xFFFFFFFF) end,
}
ARGS = {...}
-- Lua 5.1 (the game) is stricter than fengari's 5.3 here: string.format's %s and %q take
-- only a string or a number. In game a nil, boolean or table there is a Lua error; under
-- fengari it prints "nil"/"true", so the harness would hide the crash (issue #27).
do
  local rawformat, select, type, error = string.format, select, type, error
  string.format = function(fmt, ...)
    if type(fmt) == "string" and fmt:find("%", 1, true) then
      local n, i = select("#", ...), 0
      for conv in fmt:gmatch("%%[^%a%%]*([%a%%])") do
        if conv ~= "%" then
          i = i + 1
          if conv == "s" or conv == "q" then
            local t = type((select(i, ...)))
            if i > n then t = "no value" end
            if t ~= "string" and t ~= "number" then
              error(rawformat("bad argument #%d to 'format' (string expected, got %s)", i + 1, t), 2)
            end
          end
        end
      end
    end
    return rawformat(fmt, ...)
  end
end
`;
const args = process.argv.slice(3);
if (lauxlib.luaL_loadstring(L, to_luastring(prelude)) !== lua.LUA_OK) throw new Error(to_jsstring(lua.lua_tostring(L, -1)));
for (const a of args) lua.lua_pushstring(L, to_luastring(a));
if (lua.lua_pcall(L, args.length, 0, 0) !== lua.LUA_OK) throw new Error(to_jsstring(lua.lua_tostring(L, -1)));

if (lauxlib.luaL_loadfile(L, to_luastring(process.argv[2])) !== lua.LUA_OK ||
    lua.lua_pcall(L, 0, 0, 0) !== lua.LUA_OK) {
  console.error("LUA ERROR:", to_jsstring(lua.lua_tostring(L, -1)));
  process.exit(1);
}
