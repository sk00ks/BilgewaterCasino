// Polish audit: every machine against the minimum standard.
const fs = require("fs"), path = require("path");
const A = path.join(__dirname, "../GallywixEmporium"), T = __dirname;
const rd = (f) => { try { return fs.readFileSync(path.join(A, f), "utf8"); } catch { return ""; } };
const ui = rd("UI.lua"), voices = rd("Voices.lua"), readme = rd("README.md");
const listfile = process.argv[2] ? fs.readFileSync(process.argv[2], "utf8").toLowerCase() : "";
const media = new Set(fs.readdirSync(path.join(A, "Media")));
const games = [
  ["kettles", "", "Engine.lua", "UI.lua", "sim_2m", "test_session"],
  ["wolves", "Wolf"], ["worgen", "Worgen"], ["faire", "Faire"], ["bass", "Bass"], ["heist", "Heist"], ["crew", "Crew"],
  ["anubis", "Anubis"], ["boars", "Boar"], ["murlocs", "Fish"], ["winds", "Winds"], ["treats", "Treats"], ["wanted", "Wanted"], ["booty", "Booty"], ["onyxia", "Onyxia"], ["kodo", "Kodo"], ["azshara", "Azshara"], ["vault", "Vault"], ["roulette", "Roulette"], ["keno", "Keno"], ["dice", "Dice"], ["blackjack", "Blackjack"], ["firelands", "Firelands"], ["smokywood", "Smokywood"], ["lunar", "Lunar"], ["plinko", "Plinko"], ["arena", "Arena"],
];
function block(src, key) {
  const i = src.indexOf(`\n  ${key} = {`); if (i < 0) return "";
  let d = 0, j = src.indexOf("{", i);
  for (let k = j; k < src.length; k++) { if (src[k] === "{") d++; else if (src[k] === "}") { d--; if (!d) return src.slice(i, k + 1); } }
  return "";
}
const skinsSrc = ui.slice(ui.indexOf("local SKINS = {"));
const themeSrc = voices.slice(voices.indexOf("local THEME"));
const rows = [];
for (const [id, name] of games) {
  const sk = block(skinsSrc, id);
  const uiFile = name ? rd(name + "UI.lua") : ui;
  const vb = block(voices, id);
  const r = { game: id };
  const tex = (k) => { const m = sk.match(new RegExp(k + ' = "([^"]+)"')); return m && media.has(m[1] + ".tga") ? "ok" : (m ? "MISSING " + m[1] : "none"); };
  r.cabinet = tex("cabinet"); r.panel = tex("panel"); r.led = tex("led"); r.tile = tex("tile"); r.spin = tex("spin");
  r.emblem = /emblem = /.test(sk) ? "ok" : "none";
  r.ambient = (sk.match(/ambient = "(\w+)"/) || [, "none"])[1];
  const art = sk.match(/art = \{ path = "([^"]+)"/);
  if (!art) r.backdrop = "NONE";
  else {
    const p = art[1].split(String.fromCharCode(92)).filter(Boolean).join("/").toLowerCase() + ".blp";
    r.backdrop = !listfile ? "set" : listfile.includes(";" + p) ? "ok" : "NOT IN CLIENT " + p;
  }
  r.marquee = new RegExp(`\n  ${id} = \{ top =`).test(ui) ? "ok" : "none";
  const cues = ["hello", "feature", "bigwin", "bye"].filter((c) => !new RegExp(`\n    ${c} = \{`).test(vb));
  r.voices = !vb ? "NONE" : cues.length ? "missing " + cues.join("/") : "ok";
  r.theme = new RegExp(`\n  ${id} = \{`).test(themeSrc) ? "ok" : "none";
  const has = (re) => re.test(uiFile);
  r.anticipation = has(/"anticipation"/) ? "ok" : "none";
  r.overlays = has(/ShowOverlay/) ? "ok" : "none";
  r.voiceCalls = (uiFile.match(/FX\.(Voice|Sfx)\(/g) || []).length;
  r.shake = has(/FX\.Shake/) ? "ok" : "none";
  r.paytable = has(/Paytable/) ? "ok" : "none";
  const sim = fs.readdirSync(T).find((f) => f === `sim_${name.toLowerCase()}.lua` || (id === "kettles" && f === "sim.lua"));
  r.sim = sim || rd("../tools/sim_tables.lua").includes(name + "Engine.lua") ? "ok" : "none";
  const quick = fs.readdirSync(T).find((f) => f.startsWith("test_") && f.includes(name.toLowerCase() || "kettles") && f.endsWith(".lua"));
  r.test = quick || (rd("../tools/test_tables_quick.lua").includes(`SetGame("${id}")`) ? "test_tables_quick.lua" : null) || (rd("../tools/test_session.lua").includes(`"${id}"`) ? "session" : "none");
  rows.push(r);
}
const keys = Object.keys(rows[0]);
for (const r of rows) {
  const bad = keys.filter((k) => k !== "game" && k !== "voiceCalls" && k !== "ambient" && k !== "test" && !/^(ok|set)$/.test(String(r[k])));
  console.log(`${r.game.padEnd(8)} amb=${r.ambient.padEnd(8)} voiceCalls=${String(r.voiceCalls).padEnd(3)} test=${r.test}`);
  console.log("         " + (bad.length ? bad.map((k) => `${k}: ${r[k]}`).join(" | ") : "all checks ok"));
}
