// Table-game media: textures (.tga) and sound effects (.ogg via ffmpeg) for
// Roulette, Keno, Dice and Blackjack. Separate from make_media.js so re-running
// it never changes the slots' files.   node make_table_media.js
const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");
const OUT = path.join(__dirname, "../BilgewaterCasino/media");

// ---------------------------------------------------------------- helpers
const clamp = (x, a = 0, b = 1) => Math.max(a, Math.min(b, x));
const mix = (a, b, t) => a + (b - a) * t;
const smooth = (e0, e1, x) => { const t = clamp((x - e0) / (e1 - e0)); return t * t * (3 - 2 * t); };
const mixc = (c1, c2, t) => [mix(c1[0], c2[0], t), mix(c1[1], c2[1], t), mix(c1[2], c2[2], t)];
const hex = (h) => [parseInt(h.slice(1, 3), 16) / 255, parseInt(h.slice(3, 5), 16) / 255, parseInt(h.slice(5, 7), 16) / 255];

// fn(u, v) -> [r, g, b, a], u,v in 0..1 (v down), 3x3 supersampled; top-left origin
function tga(name, w, h, fn) {
  const buf = Buffer.alloc(18 + w * h * 4);
  buf[2] = 2; buf.writeUInt16LE(w, 12); buf.writeUInt16LE(h, 14); buf[16] = 32; buf[17] = 0x28;
  let o = 18;
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    let r = 0, g = 0, b = 0, a = 0;
    for (let sy = 0; sy < 3; sy++) for (let sx = 0; sx < 3; sx++) {
      const c = fn((x + (sx + 0.5) / 3) / w, (y + (sy + 0.5) / 3) / h);
      const ca = clamp(c[3]);
      r += clamp(c[0]) * ca; g += clamp(c[1]) * ca; b += clamp(c[2]) * ca; a += ca;
    }
    const div = a > 0 ? a : 1;
    buf[o++] = Math.round((b / div) * 255); buf[o++] = Math.round((g / div) * 255);
    buf[o++] = Math.round((r / div) * 255); buf[o++] = Math.round((a / 9) * 255);
  }
  fs.writeFileSync(path.join(OUT, name + ".tga"), buf);
}
// signed distance (in px of a w x h image) to a rounded rect inset by `inset` px; < 0 inside
function rrect(u, v, w, h, r, inset = 0) {
  const x = Math.abs(u * w - w / 2) - (w / 2 - inset - r);
  const y = Math.abs(v * h - h / 2) - (h / 2 - inset - r);
  return Math.hypot(Math.max(x, 0), Math.max(y, 0)) + Math.min(Math.max(x, y), 0) - r;
}

