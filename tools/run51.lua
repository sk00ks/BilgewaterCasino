-- Runs a harness script under real Lua 5.1 (the game's Lua), the counterpart of run.js (Fengari).
-- Usage, from tools/: lua5.1 run51.lua script.lua [args...]
-- Needs LuaBitOp (`require "bit"`), the same bit library WoW ships. Numbers are doubles here, as in
-- game, so money sums above 2^31 copper behave as they do for players (#58).
-- Prints "LUA ERROR: ..." and exits 1 on an uncaught error, like run.js.

local okBit, bitlib = pcall(require, "bit")
if not okBit then
  io.stderr:write("LUA ERROR: LuaBitOp not found (install lua-bitop / luarocks install luabitop)\n")
  os.exit(1)
end
bit = bitlib

local script = arg and arg[1]
if not script then
  io.stderr:write("usage: lua5.1 run51.lua script.lua [args...]\n")
  os.exit(2)
end

ARGS = {}
for i = 2, #arg do ARGS[#ARGS + 1] = arg[i] end

-- Same helper run.js gives tools (check_syntax.lua): read a text file, or nil. Addon code never sees it in game.
function HARNESS_READ(p)
  local f = io.open(p, "rb")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end

-- harness.lua calls loadfile(path, "t", env) (the 5.2+ form). Lua 5.1's loadfile takes only the
-- path, so give the chunk its environment with setfenv instead.
local rawloadfile = loadfile
function loadfile(path, mode, env)
  local fn, err = rawloadfile(path)
  if fn and env ~= nil then setfenv(fn, env) end
  return fn, err
end

local chunk, err = rawloadfile(script)
if not chunk then
  io.stderr:write("LUA ERROR: " .. tostring(err) .. "\n")
  os.exit(1)
end
local ok, msg = xpcall(chunk, debug.traceback)
if not ok then
  io.stderr:write("LUA ERROR: " .. tostring(msg) .. "\n")
  os.exit(1)
end
