// Demo data for the website prototype: made-up characters, real Ed25519 signatures,
// one of each claim status. node make_site_demo.js  ->  ../website/demo-data.js
const crypto = require("crypto");
const fs = require("fs");
const path = require("path");
const g = JSON.parse(fs.readFileSync(path.join(__dirname, "../website/data.json"), "utf8")).games;

const keys = {};
function who(name) {
  if (!keys[name]) {
    const { publicKey, privateKey } = crypto.generateKeyPairSync("ed25519");
    keys[name] = { priv: privateKey, pk: Buffer.from(publicKey.export({ format: "jwk" }).x, "base64url").toString("hex") };
  }
  return keys[name];
}
const statement = (host, player, lc, lh, bal) => ["BILGEWATER-LEDGER-SIG", host, player, String(lc), lh, String(bal)].join("|");
const sign = (name, text) => crypto.sign(null, Buffer.from(text), who(name).priv).toString("hex");
const lh = () => crypto.randomBytes(32).toString("hex");
const now = Math.floor(Date.now() / 1000), day = 86400, G = 10000;

const claims = [], rebuttals = [], disputes = [];
function claim(player, host, bal, daysAgo, opts = {}) {
  const lc = 40 + claims.length * 7, h = lh();
  let sig = sign(host, statement(host, player, lc, h, bal));
  if (opts.forge) sig = sign(player, statement(host, player, lc, h, bal)); // signed by the player, not the host
  claims.push({ id: player + "/" + host, player, host, lc, lh: h, bal, sig, hostPk: who(opts.forge ? player : host).pk,
    asked: now - daysAgo * day, first: now - (opts.firstAgo ?? daysAgo - 3) * day });
  return { lc, h };
}
function answer(player, host, after, bal) {
  const lc = after + 3, h = lh();
  rebuttals.push({ id: player + "/" + host, lc, lh: h, bal, sig: sign(player, statement(host, player, lc, h, bal)), pk: who(player).pk });
}
function dispute(player, host, after, bal) {
  const lc = after + 2, h = lh();
  disputes.push({ id: player + "/" + host, lc, lh: h, bal, sig: sign(host, statement(host, player, lc, h, bal)), pk: who(host).pk });
}

claim("Sassy-Demo", "Shadyhost-Demo", 850 * G, 9);                               // unpaid
claim("Brix-Demo", "Shadyhost-Demo", 120 * G, 5);                                 // unpaid
const p = claim("Nim-Demo", "Slowpay-Demo", 400 * G, 6); answer("Nim-Demo", "Slowpay-Demo", p.lc, 150 * G); // part paid
const a = claim("Tok-Demo", "Goodhost-Demo", 300 * G, 4); answer("Tok-Demo", "Goodhost-Demo", a.lc, 0);    // answered: paid in full
const d = claim("Grum-Demo", "Mailman-Demo", 200 * G, 5); dispute("Grum-Demo", "Mailman-Demo", d.lc, 0);   // disputed
claim("Pix-Demo", "Newhost-Demo", 75 * G, 3, { firstAgo: 0.3 });                  // pending (seen today)
claim("Liar-Demo", "Goodhost-Demo2", 5000 * G, 8, { forge: true });              // forged: not the host's signature
claim("Zed-Demo", "Stranger-Demo", 90 * G, 4);                                   // unconfirmed: we don't hold the host's key

const pins = Object.entries(keys).filter(([n]) => n !== "Stranger-Demo").map(([name, k]) => ({ name, pk: k.pk, first: now - 30 * day }));
// the forged claim's "host" key on file is the real host's, not the forger's
pins.push({ name: "Goodhost-Demo2", pk: who("Goodhost-Demo2").pk, first: now - 30 * day });
const data = { generated: now, version: "demo", demo: true, games: g, board: { claims, rebuttals, disputes }, keys: pins };
fs.writeFileSync(path.join(__dirname, "../website/demo-data.js"), "window.BILGEWATER_DEMO = " + JSON.stringify(data) + ";\n");
console.log("demo: " + claims.length + " claims, " + rebuttals.length + " answers, " + disputes.length + " disputes");