// ---------------------------------------------------------------- textures
// A casino chip: edge spots, inner ring, face. White so it can be tinted per value.
tga("chip", 64, 64, (u, v) => {
  const dx = u - 0.5, dy = v - 0.5, r = Math.hypot(dx, dy) * 2, ang = Math.atan2(dy, dx);
  if (r > 1) return [0, 0, 0, 0];
  const a = clamp((1 - r) * 40);
  const light = 0.82 + 0.18 * (-dx - dy);
  let c = [light, light, light];
  const spot = Math.floor(((ang + Math.PI) / (2 * Math.PI)) * 8) % 2 === 0;
  if (r > 0.78 && spot) c = [0.98, 0.98, 0.98];               // edge spots stay white under tint
  else if (r > 0.78) c = c.map((x) => x * 0.8);
  if (Math.abs(r - 0.7) < 0.045) c = [0.95, 0.88, 0.6];       // gold inlay ring
  if (r < 0.62) c = c.map((x) => x * (0.9 + 0.1 * (1 - r)));
  if (r > 0.95) c = c.map((x) => x * 0.55);
  return [...c, a];
});
// the wheel's centre turret (a gold cross with knobs), drawn on its own so it can turn
tga("roulette_turret", 128, 128, (u, v) => {
  const dx = u - 0.5, dy = v - 0.5, r = Math.hypot(dx, dy);
  const arm = (Math.abs(dx) < 0.035 && Math.abs(dy) < 0.4) || (Math.abs(dy) < 0.035 && Math.abs(dx) < 0.4);
  const knob = [[0, -0.4], [0, 0.4], [-0.4, 0], [0.4, 0]].some(([x, y]) => Math.hypot(dx - x, dy - y) < 0.06);
  const hub = r < 0.12;
  if (!(arm || knob || hub)) return [0, 0, 0, 0];
  const shine = 0.65 + 0.35 * clamp(1 - (dx + dy + 0.4));
  return [1 * shine, 0.82 * shine, 0.38 * shine, 1];
});
// a shaded ivory ball (roulette) and a lottery ball (keno, tinted)
tga("ball", 32, 32, (u, v) => {
  const dx = u - 0.5, dy = v - 0.5, r = Math.hypot(dx, dy) * 2;
  if (r > 1) return [0, 0, 0, 0];
  const lit = clamp(1 - Math.hypot(dx + 0.17, dy + 0.17) * 2.3);
  const base = 0.55 + 0.45 * Math.sqrt(1 - r * r);
  const c = mix(base, 1, lit * lit);
  return [c, c, c * 0.97, clamp((1 - r) * 24)];
});
tga("keno_ball", 64, 64, (u, v) => {
  const dx = u - 0.5, dy = v - 0.5, r = Math.hypot(dx, dy) * 2;
  if (r > 1) return [0, 0, 0, 0];
  const shade = 0.5 + 0.5 * Math.sqrt(1 - r * r);
  const spec = clamp(1 - Math.hypot(dx + 0.16, dy + 0.18) * 4.5);
  let c = [shade, shade, shade];
  if (Math.hypot(dx, dy) < 0.26) c = [1, 1, 1].map((x) => x * (0.92 + 0.08 * shade)); // white number disc
  c = c.map((x) => mix(x, 1, spec * spec));
  return [...c, clamp((1 - r) * 30)];
});
// the gold daub on a marked keno number, and a starburst for a catch
tga("daub", 64, 64, (u, v) => {
  const dx = u - 0.5, dy = v - 0.5, r = Math.hypot(dx, dy) * 2;
  const wob = 0.86 + 0.06 * Math.sin(Math.atan2(dy, dx) * 5);
  if (r > wob) return [0, 0, 0, 0];
  const ring = Math.abs(r - wob * 0.82) < 0.08 ? 1 : 0.75;
  return [ring, ring, ring, clamp((wob - r) * 20) * 0.9];
});
tga("starburst", 128, 128, (u, v) => {
  const dx = u - 0.5, dy = v - 0.5, r = Math.hypot(dx, dy) * 2, ang = Math.atan2(dy, dx);
  const spikes = 0.5 + 0.5 * Math.cos(ang * 12);
  const reach = 0.45 + 0.55 * Math.pow(spikes, 3);
  const a = clamp(1 - r / reach) * clamp(1 - r);
  return [1, 1, 1, a];
});
// dice: a rounded ivory face with 1-6 pips
const PIPS = { 1: [[0, 0]], 2: [[-1, -1], [1, 1]], 3: [[-1, -1], [0, 0], [1, 1]], 4: [[-1, -1], [1, -1], [-1, 1], [1, 1]],
  5: [[-1, -1], [1, -1], [0, 0], [-1, 1], [1, 1]], 6: [[-1, -1], [1, -1], [-1, 0], [1, 0], [-1, 1], [1, 1]] };
