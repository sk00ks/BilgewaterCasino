// Website upload (Phase 5). Runs on the owner's PC only.
//
//   node upload_site.js                 export once (and deploy, if a deploy command is set)
//   node upload_site.js --watch         keep running: export (and deploy) whenever WoW saves
//
// WoW writes the addon's saved data only on /reload or logout, so that's when the site
// updates. Settings come from upload_site.config.json next to this script (made on first
// run, edit it once):
//   { "savedVariables": "<full path to WTF\\Account\\...\\SavedVariables\\BilgewaterCasino.lua>",
//     "deploy": "" }
// "deploy" is the command that publishes the website folder, for example
//   "npx wrangler pages deploy . --project-name bilgewater"  (Cloudflare Pages), or
//   "git add -A && git commit -m update && git push"        (GitHub Pages, website is a git repo)
// It runs inside the website folder. Leave it empty to only rebuild data.json locally.
// The saved-data path is never printed (it contains the account folder name).
const fs = require("fs");
const path = require("path");
const { spawnSync } = require("child_process");

const CONFIG = path.join(__dirname, "upload_site.config.json");
const SITE = path.join(__dirname, "../website");
const watch = process.argv.includes("--watch");

if (!fs.existsSync(CONFIG)) {
  fs.writeFileSync(CONFIG, JSON.stringify({ savedVariables: "", deploy: "" }, null, 2) + "\n");
  console.log("Made upload_site.config.json. Put the path to your BilgewaterCasino.lua saved data in it (and a deploy command if you want one), then run this again.");
  process.exit(0);
}
const cfg = JSON.parse(fs.readFileSync(CONFIG, "utf8"));
const sv = cfg.savedVariables || process.env.GK_SAVED_VARIABLES || "";
if (!sv || !fs.existsSync(sv)) {
  console.error("The saved-data file in upload_site.config.json wasn't found. Check the path (WTF\\Account\\<account>\\SavedVariables\\BilgewaterCasino.lua).");
  process.exit(1);
}

function stamp() { return new Date().toISOString().replace("T", " ").slice(0, 19); }

function once() {
  const r = spawnSync(process.execPath, [path.join(__dirname, "export_site.js"), sv], { encoding: "utf8" });
  if (r.status !== 0) {
    console.error(`${stamp()}  export failed:\n${(r.stderr || r.stdout || "").replace(sv, "<saved data>")}`);
    return false;
  }
  console.log(`${stamp()}  ${r.stdout.trim().replace(sv, "<saved data>")}`);
  if (!cfg.deploy) {
    console.log(`${stamp()}  no deploy command set: website/data.json is updated locally only.`);
    return true;
  }
  const d = spawnSync(cfg.deploy, { cwd: SITE, shell: true, encoding: "utf8" });
  if (d.status !== 0) {
    console.error(`${stamp()}  deploy failed (exit ${d.status}):\n${d.stderr || d.stdout}`);
    return false;
  }
  console.log(`${stamp()}  deployed.`);
  return true;
}

const ok = once();
if (!watch) process.exit(ok ? 0 : 1);

console.log("Watching for WoW to save (on /reload or logout). Ctrl+C to stop.");
let last = fs.statSync(sv).mtimeMs;
let timer = null;
fs.watchFile(sv, { interval: 5000 }, (cur) => {
  if (cur.mtimeMs === last) return;
  last = cur.mtimeMs;
  clearTimeout(timer);
  timer = setTimeout(once, 3000); // let WoW finish writing
});
