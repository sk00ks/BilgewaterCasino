// Lua 5.1 compiler limits the Fengari harness can't see.
// WoW's Lua 5.1 refuses to load a file where one function uses more than 60 upvalues
// (outer locals it refers to); Fengari is Lua 5.3, which allows 255, so the harness
// happily runs a file the game won't load. This compiles every addon file with Fengari
// and counts each function's upvalues itself (leaving out 5.3's own _ENV).
//   node check_limits.js            prints LIMITS PASSED, or each function over the limit
const fs = require("fs");
const path = require("path");
const { lua, lauxlib, to_luastring } = require("fengari");

const MAX_UPVALUES = 60 // LUAI_MAXUPVALUES in Lua 5.1
const WARN_AT = 55
const dir = path.join(__dirname, "..", "GallywixEmporium");
const files = fs.readdirSync(dir).filter((f) => f.endsWith(".lua")).map((f) => path.join(dir, f))
  .concat(fs.readdirSync(path.join(dir, "Libs")).filter((f) => f.endsWith(".lua")).map((f) => path.join(dir, "Libs", f)));

let bad = 0, near = 0, checked = 0, most = 0, mostAt = "";
for (const file of files) {
  const L = lauxlib.luaL_newstate();
  const src = fs.readFileSync(file);
  const rel = path.relative(path.join(__dirname, ".."), file);
  if (lauxlib.luaL_loadbuffer(L, src, null, to_luastring("@" + rel)) !== lua.LUA_OK) {
    console.log("LOAD ERROR " + lua.lua_tojsstring(L, -1));
    bad++;
    continue;
  }
  const walk = (p) => {
    checked++;
    const n = p.upvalues.filter((u) => !u.name || String.fromCharCode(...u.name.realstring || u.name) !== "_ENV").length;
    if (n > most) { most = n; mostAt = `${rel}:${p.linedefined}`; }
    if (n > MAX_UPVALUES) {
      console.log(`${rel}:${p.linedefined} function has ${n} upvalues (Lua 5.1 allows ${MAX_UPVALUES}): the game won't load this file`);
      bad++;
    } else if (n >= WARN_AT) {
      console.log(`warning ${rel}:${p.linedefined} function has ${n} upvalues (limit ${MAX_UPVALUES})`);
      near++;
    }
    p.p.forEach(walk);
  };
  walk(L.stack[L.top - 1].value.p);
}
console.log(`${checked} functions in ${files.length} files; most upvalues ${most} (${mostAt}); ${near} near the limit`);
console.log(bad ? `LIMITS FAILED (${bad})` : "LIMITS PASSED");
process.exitCode = bad ? 1 : 0;