for (let f = 1; f <= 6; f++) {
  tga("die" + f, 64, 64, (u, v) => {
    const d = rrect(u, v, 64, 64, 12, 1);
    if (d > 1) return [0, 0, 0, 0];
    const a = clamp(1 - d);
    let c = mixc(hex("#fffaf0"), hex("#d8cfbc"), clamp(u * 0.5 + v * 0.5));
    if (d > -3) c = mixc(c, hex("#9a8f7a"), 0.6);
    for (const [px, py] of PIPS[f]) {
      const pr = Math.hypot(u - (0.5 + px * 0.24), v - (0.5 + py * 0.24));
      if (pr < 0.085) c = f === 1 ? hex("#b01818") : mixc(hex("#1a1208"), hex("#5a4a38"), clamp(pr / 0.085));
    }
    return [...c, a];
  });
}
// a leather dice cup, seen from the side
tga("dice_cup", 64, 96, (u, v) => {
  const top = 0.08, bot = 0.95;
  if (v < top || v > bot) return [0, 0, 0, 0];
  const t = (v - top) / (bot - top);
  const half = 0.36 + 0.06 * t;
  const x = Math.abs(u - 0.5);
  if (x > half) return [0, 0, 0, 0];
  const round = Math.sqrt(1 - Math.pow(x / half, 2));
  let c = mixc(hex("#3a1c0c"), hex("#8a4a22"), round);
  if (v < top + 0.06 || v > bot - 0.07) c = mixc(hex("#c8962e"), hex("#5a3a10"), 1 - round); // brass bands
  if (Math.abs(t - 0.5) < 0.02) c = c.map((q) => q * 0.7);
  return [...c, clamp((half - x) * 120)];
});
// the four suits, white (tinted red or black in game)
function suit(name, fn) { tga(name, 32, 32, (u, v) => { const dx = (u - 0.5) * 2.4, dy = (v - 0.5) * 2.4; return [1, 1, 1, fn(dx, dy) ? 1 : 0]; }); }
suit("suit_d", (dx, dy) => Math.abs(dx) * 1.25 + Math.abs(dy) < 1);
suit("suit_h", (dx, dy) => Math.hypot(dx + 0.42, dy + 0.3) < 0.5 || Math.hypot(dx - 0.42, dy + 0.3) < 0.5 || (dy > -0.3 && dy < 0.95 && Math.abs(dx) < 0.9 - (dy + 0.3) * 0.72));
suit("suit_s", (dx, dy) => Math.hypot(dx + 0.42, dy - 0.15) < 0.46 || Math.hypot(dx - 0.42, dy - 0.15) < 0.46 || (dy < 0.15 && dy > -0.95 && Math.abs(dx) < 0.88 + (dy - 0.15) * 0.8) || (Math.abs(dx) < 0.12 && dy > 0 && dy < 0.95) || (dy > 0.75 && dy < 0.95 && Math.abs(dx) < 0.4));
suit("suit_c", (dx, dy) => Math.hypot(dx, dy + 0.45) < 0.4 || Math.hypot(dx - 0.45, dy + 0.02) < 0.4 || Math.hypot(dx + 0.45, dy + 0.02) < 0.4 || (Math.abs(dx) < 0.12 && dy > 0 && dy < 0.95) || (dy > 0.75 && dy < 0.95 && Math.abs(dx) < 0.4));
// felt with a soft vignette and weave (tinted per table)
let fseed = 99;
const fnoise = () => { fseed = (fseed * 1103515245 + 12345) & 0x7fffffff; return fseed / 0x7fffffff; };
tga("felt", 128, 128, (u, v) => {
  const vig = clamp(1 - Math.pow(Math.hypot(u - 0.5, v - 0.5) * 1.35, 2));
  const weave = 0.93 + 0.07 * fnoise();
  const c = 0.55 + 0.45 * vig;
  return [c * weave, c * weave, c * weave, 1];
});
// cards for Blackjack: a white face (suit and rank are text) and the back
tga("card_face", 64, 88, (u, v) => {
  const d = rrect(u, v, 64, 88, 7, 1);
  if (d > 1) return [0, 0, 0, 0];
  let c = mixc(hex("#ffffff"), hex("#e8e2d4"), v);
  if (d > -1.5) c = hex("#8a8478");
  return [...c, clamp(1 - d)];
});
tga("card_back", 64, 88, (u, v) => {
  const d = rrect(u, v, 64, 88, 7, 1);
  if (d > 1) return [0, 0, 0, 0];
  let c = hex("#f4efe2");
  if (d < -4) {
    const lat = (Math.floor((u * 64 + v * 88) / 6) + Math.floor((u * 64 - v * 88 + 200) / 6)) % 2;
    c = lat ? hex("#7a1410") : hex("#5a0c08");
    const cx = Math.abs(u - 0.5) * 64, cy = Math.abs(v - 0.5) * 88;
    if (Math.abs(cx + cy * 0.7 - 16) < 2) c = hex("#d8a840");   // gold diamond in the middle
  }
  if (d > -1.5) c = hex("#8a8478");
  return [...c, clamp(1 - d)];
});

