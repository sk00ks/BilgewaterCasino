// Runs the test_*.lua suites in parallel and checks each one's output, so a Lua error can't slip by
// (run.js used to exit 0 on one). Used locally and by CI (.github/workflows/tests.yml).
//
// Usage, from tools/:
//   node run_suites.js [--runner lua51|fengari] [-j N] [--shard I/N] [--list] [suite ...]
//     --runner  lua51 (default): `lua5.1 run51.lua`, the game's Lua, needs lua5.1 + LuaBitOp.
//               fengari: `node run.js`, the old harness runner (32-bit integers).
//     -j N      suites at once (default: CPU count).
//     --shard   run only every Nth suite starting at I (1-based), sorted by name: CI splits the
//               suites over N jobs with it.
//     suite     names like test_keys or test_keys.lua; default every test_*.lua here.
// A suite passes when its output has a PASSED line (test_fair.lua: no line, it asserts) and no
// "LUA ERROR". Outputs of failed suites are written to suite-logs/<name>.txt (git-ignored).
"use strict";
const fs = require("fs");
const path = require("path");
const os = require("os");
const { spawn } = require("child_process");

const HERE = __dirname;
const NO_PASSED_LINE = new Set(["test_fair.lua"]); // asserts instead of printing PASSED

let runner = "lua51", jobs = os.cpus().length, shard = null, listOnly = false;
const named = [];
const argv = process.argv.slice(2);
for (let i = 0; i < argv.length; i++) {
  const a = argv[i];
  if (a === "--runner") runner = argv[++i];
  else if (a === "-j") jobs = Math.max(1, parseInt(argv[++i], 10) || 1);
  else if (a === "--shard") {
    const m = /^(\d+)\/(\d+)$/.exec(argv[++i] || "");
    if (!m || +m[1] < 1 || +m[1] > +m[2]) { console.error("bad --shard, want I/N"); process.exit(2); }
    shard = { i: +m[1], n: +m[2] };
  } else if (a === "--list") listOnly = true;
  else named.push(a.endsWith(".lua") ? a : a + ".lua");
}
if (runner !== "lua51" && runner !== "fengari") { console.error("bad --runner, want lua51 or fengari"); process.exit(2); }

let suites = named.length ? named
  : fs.readdirSync(HERE).filter((f) => /^test_.*\.lua$/.test(f)).sort();
for (const s of suites) {
  if (!fs.existsSync(path.join(HERE, s))) { console.error("no such suite: " + s); process.exit(2); }
}
if (shard) suites = suites.filter((_, k) => k % shard.n === shard.i - 1);
if (listOnly) { console.log(suites.join("\n")); process.exit(0); }

const cmd = runner === "lua51" ? ["lua5.1", ["run51.lua"]] : [process.execPath, ["run.js"]];
const logDir = path.join(HERE, "suite-logs");

function runOne(suite) {
  return new Promise((resolve) => {
    const t0 = Date.now();
    const p = spawn(cmd[0], [...cmd[1], suite], { cwd: HERE });
    let out = "";
    p.stdout.on("data", (d) => { out += d; });
    p.stderr.on("data", (d) => { out += d; });
    p.on("error", (e) => { out += "\nLUA ERROR: could not start runner: " + e.message; });
    p.on("close", (code) => {
      const secs = (Date.now() - t0) / 1000;
      const errored = /LUA ERROR/.test(out);
      const passed = NO_PASSED_LINE.has(suite) ? code === 0 : /PASSED/.test(out);
      const ok = passed && !errored && code === 0;
      let why = "";
      if (!ok) {
        why = errored ? (out.match(/LUA ERROR[^\n]*/) || [""])[0]
          : !passed ? "no PASSED line" : "exit code " + code;
        fs.mkdirSync(logDir, { recursive: true });
        fs.writeFileSync(path.join(logDir, suite.replace(/\.lua$/, ".txt")), out);
      }
      resolve({ suite, ok, secs, why });
    });
  });
}

(async () => {
  const t0 = Date.now();
  const queue = suites.slice();
  const results = [];
  async function worker() {
    while (queue.length) {
      const r = await runOne(queue.shift());
      results.push(r);
      console.log(`${r.ok ? "PASS" : "FAIL"}  ${r.suite.padEnd(28)} ${r.secs.toFixed(1).padStart(7)}s${r.ok ? "" : "  " + r.why}`);
    }
  }
  await Promise.all(Array.from({ length: Math.min(jobs, suites.length) }, worker));
  const failed = results.filter((r) => !r.ok);
  const wall = ((Date.now() - t0) / 1000).toFixed(1);
  console.log(`\n${results.length - failed.length}/${results.length} suites passed on ${runner} in ${wall}s`);
  if (failed.length) {
    console.log("FAILED: " + failed.map((r) => r.suite).join(" "));
    console.log("Logs: tools/suite-logs/");
    process.exit(1);
  }
  console.log("ALL SUITES PASSED");
})();
