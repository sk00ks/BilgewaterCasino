// Polish audit: every machine against the minimum standard.
const fs = require("fs"), path = require("path");
const A = path.join(__dirname, "../BilgewaterCasino"), T = __dirname;
const rd = (f) => { try { return fs.readFileSync(path.join(A, f), "utf8"); } catch { return ""; } };
const ui = rd("UI.lua"), voices = rd("Voices.lua"), readme = rd("README.md"), models = rd("Models.lua");
const listfile = process.argv[2] ? fs.readFileSync(process.argv[2], "utf8").toLowerCase() : "";
const media = new Set(fs.readdirSync(path.join(A, "Media")));
const games = [
  ["kettles", "", "Engine.lua", "UI.lua", "sim_2m", "test_session"],
  ["wolves", "Wolf"], ["worgen", "Worgen"], ["faire", "Faire"], ["bass", "Bass"], ["heist", "Heist"], ["crew", "Crew"],
  ["anubis", "Anubis"], ["boars", "Boar"], ["murlocs", "Fish"], ["winds", "Winds"], ["treats", "Treats"], ["wanted", "Wanted"], ["booty", "Booty"], ["onyxia", "Onyxia"], ["kodo", "Kodo"], ["azshara", "Azshara"], ["vault", "Vault"], ["roulette", "Roulette"], ["keno", "Keno"], ["dice", "Dice"], ["blackjack", "Blackjack"], ["firelands", "Firelands"], ["smokywood", "Smokywood"], ["lunar", "Lunar"], ["plinko", "Plinko"], ["arena", "Arena"], ["pit", "Pit"],
];
function block(src, key) {
  const i = src.indexOf(`\n  ${key} = {`); if (i < 0) return "";
  let d = 0, j = src.indexOf("{", i);
  for (let k = j; k < src.length; k++) { if (src[k] === "{") d++; else if (src[k] === "}") { d--; if (!d) return src.slice(i, k + 1); } }
  return "";
}
const skinsSrc = ui.slice(ui.indexOf("local SKINS = {"));
const themeSrc = voices.slice(voices.indexOf("local THEME"));
const rows = [], backdrops = [], fallbacks = [], todo = [], fxUse = {};
const MACHINE_TABLE = new Set([...ui.matchAll(/\{ id = "(\w+)"[^}]*table = true/g)].map((m) => m[1]));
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
    // path, alt, alt2: the first one the client has is shown (UI:ApplySkin)
    const blp = (q) => q.split(String.fromCharCode(92)).filter(Boolean).join("/").toLowerCase() + ".blp";
    const chain = [art[1], ...["alt", "alt2"].map((k) => (sk.match(new RegExp(k + ' = "([^"]+LoadScreen[^"]*)"')) || [])[1]).filter(Boolean)];
    backdrops.push([id, chain.map((q) => q.replace(/^.*\\/, ""))]);
    if (!listfile) r.backdrop = "set";
    else {
      const hit = chain.find((q) => listfile.includes(";" + blp(q)));
      r.backdrop = hit === chain[0] ? "ok" : hit ? "ok" : "NOT IN CLIENT " + chain.map(blp).join(", ");
      if (hit && hit !== chain[0]) fallbacks.push(id + " backdrop falls back to " + hit.replace(/^.*\\/, ""));
    }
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
  // win models (Models.lua): every machine names its bonus spell effect
  r.winModels = new RegExp(`\n  ${id} = \{ fx = "\\w+"`).test(models) ? "ok" : "none";
  // the polish standard (docs: "The standard every game meets")
  r.burst = /burst = "\w+"/.test(sk) ? "ok" : "none";
  if (name && MACHINE_TABLE.has(id)) r.loseCue = /\n    lose = \{/.test(vb) ? "ok" : "none";
  const gm = models.match(new RegExp(`\n  ${id} = \{ fx = "(\\w+)",(?: ladder = "\\w+",)? mascot = npc\\(\\{ ([\\d, ]+) \\}`));
  if (gm) {
    fxUse[gm[1]] = (fxUse[gm[1]] || []).concat(id);
    if (gm[2].split(",").length < 2) todo.push(`${id}: NPC has no fallback display ID`);
  }
  for (const c of ["hello", "feature", "bigwin", "bye"]) {
    const m = vb.match(new RegExp(`\n    ${c} = \\{\\s*\\{([^}]*)\\}`));
    const n = m ? (m[1].match(/\d{5,}/g) || []).length : 0;
    if (n < 3) todo.push(`${id}: voice "${c}" has ${n} line(s) in its first group (standard: 3)`);
  }
  const th = themeSrc.match(new RegExp(`\n  ${id} = \\{([^\\n]*)`));
  const nth = th ? (th[1].match(/\w+ = \{ "/g) || []).length : 0;
  if (nth < 3) todo.push(`${id}: ${nth} theme sound cue(s) (standard: 3)`);
  if (art && !/ alt = "/.test(sk)) todo.push(`${id}: no fallback backdrop`);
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

// Symbol icons: a game whose symbols share a first-choice icon can't be told apart on the
// reels; the same icon under different names in different games reads as a copy-paste.
// Backdrops: the same loading screen as another game's first choice (or a bare continent map).
const symRe = /sym\("([^"]+)",\s*"([^"]+)"/g, byIcon = {}, notes = [];
for (const [id, name, eng] of games) {
  const src = rd(eng || name + "Engine.lua"), seen = {};
  for (const m of src.matchAll(symRe)) {
    const [, nm, icon] = m, key = icon.toLowerCase();
    if (seen[key] && seen[key] !== nm) notes.push(`${id}: "${seen[key]}" and "${nm}" share ${icon}`);
    seen[key] = seen[key] || nm;
    (byIcon[key] = byIcon[key] || []).push([id, nm, icon]);
  }
}
const cross = Object.values(byIcon).filter((l) => new Set(l.map((x) => x[1])).size > 1 && new Set(l.map((x) => x[0])).size > 1);
const firstArt = {};
for (const [id, chain] of backdrops) (firstArt[chain[0]] = firstArt[chain[0]] || []).push(id);
const sharedArt = Object.entries(firstArt).filter(([, ids]) => ids.length > 1);
const bareArt = backdrops.filter(([, c]) => /^LoadScreen(Kalimdor|EasternKingdom)$/i.test(c[0])).map(([id]) => id);
console.log("\nIcons and backdrops (warnings, not failures):");
for (const n of notes) console.log("  SAME ICON IN ONE GAME  " + n);
for (const l of cross) console.log("  SAME ICON, OTHER NAME  " + l[0][2] + ": " + l.map((x) => x[0] + " " + x[1]).join(", "));
for (const [p, ids] of sharedArt) console.log("  SHARED BACKDROP  " + p + ": " + ids.join(", "));
if (bareArt.length) console.log("  CONTINENT MAP AS FIRST BACKDROP  " + bareArt.join(", "));
for (const f of fallbacks) console.log("  " + f);
if (!notes.length && !cross.length && !sharedArt.length && !bareArt.length) console.log("  none");

// The polish standard's open items: warnings until new client IDs are found and checked.
for (const [fx, ids] of Object.entries(fxUse)) if (ids.length > 1) todo.push(`bonus effect "${fx}" shared by ${ids.join(", ")}`);
console.log(`\nPolish standard, open items (${todo.length}; warnings, not failures):`);
for (const t of todo) console.log("  " + t);
if (!todo.length) console.log("  none");
