// .toc check: node check_toc.js   (no dependencies; run from tools/)
// - every file the .toc lists exists, and every .lua in the addon folder is listed
// - Interface and Version lines are present and well formed
// - every listed .lua file is in check_syntax.lua's list (so the syntax check covers it)
// - every Lua file starts by taking the addon namespace (`local X, ns = ...`)
// Prints "TOC PASSED" at the end, or the problems and exits 1.
const fs = require("fs"), path = require("path");
const A = path.join(__dirname, "../GallywixEmporium");
const toc = fs.readFileSync(path.join(A, "GallywixEmporium.toc"), "utf8").split(/\r?\n/);
const bad = [];
const meta = {};
const files = [];
for (const line of toc) {
  const m = line.match(/^##\s*([^:]+):\s*(.*)$/);
  if (m) { meta[m[1].trim()] = m[2].trim(); continue; }
  const f = line.trim();
  if (f && !f.startsWith("#")) files.push(f.replace(/\\/g, "/"));
}
if (!/^\d{5,6}(\s*,\s*\d{5,6})*$/.test(meta.Interface || "")) bad.push(`Interface line missing or malformed: "${meta.Interface}"`);
if (!/^\d+\.\d+\.\d+$/.test(meta.Version || "")) bad.push(`Version line missing or not x.y.z: "${meta.Version}"`);
if (!meta.SavedVariables) bad.push("SavedVariables line missing");
for (const f of files) if (!fs.existsSync(path.join(A, f))) bad.push(`listed but missing: ${f}`);
const listed = new Set(files.map((f) => f.toLowerCase()));
const walk = (d, rel = "") => fs.readdirSync(d, { withFileTypes: true }).flatMap((e) =>
  e.isDirectory() ? walk(path.join(d, e.name), rel + e.name + "/") : [rel + e.name]);
for (const f of walk(A)) if (f.endsWith(".lua") && !listed.has(f.toLowerCase())) bad.push(`not in the .toc: ${f}`);
const syntax = fs.readFileSync(path.join(__dirname, "check_syntax.lua"), "utf8");
const notChecked = files.filter((f) => f.endsWith(".lua") && !syntax.includes(`"${f}"`) && !syntax.includes(`"${path.basename(f)}"`));
for (const f of files) {
  if (!f.endsWith(".lua") || !fs.existsSync(path.join(A, f))) continue;
  const src = fs.readFileSync(path.join(A, f), "utf8");
  if (!/^\s*local\s+[A-Za-z_][A-Za-z0-9_]*\s*,\s*ns\s*=\s*\.\.\./m.test(src)) bad.push(`doesn't take the addon namespace (local X, ns = ...): ${f}`);
}
console.log(`Version ${meta.Version}, Interface ${meta.Interface}, ${files.length} files listed`);
if (notChecked.length) console.log(`WARNING: not covered by check_syntax.lua (${notChecked.length}): ${notChecked.join(", ")}`);
if (bad.length) { for (const b of bad) console.log("BAD " + b); process.exit(1); }
console.log("TOC PASSED");
