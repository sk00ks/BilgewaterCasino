// Runs sim_booty.lua on many cores at once (different seeds) and adds the results up.
// node par_booty.js <procs> <spins each> <buys each> <modes> [KEY=VALUE ...]
const { spawn } = require("child_process");
const [procs, spins, buys, modes, ...tune] = process.argv.slice(2);
const P = Number(procs) || 8;
const agg = {};
let left = P;
for (let i = 0; i < P; i++) {
  const seed = 1000 + i * 7919 + Math.floor(Math.random() * 100000);
  const ch = spawn(process.execPath, ["run.js", "sim_booty.lua", spins, String(seed), buys, modes, ...tune], { cwd: __dirname });
  let out = "";
  ch.stdout.on("data", (d) => (out += d));
  ch.stderr.on("data", (d) => process.stderr.write(d));
  ch.on("close", () => {
    for (const line of out.split(/\r?\n/)) {
      const p = line.trim().split(/\s+/);
      if (p[0] !== "RAW") continue;
      const k = p[1];
      const a = (agg[k] = agg[k] || { n: 0, sum: 0, sq: 0, hits: 0, nb: 0, bonus: 0, base: 0, wreck: 0, cost: 1 });
      a.n += +p[2]; a.sum += +p[3]; a.sq += +p[4]; a.hits += +p[5];
      if (k === "base") { a.nb += +p[6]; a.bonus += +p[7]; a.base += +p[8]; a.wreck += +p[9]; } else a.cost = +p[6];
    }
    if (--left === 0) report();
  });
}
function report() {
  console.log("tune:", tune.join(" ") || "(engine values)");
  for (const [k, a] of Object.entries(agg)) {
    const avg = a.sum / a.n;
    const sd = Math.sqrt(Math.max(0, a.sq / a.n - avg * avg));
    const ci = (1.96 * sd) / Math.sqrt(a.n);
    if (k === "base") {
      console.log(`base   ${a.n} spins  RTP ${(avg * 100).toFixed(2)}% +/- ${(ci * 100).toFixed(2)}  hit ${(a.hits / a.n * 100).toFixed(2)}%  ` +
        `base ${(a.base / a.n * 100).toFixed(2)}%  bonus ${(a.bonus / a.n * 100).toFixed(2)}%  1 in ${(a.n / a.nb).toFixed(0)}  ` +
        `avg bonus ${(a.bonus / a.nb).toFixed(1)}x  wreck 1 in ${a.wreck ? (a.n / a.wreck).toFixed(0) : "-"}`);
    } else {
      console.log(`${k.padEnd(8)} ${a.n} buys  avg ${avg.toFixed(2)}x  RTP ${(avg / a.cost * 100).toFixed(2)}% +/- ${(ci / a.cost * 100).toFixed(2)}`);
    }
  }
}
