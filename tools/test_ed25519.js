// Checks GallywixEmporium/Libs/ed25519.lua against Node's own crypto (OpenSSL):
// SHA-512 digests, public keys and signatures must match byte for byte, the
// Lua verifier must accept every real signature and reject altered ones.
// node test_ed25519.js
const crypto = require("crypto");
const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");

const rnd = (n) => crypto.randomBytes(n);
const hex = (b) => Buffer.from(b).toString("hex");
const PKCS8 = Buffer.from("302e020100300506032b657004220420", "hex");

const shaCases = [0, 1, 3, 55, 111, 112, 113, 127, 128, 129, 239, 240, 300].map((n) => {
  const m = rnd(n);
  return { m: hex(m), d: crypto.createHash("sha512").update(m).digest("hex") };
});
shaCases.push({ m: hex(Buffer.from("abc")), d: crypto.createHash("sha512").update("abc").digest("hex") });

const sigCases = [];
// RFC 8032 test 1 (empty message) plus random keys and messages
const seeds = [Buffer.from("9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60", "hex")];
for (let i = 0; i < 11; i++) seeds.push(rnd(32));
seeds.forEach((seed, i) => {
  const priv = crypto.createPrivateKey({ key: Buffer.concat([PKCS8, seed]), format: "der", type: "pkcs8" });
  const pk = crypto.createPublicKey(priv).export({ format: "der", type: "spki" }).subarray(-32);
  const m = i === 0 ? Buffer.alloc(0) : rnd([1, 5, 40, 64, 100, 127, 128, 200, 33, 9, 300][i - 1]);
  sigCases.push({ seed: hex(seed), pk: hex(pk), m: hex(m), sig: hex(crypto.sign(null, m, priv)) });
});
if (sigCases[0].sig !== "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b") {
  throw new Error("Node's own Ed25519 disagrees with RFC 8032 test 1");
}

const luaList = (arr, f) => "{\n" + arr.map((c) => "  { " + f(c) + " },").join("\n") + "\n}";
const lua = `
local ns = {}
assert(loadfile("../GallywixEmporium/Libs/ed25519.lua"))("GallywixEmporium", ns)
local E = ns.Ed25519
local H, X = E.FromHex, E.ToHex
local fails = 0
local function check(ok, what) if not ok then fails = fails + 1 print("  FAIL " .. what) end end

local SHA = ${luaList(shaCases, (c) => `"${c.m}", "${c.d}"`)}
for i, c in ipairs(SHA) do check(X(E.SHA512(H(c[1]))) == c[2], "sha512 of " .. (#c[1] / 2) .. " bytes") end
print(("sha512: %d messages checked"):format(#SHA))

local SIG = ${luaList(sigCases, (c) => `"${c.seed}", "${c.pk}", "${c.m}", "${c.sig}"`)}
local clock = os.clock
local tKey, tSign, tVerify = 0, 0, 0
local t0 = clock()
E.Prepare()
local tPrep = clock() - t0
for i, c in ipairs(SIG) do
  local m = H(c[3])
  t0 = clock()
  local key = E.KeyFromSeed(H(c[1]))
  tKey = tKey + clock() - t0
  check(X(key.pk) == c[2], "public key " .. i)
  t0 = clock()
  local sig = E.Sign(key, m)
  tSign = tSign + clock() - t0
  check(X(sig) == c[4], "signature " .. i .. " (message of " .. #m .. " bytes)")
  t0 = clock()
  check(E.Verify(key.pk, m, H(c[4])), "verify " .. i)
  tVerify = tVerify + clock() - t0
  -- altered message, signature, key: all rejected
  check(not E.Verify(key.pk, m .. "x", H(c[4])), "reject altered message " .. i)
  local bad = H(c[4])
  local k = (i * 7) % 64 + 1
  bad = bad:sub(1, k - 1) .. string.char((bad:byte(k) + 1) % 256) .. bad:sub(k + 1)
  check(not E.Verify(key.pk, m, bad), "reject altered signature " .. i)
  local other = H(SIG[i % #SIG + 1][2])
  check(not E.Verify(other, m, H(c[4])), "reject wrong key " .. i)
end
print(("ed25519: %d keys, signatures and verifications checked, plus 3 forgeries each"):format(#SIG))
local n = #SIG
print(("timing under the test runner (fengari, far slower than WoW): table %.0f ms, key %.0f ms, sign %.0f ms, verify %.0f ms"):format(
  tPrep * 1000, tKey / n * 1000, tSign / n * 1000, tVerify / n * 1000))
if fails > 0 then error(fails .. " ED25519 CHECKS FAILED") end
print("ALL ED25519 TESTS PASSED")
`;
const f = path.join(__dirname, "_ed25519_vectors.lua");
fs.writeFileSync(f, lua);
try {
  process.stdout.write(execFileSync("node", [path.join(__dirname, "run.js"), f], { cwd: __dirname, encoding: "utf8" }));
} catch (e) {
  process.stdout.write((e.stdout || "") + (e.stderr || ""));
  process.exitCode = 1;
} finally {
  fs.unlinkSync(f);
}
