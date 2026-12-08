-- Ed25519 signatures (RFC 8032) in plain Lua 5.1 for WoW, with SHA-512.
-- Built by tools/gen_ed25519.js from tools/ed25519.template.lua: edit the
-- template, not this file.
--
-- The field arithmetic follows TweetNaCl: a number mod 2^255-19 is 16 limbs
-- of 16 bits kept in ordinary Lua numbers (doubles), so every product and sum
-- stays far below 2^53 and nothing is ever rounded. Timing side channels do
-- not matter here (nobody can time another player's client), so this is not
-- constant-time.
--
-- API (keys and signatures are binary strings):
--   key = E.KeyFromSeed(seed32)        key.pk = 32-byte public key
--   sig = E.Sign(key, message)         64 bytes
--   ok  = E.Verify(pk, message, sig)
--   E.SHA512(message)                  64 bytes
local _, ns = ...
ns = ns or {}
local E = {}
ns.Ed25519 = E

local bitlib = bit or bit32
local band, bor, bxor, bnot = bitlib.band, bitlib.bor, bitlib.bxor, bitlib.bnot
local rshift, lshift = bitlib.rshift, bitlib.lshift
local byte, char, rep, concat = string.byte, string.char, string.rep, table.concat
local tunpack = unpack or table.unpack
local U = 4294967296.0

-- floor that keeps doubles as doubles (math.floor is fine in WoW; this form
-- also behaves in the 5.3-based test runner, whose integers are 32-bit)
local function floor(x) return x - x % 1 end

---------------------------------------------------------------- SHA-512
-- 64-bit words are (hi, lo) pairs of unsigned 32-bit numbers.
--@@SHA512_CONSTANTS@@
-- (5.3-based runners read big hex literals as negative; WoW does not)
for _, t in ipairs({ H0H, H0L, KH, KL }) do for i = 1, #t do t[i] = t[i] % U end end

local function rotr(h, l, n)
  if n >= 32 then h, l, n = l, h, n - 32 end
  if n == 0 then return h, l end
  return bor(rshift(h, n), lshift(l, 32 - n)), bor(rshift(l, n), lshift(h, 32 - n))
end

local function shr(h, l, n)
  return rshift(h, n), bor(rshift(l, n), lshift(h, 32 - n))
end

local WH, WL = {}, {}

local function block(st, s, off)
  for t = 0, 15 do
    local b1, b2, b3, b4, b5, b6, b7, b8 = byte(s, off + t * 8 + 1, off + t * 8 + 8)
    WH[t] = ((b1 * 256.0 + b2) * 256 + b3) * 256 + b4
    WL[t] = ((b5 * 256.0 + b6) * 256 + b7) * 256 + b8
  end
  for t = 16, 79 do
    local h, l = WH[t - 15], WL[t - 15]
    local x1h, x1l = rotr(h, l, 1)
    local x2h, x2l = rotr(h, l, 8)
    local x3h, x3l = shr(h, l, 7)
    local s0h, s0l = bxor(x1h, x2h, x3h) % U, bxor(x1l, x2l, x3l) % U
    h, l = WH[t - 2], WL[t - 2]
    x1h, x1l = rotr(h, l, 19)
    x2h, x2l = rotr(h, l, 61)
    x3h, x3l = shr(h, l, 6)
    local s1h, s1l = bxor(x1h, x2h, x3h) % U, bxor(x1l, x2l, x3l) % U
    local lo = WL[t - 16] + s0l + WL[t - 7] + s1l
    local c = lo % U
    WH[t] = (WH[t - 16] + s0h + WH[t - 7] + s1h + (lo - c) / U) % U
    WL[t] = c
  end
  local ah, al, bh, bl, ch, cl, dh, dl = st[1], st[2], st[3], st[4], st[5], st[6], st[7], st[8]
  local eh, el, fh, fl, gh, gl, hh, hl = st[9], st[10], st[11], st[12], st[13], st[14], st[15], st[16]
  for t = 0, 79 do
    local x1h, x1l = rotr(eh, el, 14)
    local x2h, x2l = rotr(eh, el, 18)
    local x3h, x3l = rotr(eh, el, 41)
    local S1h, S1l = bxor(x1h, x2h, x3h) % U, bxor(x1l, x2l, x3l) % U
    local chh = bxor(band(eh, fh), band(bnot(eh), gh)) % U
    local chl = bxor(band(el, fl), band(bnot(el), gl)) % U
    local lo = hl + S1l + chl + KL[t + 1] + WL[t]
    local t1l = lo % U
    local t1h = hh + S1h + chh + KH[t + 1] + WH[t] + (lo - t1l) / U
    x1h, x1l = rotr(ah, al, 28)
    x2h, x2l = rotr(ah, al, 34)
    x3h, x3l = rotr(ah, al, 39)
    local S0h, S0l = bxor(x1h, x2h, x3h) % U, bxor(x1l, x2l, x3l) % U
    local mjh = bxor(band(ah, bh), band(ah, ch), band(bh, ch)) % U
    local mjl = bxor(band(al, bl), band(al, cl), band(bl, cl)) % U
    hh, hl, gh, gl, fh, fl = gh, gl, fh, fl, eh, el
    lo = dl + t1l
    el = lo % U
    eh = (dh + t1h + (lo - el) / U) % U
    dh, dl, ch, cl, bh, bl = ch, cl, bh, bl, ah, al
    lo = t1l + S0l + mjl
    al = lo % U
    ah = (t1h + S0h + mjh + (lo - al) / U) % U
  end
  local v = { ah, al, bh, bl, ch, cl, dh, dl, eh, el, fh, fl, gh, gl, hh, hl }
  for i = 1, 16, 2 do
    local lo = st[i + 1] + v[i + 1]
    st[i + 1] = lo % U
    st[i] = (st[i] + v[i] + (lo - st[i + 1]) / U) % U
  end
end

local function sha512(s)
  local n = #s
  local bits = n * 8
  local len = {}
  for i = 8, 1, -1 do
    len[i] = char(bits % 256)
    bits = floor(bits / 256)
  end
  s = s .. "\128" .. rep("\0", (128 - (n + 17) % 128) % 128 + 8) .. concat(len) -- 16-byte length, top 8 zero
  local st = {}
  for i = 1, 8 do st[2 * i - 1], st[2 * i] = H0H[i], H0L[i] end
  for off = 0, #s - 1, 128 do block(st, s, off) end
  local out = {}
  for i = 1, 16 do
    local w = st[i]
    out[i] = char(floor(w / 16777216) % 256, floor(w / 65536) % 256, floor(w / 256) % 256, w % 256)
  end
  return concat(out)
end
E.SHA512 = sha512

---------------------------------------------------------------- field mod 2^255-19
local function gf(t)
  local o = {}
  for i = 1, 16 do o[i] = (t and t[i] or 0) + 0.0 end
  return o
end
local function copy(o, a) for i = 1, 16 do o[i] = a[i] end return o end
local function A(o, a, b) for i = 1, 16 do o[i] = a[i] + b[i] end end
local function Z(o, a, b) for i = 1, 16 do o[i] = a[i] - b[i] end end

--@@FIELD_MUL@@

--@@CURVE_CONSTANTS@@
local gf0, gf1 = gf(), gf({ 1 })

local function car(o)
  for i = 1, 16 do
    local x = o[i] % 65536
    local c = (o[i] - x) / 65536
    o[i] = x
    if i < 16 then o[i + 1] = o[i + 1] + c else o[1] = o[1] + 38 * c end
  end
end

local function inv(o, i)
  local c = copy({}, i)
  for a = 253, 0, -1 do
    S(c, c)
    if a ~= 2 and a ~= 4 then M(c, c, i) end
  end
  copy(o, c)
end

local function pow2523(o, i)
  local c = copy({}, i)
  for a = 250, 0, -1 do
    S(c, c)
    if a ~= 1 then M(c, c, i) end
  end
  copy(o, c)
end

-- p as limbs, for the final reduction
local PL = { 0xffed, 0xffff, 0xffff, 0xffff, 0xffff, 0xffff, 0xffff, 0xffff,
  0xffff, 0xffff, 0xffff, 0xffff, 0xffff, 0xffff, 0xffff, 0x7fff }

-- fully reduced little-endian bytes (table 1..32)
local function pack(n)
  local t = copy({}, n)
  car(t) car(t) car(t)
  local m = {}
  for _ = 1, 2 do
    local borrow = 0
    for i = 1, 16 do
      local v = t[i] - PL[i] - borrow
      if v < 0 then v, borrow = v + 65536, 1 else borrow = 0 end
      m[i] = v
    end
    if borrow == 0 then copy(t, m) end
  end
  local o = {}
  for i = 1, 16 do
    local lo = t[i] % 256
    o[2 * i - 1], o[2 * i] = lo, (t[i] - lo) / 256
  end
  return o
end

local function unpackField(o, s, at)
  at = at or 0
  for i = 1, 16 do
    local b1, b2 = byte(s, at + 2 * i - 1, at + 2 * i)
    o[i] = b1 + b2 * 256 + 0.0
  end
  o[16] = o[16] % 32768
end

local function par(a) return pack(a)[1] % 2 end
local function neq(a, b)
  local x, y = pack(a), pack(b)
  for i = 1, 32 do if x[i] ~= y[i] then return true end end
  return false
end

---------------------------------------------------------------- points
-- Extended twisted Edwards coordinates {X, Y, Z, T}, x = X/Z, y = Y/Z, xy = T/Z.
local tA, tB, tC, tD, tE, tF, tG, tH = gf(), gf(), gf(), gf(), gf(), gf(), gf(), gf()

local function identity() return { gf(), gf({ 1 }), gf({ 1 }), gf() } end

-- p = 2p   (dbl-2008-hwcd for a = -1, every coordinate negated, which is the same point)
local function dbl(p)
  S(tA, p[1]); S(tB, p[2]); S(tC, p[3]); A(tC, tC, tC)
  A(tE, p[1], p[2]); S(tE, tE); Z(tE, tE, tA); Z(tE, tE, tB)
  A(tH, tA, tB); Z(tG, tB, tA); Z(tF, tC, tG)
  M(p[1], tE, tF); M(p[2], tG, tH); M(p[4], tE, tH); M(p[3], tF, tG)
end

-- p = p + q (or p - q), q in "cached" form {Y+X, Y-X, 2Z, 2dT}
local function addc(p, q, neg)
  Z(tA, p[2], p[1]); M(tA, tA, neg and q[1] or q[2])
  A(tB, p[2], p[1]); M(tB, tB, neg and q[2] or q[1])
  M(tC, p[4], q[4])
  M(tD, p[3], q[3])
  Z(tE, tB, tA); A(tH, tB, tA)
  if neg then A(tF, tD, tC); Z(tG, tD, tC) else Z(tF, tD, tC); A(tG, tD, tC) end
  M(p[1], tE, tF); M(p[2], tG, tH); M(p[4], tE, tH); M(p[3], tF, tG)
end

-- p = p + q (or p - q), q affine {y+x, y-x, 2dxy} (one multiply fewer)
local function madd(p, q, neg)
  Z(tA, p[2], p[1]); M(tA, tA, neg and q[1] or q[2])
  A(tB, p[2], p[1]); M(tB, tB, neg and q[2] or q[1])
  M(tC, p[4], q[3])
  A(tD, p[3], p[3])
  Z(tE, tB, tA); A(tH, tB, tA)
  if neg then A(tF, tD, tC); Z(tG, tD, tC) else Z(tF, tD, tC); A(tG, tD, tC) end
  M(p[1], tE, tF); M(p[2], tG, tH); M(p[4], tE, tH); M(p[3], tF, tG)
end

local function cached(p)
  local q = { gf(), gf(), gf(), gf() }
  A(q[1], p[2], p[1]); Z(q[2], p[2], p[1]); A(q[3], p[3], p[3]); M(q[4], p[4], D2)
  return q
end

local function copyPoint(p) return { copy({}, p[1]), copy({}, p[2]), copy({}, p[3]), copy({}, p[4]) } end

local function encode(p)
  local zi, x, y = gf(), gf(), gf()
  inv(zi, p[3]); M(x, p[1], zi); M(y, p[2], zi)
  local b = pack(y)
  b[32] = b[32] + par(x) * 128
  return char(tunpack(b))
end

-- decode a public key as -A (what verification needs); nil if not a point
local function decodeNeg(s)
  local r = { gf(), gf(), gf({ 1 }), gf() }
  local num, den, den2, den4, den6, t, chk = gf(), gf(), gf(), gf(), gf(), gf(), gf()
  unpackField(r[2], s)
  S(num, r[2]); M(den, num, D); Z(num, num, r[3]); A(den, r[3], den)
  S(den2, den); S(den4, den2); M(den6, den4, den2); M(t, den6, num); M(t, t, den)
  pow2523(t, t); M(t, t, num); M(t, t, den); M(t, t, den); M(r[1], t, den)
  S(chk, r[1]); M(chk, chk, den)
  if neq(chk, num) then M(r[1], r[1], SQRTM1) end
  S(chk, r[1]); M(chk, chk, den)
  if neq(chk, num) then return nil end
  if par(r[1]) == floor(byte(s, 32) / 128) then Z(r[1], gf0, r[1]) end
  M(r[4], r[1], r[2])
  return r
end

---------------------------------------------------------------- scalars
-- 32 bytes (table 1..32, values 0-255, top byte <= 127) -> 64 digits in -8..8
local function recode(a)
  local e = {}
  for i = 0, 31 do
    local v = a[i + 1]
    local l = v % 16
    e[2 * i + 1], e[2 * i + 2] = l, (v - l) / 16
  end
  local carry = 0
  for i = 1, 63 do
    local v = e[i] + carry
    carry = floor((v + 8) / 16)
    e[i] = v - carry * 16
  end
  e[64] = e[64] + carry
  return e
end

-- x: table 0..63 of numbers -> x mod L as bytes (table 1..32). TweetNaCl's modL.
local function modL(x)
  for i = 63, 32, -1 do
    local carry = 0
    local j = i - 32
    while j < i - 12 do
      x[j] = x[j] + carry - 16 * x[i] * LB[j - (i - 32)]
      carry = floor((x[j] + 128) / 256)
      x[j] = x[j] - carry * 256
      j = j + 1
    end
    x[j] = x[j] + carry
    x[i] = 0
  end
  local carry = 0
  for j = 0, 31 do
    x[j] = x[j] + carry - floor(x[31] / 16) * LB[j]
    carry = floor(x[j] / 256)
    x[j] = x[j] % 256
  end
  for j = 0, 31 do x[j] = x[j] - carry * LB[j] end
  x[32] = 0
  local r = {}
  for i = 0, 31 do
    x[i + 1] = x[i + 1] + floor(x[i] / 256)
    r[i + 1] = x[i] % 256
  end
  return r
end

local function reduce(h) -- 64-byte string
  local x = {}
  for i = 0, 63 do x[i] = byte(h, i + 1) + 0.0 end
  return modL(x)
end

---------------------------------------------------------------- base point table
-- BASE[w][j] = j * 16^(w-1) * B for j = 1..8, affine {y+x, y-x, 2dxy}.
-- Built on first use: 512 points, one shared inversion.
local BASE

local function buildBase()
  local P = { copy({}, BX), copy({}, BY), gf({ 1 }), gf() }
  M(P[4], BX, BY)
  local pts = {}
  for w = 1, 64 do
    local c = cached(P)
    local Q = copyPoint(P)
    pts[#pts + 1] = copyPoint(Q)
    for _ = 2, 8 do
      addc(Q, c)
      pts[#pts + 1] = copyPoint(Q)
    end
    dbl(P) dbl(P) dbl(P) dbl(P)
  end
  -- batch inversion of every Z
  local n = #pts
  local acc = {}
  acc[0] = gf({ 1 })
  for k = 1, n do acc[k] = gf(); M(acc[k], acc[k - 1], pts[k][3]) end
  local iv = gf()
  inv(iv, acc[n])
  BASE = {}
  local zi, x, y = gf(), gf(), gf()
  for k = n, 1, -1 do
    M(zi, iv, acc[k - 1])
    M(iv, iv, pts[k][3])
    M(x, pts[k][1], zi); M(y, pts[k][2], zi)
    local q = { gf(), gf(), gf() }
    A(q[1], y, x); Z(q[2], y, x); M(q[3], x, y); M(q[3], q[3], D2)
    local w, j = floor((k - 1) / 8) + 1, (k - 1) % 8 + 1
    BASE[w] = BASE[w] or {}
    BASE[w][j] = q
  end
end
E.Prepare = function() if not BASE then buildBase() end end

-- p = p + a*B (a: bytes table, top byte <= 127)
local function addBaseMul(p, a)
  if not BASE then buildBase() end
  local e = recode(a)
  for w = 1, 64 do
    local d = e[w]
    if d > 0 then madd(p, BASE[w][d], false) elseif d < 0 then madd(p, BASE[w][-d], true) end
  end
  return p
end

-- h * P (h: bytes table < L)
local function varMul(P, h)
  local tbl = { cached(P) }
  local Q = copyPoint(P)
  for j = 2, 8 do addc(Q, tbl[1]); tbl[j] = cached(Q) end
  local e = recode(h)
  local o = identity()
  for w = 64, 1, -1 do
    if w < 64 then dbl(o) dbl(o) dbl(o) dbl(o) end
    local d = e[w]
    if d > 0 then addc(o, tbl[d], false) elseif d < 0 then addc(o, tbl[-d], true) end
  end
  return o
end

---------------------------------------------------------------- the API
local function bytesOf(s, i, j) local t = { byte(s, i, j) } return t end

function E.KeyFromSeed(seed)
  assert(type(seed) == "string" and #seed == 32, "seed must be 32 bytes")
  local d = sha512(seed)
  local a = bytesOf(d, 1, 32)
  a[1] = a[1] - a[1] % 8
  a[32] = a[32] % 64 + 64
  for i = 1, 32 do a[i] = a[i] + 0.0 end
  return { a = a, prefix = d:sub(33, 64), pk = encode(addBaseMul(identity(), a)) }
end

function E.Sign(key, m)
  local r = reduce(sha512(key.prefix .. m))
  local R = encode(addBaseMul(identity(), r))
  local h = reduce(sha512(R .. key.pk .. m))
  local x, a = {}, key.a
  for i = 0, 63 do x[i] = 0.0 end
  for i = 0, 31 do x[i] = r[i + 1] end
  for i = 0, 31 do
    local hi = h[i + 1]
    for j = 0, 31 do x[i + j] = x[i + j] + hi * a[j + 1] end
  end
  local s = modL(x)
  return R .. char(tunpack(s))
end

-- S must be below L, or one message could have many valid signatures
local function belowL(sig)
  for i = 31, 0, -1 do
    local b = byte(sig, 33 + i)
    if b < LB[i] then return true elseif b > LB[i] then return false end
  end
  return false
end

function E.Verify(pk, m, sig)
  if type(pk) ~= "string" or #pk ~= 32 or type(sig) ~= "string" or #sig ~= 64 then return false end
  if not belowL(sig) then return false end
  local negA = decodeNeg(pk)
  if not negA then return false end
  local R = sig:sub(1, 32)
  local h = reduce(sha512(R .. pk .. m))
  local s = bytesOf(sig, 33, 64)
  local p = addBaseMul(varMul(negA, h), s)
  return encode(p) == R
end

function E.ToHex(s) return (s:gsub(".", function(c) return ("%02x"):format(byte(c)) end)) end
function E.FromHex(h) return (h:gsub("%x%x", function(x) return char(tonumber(x, 16)) end)) end

return E
