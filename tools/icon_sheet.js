// Builds icon_sheet.html from icons.tsv: every symbol's name beside its icon choices,
// so mismatches are easy to spot. node icon_sheet.js [game]
const fs = require("fs");
const only = process.argv[2];
const rows = fs.readFileSync(__dirname + "/icons.tsv", "utf8").trim().split(/\r?\n/).map((l) => l.split("\t"));
const esc = (s) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;");
let html = `<!DOCTYPE html><meta charset="utf-8"><title>Icon audit</title><style>
body{background:#16121a;color:#eee;font:13px Segoe UI,sans-serif;margin:12px}
h2{margin:18px 0 6px;color:#ffd060;font-size:16px}
.r{display:flex;align-items:center;gap:10px;padding:3px 0;border-bottom:1px solid #2a2430}
.n{width:230px}.n small{color:#888;display:block}
figure{margin:0;text-align:center;width:76px}figure img{width:48px;height:48px;border:1px solid #444;background:#000}
figure:first-child img{border:2px solid #ffd060}figcaption{font-size:9px;color:#aaa;word-break:break-all}
</style>`;
let game = null;
for (const [g, tbl, key, name, icons] of rows) {
  if (only && g !== only) continue;
  if (g !== game) { html += `<h2>${esc(g)}</h2>`; game = g; }
  const figs = icons.split("|").map((i) =>
    `<figure><img src="https://wow.zamimg.com/images/wow/icons/large/${i.toLowerCase()}.jpg" alt="missing"><figcaption>${esc(i)}</figcaption></figure>`).join("");
  html += `<div class="r" id="${g}-${tbl}-${key}"><div class="n">${esc(name)}<small>${esc(tbl)} ${esc(key)}</small></div><div class="r" style="border:0">${figs}</div></div>`;
}
fs.writeFileSync(__dirname + "/icon_sheet.html", html);
console.log("wrote icon_sheet.html");
