// Website export (Phase 5): node export_site.js [SavedVariables\BilgewaterCasino.lua] [out.json]
// Runs export_site.lua under fengari with the files read here (fengari has no io.open).
// Default output: ../website/data.json. Runs on the owner's PC only; nothing is uploaded.
const fs = require("fs");
const path = require("path");
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require("fengari");
const sv = process.argv[2] || "";
const out = process.argv[3] || path.join(__dirname, "../website/data.json");
const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
function setGlobal(name, value) { lua.lua_pushstring(L, to_luastring(value)); lua.lua_setglobal(L, to_luastring(name)); }
setGlobal("SV_SRC", sv ? fs.readFileSync(sv, "latin1") : "");
setGlobal("TOC_SRC", fs.readFileSync(path.join(__dirname, "../BilgewaterCasino/BilgewaterCasino.toc"), "utf8"));
for (const f of fs.readdirSync(path.join(__dirname, "../BilgewaterCasino")).filter((f) => f.endsWith("Engine.lua"))) {
  setGlobal("ENGINE_" + f.replace(".lua", ""), fs.readFileSync(path.join(__dirname, "../BilgewaterCasino", f), "utf8"));
}
let json = "";
lua.lua_pushjsfunction(L, (Ls) => { json += to_jsstring(lauxlib.luaL_checkstring(Ls, 1)); return 0; });
lua.lua_setglobal(L, to_luastring("EMIT"));
process.chdir(__dirname);
if (lauxlib.luaL_loadfile(L, to_luastring("export_site.lua")) !== lua.LUA_OK || lua.lua_pcall(L, 0, 0, 0) !== lua.LUA_OK) {
  console.error("LUA ERROR:", to_jsstring(lua.lua_tostring(L, -1)));
  process.exit(1);
}
fs.mkdirSync(path.dirname(out), { recursive: true });
fs.writeFileSync(out, json);
// data.js too, so the site also opens straight from disk (file:// pages can't fetch)
fs.writeFileSync(out.replace(/\.json$/, ".js"), "window.BILGEWATER_DATA = " + json + ";\n");
const d = JSON.parse(json);
console.log("Note: the debt board in this file lists character names next to what they owe. If you publish the website, that list is public.");
console.log(`${out}: v${d.version}, ${d.games.length} games, ${d.board.claims.length} claims, ${d.board.rebuttals.length} answers, ${d.board.disputes.length} disputes, ${d.keys.length} keys, ${(d.history || []).length} archived records`);