// ---------------------------------------------------------------- sounds
const SR = 44100;
function render(seconds, fn) {
  const n = Math.floor(seconds * SR);
  const out = new Float32Array(n);
  for (let i = 0; i < n; i++) out[i] = fn(i / SR, i);
  return out;
}
let seed = 7654321;
const noise = () => { seed = (seed * 1103515245 + 12345) & 0x7fffffff; return seed / 0x3fffffff - 1; };
const expd = (t, k) => Math.exp(-t * k);
const sin = (f, t) => Math.sin(2 * Math.PI * f * t);
function lowpass(buf, cutoff) {
  const a = (1 / SR) / (1 / (2 * Math.PI * cutoff) + 1 / SR);
  let y = 0;
  for (let i = 0; i < buf.length; i++) { y += a * (buf[i] - y); buf[i] = y; }
  return buf;
}
function highpass(buf, cutoff) {
  const rc = 1 / (2 * Math.PI * cutoff), a = rc / (rc + 1 / SR);
  let y = 0, px = 0;
  for (let i = 0; i < buf.length; i++) { const x = buf[i]; y = a * (y + x - px); px = x; buf[i] = y; }
  return buf;
}
function reverb(buf, amt = 0.2) {
  const out = new Float32Array(buf.length + Math.floor(SR * 0.4));
  out.set(buf);
  const taps = [[0.023, 0.5], [0.031, 0.42], [0.047, 0.33], [0.071, 0.25], [0.097, 0.18]];
  for (let i = 0; i < out.length; i++) {
    let s = 0;
    for (const [d, g] of taps) { const j = i - Math.floor(d * SR); if (j >= 0) s += out[j] * g; }
    out[i] = (i < buf.length ? buf[i] : 0) + s * amt;
  }
  return out;
}
function wav(name, buf, peak = 0.85) {
  let m = 0;
  for (const s of buf) m = Math.max(m, Math.abs(s));
  if (m > 0) for (let i = 0; i < buf.length; i++) buf[i] = (buf[i] / m) * peak;
  const f = Math.floor(0.004 * SR);
  for (let i = 0; i < f && i < buf.length; i++) { buf[i] *= i / f; buf[buf.length - 1 - i] *= i / f; }
  const data = Buffer.alloc(buf.length * 2);
  for (let i = 0; i < buf.length; i++) data.writeInt16LE(Math.round(clamp(buf[i], -1, 1) * 32767), i * 2);
  const hdr = Buffer.alloc(44);
  hdr.write("RIFF", 0); hdr.writeUInt32LE(36 + data.length, 4); hdr.write("WAVE", 8);
  hdr.write("fmt ", 12); hdr.writeUInt32LE(16, 16); hdr.writeUInt16LE(1, 20); hdr.writeUInt16LE(1, 22);
  hdr.writeUInt32LE(SR, 24); hdr.writeUInt32LE(SR * 2, 28); hdr.writeUInt16LE(2, 32); hdr.writeUInt16LE(16, 34);
  hdr.write("data", 36); hdr.writeUInt32LE(data.length, 40);
  const tmp = path.join(OUT, name + ".wav");
  fs.writeFileSync(tmp, Buffer.concat([hdr, data]));
  execFileSync("ffmpeg", ["-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "5", path.join(OUT, name + ".ogg")]);
  fs.unlinkSync(tmp);
}
function layer(seconds, parts) {
  const out = new Float32Array(Math.floor(seconds * SR));
  for (const [start, b, g] of parts) {
    const o = Math.floor(start * SR);
    for (let i = 0; i < b.length && o + i < out.length; i++) out[o + i] += b[i] * (g ?? 1);
  }
  return out;
}
// a hard little impact: a click plus a couple of ringing partials
const knock = (f, dur = 0.08, decay = 70, bright = 0.5) => render(dur, (t) =>
  (noise() * bright * expd(t, decay * 3) + sin(f, t) * 0.6 + sin(f * 1.63, t) * 0.35 + sin(f * 2.41, t) * 0.2) * expd(t, decay));

// Roulette: the ball rolling round the wooden track (a loop), a bounce on a fret, the settle
wav("ball_roll", (() => {
  const dur = 2.4, b = new Float32Array(Math.floor(dur * SR));
  for (let i = 0; i < b.length; i++) {
    const t = i / SR;
    const swish = 0.55 + 0.45 * Math.sin(2 * Math.PI * (2.5 * t)); // 2.5 laps a second; loops cleanly
    b[i] = noise() * swish;
  }
  lowpass(b, 1400); highpass(b, 180);
  const rumble = render(dur, (t) => sin(70, t) * 0.25 + sin(105, t) * 0.12);
  for (let i = 0; i < b.length; i++) b[i] += rumble[i];
  return b;
})(), 0.6);
wav("ball_bounce", layer(0.12, [[0, knock(3300, 0.1, 85, 0.6)], [0, knock(5200, 0.06, 110, 0.2), 0.5]]), 0.75);
wav("ball_settle", reverb(layer(0.9, [
  [0, knock(3300, 0.1, 80, 0.6), 1], [0.13, knock(3100, 0.1, 80, 0.5), 0.8], [0.24, knock(3500, 0.08, 90, 0.5), 0.6],
  [0.32, knock(3200, 0.08, 95), 0.45], [0.38, knock(3400, 0.07, 100), 0.35], [0.43, knock(3000, 0.06, 110), 0.25],
  [0.47, lowpass(render(0.3, (t) => noise() * expd(t, 9)), 900), 0.35],
  [0.5, knock(900, 0.25, 22, 0.1), 0.5],
]), 0.12), 0.8);
// chips: one clack, a stack being paid, a sweep across the felt
const clack = (f = 4200) => layer(0.08, [[0, knock(f, 0.07, 90, 0.8)], [0.004, knock(f * 1.27, 0.05, 120, 0.4), 0.5]]);
wav("chip", layer(0.12, [[0, clack(4300)], [0.018, clack(3900), 0.6]]), 0.7);
wav("chips_win", (() => {
  const parts = [];
  let t = 0;
  for (let i = 0; i < 14; i++) { parts.push([t, clack(3600 + Math.floor(noise() * 400 + 400) * 1), 0.5 + 0.5 * (1 - i / 14)]); t += 0.03 + 0.03 * Math.abs(noise()); }
  return reverb(layer(t + 0.15, parts), 0.15);
})(), 0.75);
wav("chips_sweep", (() => {
  const b = render(0.45, (t) => noise() * Math.sin(Math.PI * t / 0.45));
  lowpass(b, 2200); highpass(b, 400);
  return layer(0.5, [[0, b, 1], [0.05, clack(4000), 0.25], [0.12, clack(3700), 0.2]]);
})(), 0.5);
// Keno: the blower loop, a ball popping out of the tube, catch chimes that climb with each catch
wav("keno_blower", (() => {
  const dur = 2.0, b = render(dur, () => noise());
  lowpass(b, 700);
  const parts = [[0, b, 0.8]];
  for (let k = 0; k < 18; k++) parts.push([((k * 0.113) % dur), knock(2600 + (k * 397) % 900, 0.05, 120, 0.3), 0.2]);
  return layer(dur, parts);
})(), 0.45);
wav("keno_pop", (() => {
  const whoosh = render(0.18, (t) => noise() * Math.sin(Math.PI * t / 0.18));
  highpass(whoosh, 900);
  const pop = render(0.08, (t) => sin(520 * (1 + 3 * expd(t, 60)), t) * expd(t, 45));
  return layer(0.28, [[0, whoosh, 0.6], [0.14, pop, 1], [0.15, knock(2800, 0.06, 100), 0.35]]);
})(), 0.7);
const chime = (f, dur = 0.7) => render(dur, (t) => (sin(f, t) + 0.45 * sin(f * 2, t) * expd(t, 6) + 0.25 * sin(f * 3.01, t) * expd(t, 9)) * expd(t, 4.5) * Math.min(1, t * 600));
for (let k = 1; k <= 6; k++) {
  const base = 523.25 * Math.pow(2, [0, 2, 4, 7, 9, 12][k - 1] / 12);
  wav("keno_hit" + k, reverb(layer(0.9, [[0, chime(base), 1], [0.07, chime(base * 1.5), 0.6]]), 0.2), 0.75);
}
// Dice: the cup shaken, the dice thrown on wood, a heartbeat for low deathrolls
wav("dice_shake", (() => {
  const parts = [];
  let t = 0;
  while (t < 0.75) { parts.push([t, lowpass(knock(1800 + Math.abs(noise()) * 900, 0.06, 90, 0.7), 2600), 0.4 + 0.6 * Math.abs(noise())]); t += 0.022 + 0.035 * Math.abs(noise()); }
  const box = lowpass(render(0.8, (t) => noise() * 0.3 * (0.5 + 0.5 * Math.sin(2 * Math.PI * 6 * t))), 500);
  return layer(0.85, [...parts, [0, box, 0.6]]);
})(), 0.7);
wav("dice_throw", reverb(layer(0.9, [
  [0, knock(1500, 0.12, 50, 0.7), 1], [0.03, knock(1750, 0.1, 55, 0.6), 0.8],
  [0.16, knock(1550, 0.1, 60), 0.7], [0.2, knock(1800, 0.09, 65), 0.55],
  [0.31, knock(1600, 0.08, 70), 0.45], [0.4, knock(1700, 0.07, 80), 0.3], [0.47, knock(1650, 0.06, 95), 0.2],
  [0.0, lowpass(render(0.55, (t) => noise() * expd(t, 5)), 1200), 0.3],
]), 0.15), 0.8);
wav("heartbeat", layer(0.9, [
  [0, render(0.18, (t) => sin(55 * (1 + expd(t, 30)), t) * expd(t, 18)), 1],
  [0.2, render(0.18, (t) => sin(50 * (1 + expd(t, 30)), t) * expd(t, 20)), 0.7],
]), 0.85);
// Blackjack: a card dealt across the felt, a card turned over
wav("card_deal", (() => {
  const b = render(0.16, (t) => noise() * Math.sin(Math.PI * Math.min(1, t / 0.16)) * (1 - t / 0.2));
  highpass(b, 1800);
  return layer(0.2, [[0, b, 1], [0.12, lowpass(knock(700, 0.06, 60, 0.9), 1500), 0.4]]);
})(), 0.6);
wav("card_flip", (() => {
  const b = render(0.09, (t) => noise() * expd(t, 30));
  highpass(b, 2500);
  return layer(0.14, [[0, b, 1], [0.05, lowpass(knock(900, 0.05, 80, 0.9), 2000), 0.5]]);
})(), 0.6);

// Wave 2 slots ---------------------------------------------------------------
// Firelands: lava bubbling up (the empty grid), an eruption (orbs striking)
wav("lava", (() => {
  const b = render(1.1, (t) => noise() * 0.35 * (0.5 + 0.5 * Math.sin(t * 9)));
  lowpass(b, 420);
  const pops = [];
  for (let k = 0; k < 7; k++) pops.push([0.08 + k * 0.14 + (k % 3) * 0.03, render(0.12, (t) => sin(120 + k * 25 + 300 * expd(t, 25), t) * expd(t, 30)), 0.6]);
  return layer(1.2, [[0, b, 1], ...pops]);
})(), 0.7);
wav("eruption", reverb((() => {
  const boom = render(1.0, (t) => (sin(45 + 60 * expd(t, 8), t) * 0.9 + noise() * 0.5 * expd(t, 5)) * expd(t, 3.2));
  lowpass(boom, 900);
  const crackle = render(1.0, (t) => (Math.random() < 0.02 ? noise() : 0) * expd(t, 2.5));
  return layer(1.2, [[0, boom, 1], [0.05, crackle, 0.6]]);
})(), 0.25), 0.9);
// Smokywood: a glass ornament chime, sleigh bells
const bellTone = (f, dur = 0.9) => render(dur, (t) => (sin(f, t) + 0.6 * sin(f * 2.76, t) * expd(t, 5) + 0.35 * sin(f * 5.4, t) * expd(t, 9)) * expd(t, 5) * Math.min(1, t * 900));
wav("ornament", reverb(layer(1.0, [[0, bellTone(1568), 1], [0.06, bellTone(2093), 0.7], [0.12, bellTone(2637), 0.5]]), 0.3), 0.7);
wav("jingle", (() => {
  const parts = [];
  for (let k = 0; k < 14; k++) {
    const shake = render(0.08, (t) => noise() * expd(t, 45));
    highpass(shake, 4500);
    parts.push([k * 0.075, shake, 0.7], [k * 0.075 + 0.005, bellTone(3100 + (k % 4) * 260, 0.25), 0.35]);
  }
  return layer(1.3, parts);
})(), 0.7);
// Lunar Fortunes: a temple gong
wav("gong", reverb(render(2.4, (t) => {
  const e = expd(t, 1.4) * Math.min(1, t * 200);
  return (sin(98, t) + 0.7 * sin(196.6 * (1 + 0.01 * expd(t, 3)), t) + 0.45 * sin(311, t) * expd(t, 2) + 0.3 * sin(437, t) * expd(t, 3) + 0.2 * noise() * expd(t, 25)) * e;
}), 0.3), 0.9);

// Darkmoon Drop: a ball tapping a brass peg, and the pocket it drops into
wav("peg", (() => layer(0.12, [[0, knock(2600, 0.1, 60, 0.7), 1], [0.002, render(0.1, (t) => sin(3900, t) * expd(t, 55)), 0.4]]))(), 0.55);
wav("pocket", reverb(layer(0.5, [[0, knock(520, 0.2, 22, 0.4), 1], [0.03, bellTone(1318, 0.45), 0.5]]), 0.2), 0.8);

if (process.env.GK_PACHINKO) { // shelved: see archive/pachinko/RESTORE.md
// Blood God Pachinko: the ball stream rattling up the rail, a ball in the start pocket,
// a reel stopping, the REACH siren, the attacker opening, a round's payout pouring out
wav("pachi_shoot", (() => {
  const parts = [];
  for (let k = 0; k < 16; k++) parts.push([k * 0.06 + (k % 3) * 0.008, knock(3200 + (k % 5) * 300, 0.05, 90, 0.9), 0.6 + (k % 2) * 0.3]);
  return layer(1.0, parts);
})(), 0.45);
wav("pachi_start", reverb(layer(0.6, [[0, knock(1800, 0.06, 70, 0.6), 0.6], [0.03, bellTone(1760, 0.5), 1], [0.11, bellTone(2349, 0.45), 0.8]]), 0.2), 0.7);
wav("pachi_stop", layer(0.15, [[0, render(0.12, (t) => (sin(880, t) * 0.7 + sin(1320, t) * 0.4) * expd(t, 30)), 1], [0, knock(600, 0.05, 80, 0.5), 0.5]]), 0.55);
wav("pachi_reach", (() => {
  const b = render(1.3, (t) => {
    const f = 440 + 660 * (t / 1.3) + 40 * Math.sin(t * 40);
    return (Math.sin(2 * Math.PI * (440 * t + 330 * t * t / 1.3)) * 0.6 + Math.sin(4 * Math.PI * (440 * t + 330 * t * t / 1.3)) * 0.25) * Math.min(1, t * 20) * (1 - t / 1.4) + 0 * f;
  });
  return reverb(b, 0.2);
})(), 0.6);
wav("pachi_open", reverb(layer(0.7, [[0, knock(220, 0.3, 14, 0.5), 1], [0.05, render(0.5, (t) => noise() * expd(t, 9) * 0.4), 0.5], [0.1, bellTone(988, 0.5), 0.5]]), 0.25), 0.8);
wav("pachi_round", (() => {
  const parts = [];
  for (let k = 0; k < 22; k++) parts.push([k * 0.018 + Math.random() * 0.01, knock(2400 + Math.random() * 1600, 0.05, 80, 0.8), 0.4 + Math.random() * 0.5]);
  return layer(0.55, parts);
})(), 0.55);

// a pre-notice cut-in: a whoosh into a bright double chime
wav("pachi_notice", (() => {
  const sw = render(0.35, (t) => noise() * Math.sin(Math.PI * Math.min(1, t / 0.35)));
  highpass(sw, 1500);
  return reverb(layer(0.8, [[0, sw, 0.6], [0.25, bellTone(1568, 0.5), 1], [0.33, bellTone(2093, 0.45), 0.9]]), 0.25);
})(), 0.7);
}

console.log("table media written to " + OUT);
