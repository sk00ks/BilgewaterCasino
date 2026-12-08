// Generates the addon's textures (.tga) and sound effects (.ogg via ffmpeg).
// Usage: node make_media.js   -> writes ../BilgewaterCasino/Media/
const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");

const OUT = path.join(__dirname, "..", "BilgewaterCasino", "Media");
fs.mkdirSync(OUT, { recursive: true });

// ---------------------------------------------------------------- textures
const clamp = (x, a = 0, b = 1) => Math.max(a, Math.min(b, x));
const mix = (a, b, t) => a + (b - a) * t;
const smooth = (e0, e1, x) => { const t = clamp((x - e0) / (e1 - e0)); return t * t * (3 - 2 * t); };
const mixc = (c1, c2, t) => [mix(c1[0], c2[0], t), mix(c1[1], c2[1], t), mix(c1[2], c2[2], t)];
const hex = (h) => [parseInt(h.slice(1, 3), 16) / 255, parseInt(h.slice(3, 5), 16) / 255, parseInt(h.slice(5, 7), 16) / 255];

// fn(u, v) -> [r, g, b, a] with u,v in 0..1 (v down). 3x3 supersampled.
function tga(name, w, h, fn) {
  const buf = Buffer.alloc(18 + w * h * 4);
  buf[2] = 2;
  buf.writeUInt16LE(w, 12);
  buf.writeUInt16LE(h, 14);
  buf[16] = 32;
  buf[17] = 0x28; // 8 alpha bits, top-left origin
  let o = 18;
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      let r = 0, g = 0, b = 0, a = 0;
      for (let sy = 0; sy < 3; sy++) for (let sx = 0; sx < 3; sx++) {
        const c = fn((x + (sx + 0.5) / 3) / w, (y + (sy + 0.5) / 3) / h);
        const ca = clamp(c[3]);
        r += clamp(c[0]) * ca; g += clamp(c[1]) * ca; b += clamp(c[2]) * ca; a += ca;
      }
      const A = a / 9;
      const div = a > 0 ? a : 1;
      buf[o++] = Math.round((b / div) * 255);
      buf[o++] = Math.round((g / div) * 255);
      buf[o++] = Math.round((r / div) * 255);
      buf[o++] = Math.round(A * 255);
    }
  }
  fs.writeFileSync(path.join(OUT, name + ".tga"), buf);
}

// Soft round glow (tint + ADD blend in game)
tga("glow", 64, 64, (u, v) => {
  const d = Math.hypot(u - 0.5, v - 0.5) * 2;
  return [1, 1, 1, Math.pow(clamp(1 - d), 2.2)];
});

// 4-point sparkle
tga("spark", 64, 64, (u, v) => {
  const x = (u - 0.5) * 2, y = (v - 0.5) * 2;
  const arm = (a, b) => Math.exp(-Math.abs(b) * 22) * clamp(1 - Math.abs(a));
  const d = Math.hypot(x, y);
  const a = Math.max(arm(x, y), arm(y, x), Math.exp(-d * d * 30));
  return [1, 1, 1, clamp(a * 1.3)];
});

// Gold coin
tga("coin", 64, 64, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  const d = Math.hypot(x, y) / 0.46;
  if (d > 1.04) return [0, 0, 0, 0];
  const edge = smooth(1.04, 0.98, d);
  const light = clamp(0.55 - (x + y) * 1.1);
  let c = mixc(hex("#a8730a"), hex("#ffe48a"), light);
  if (d > 0.82) c = mixc(hex("#7a5206"), hex("#ffd34d"), clamp(0.5 - (x + y) * 1.4)); // rim
  if (d > 0.7 && d < 0.76) c = mixc(c, hex("#8a5f08"), 0.6); // inner ring
  const spec = Math.exp(-(Math.pow((x + 0.14) / 0.12, 2) + Math.pow((y + 0.16) / 0.07, 2)));
  c = mixc(c, [1, 1, 0.92], spec * 0.8);
  return [...c, edge];
});

// Flame tongue (white core -> orange), additive
tga("flame", 64, 64, (u, v) => {
  const x = (u - 0.5) * 2, t = 1 - v; // t: 0 bottom, 1 top
  const width = Math.pow(Math.sin(Math.PI * Math.pow(clamp(t), 0.7)), 0.8) * (1 - t * 0.55) * 0.9;
  if (width <= 0) return [0, 0, 0, 0];
  const q = Math.abs(x) / width;
  const a = clamp(1 - q) * smooth(0, 0.15, t) * smooth(1, 0.7, t);
  const core = clamp(1 - q * 1.6) * (1 - t);
  const c = mixc(hex("#ff3a00"), hex("#ffe27a"), core);
  return [...mixc(c, [1, 1, 1], core * core * 0.6), Math.pow(a, 0.8)];
});

// Sunburst rays
tga("rays", 256, 256, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  const d = Math.hypot(x, y) * 2;
  const ang = Math.atan2(y, x);
  const ray = smooth(0.2, 0.9, Math.cos(ang * 12) * 0.5 + 0.5);
  return [1, 1, 1, ray * clamp(1 - d) * smooth(0, 0.15, d) * 0.9];
});

// Light bulb
tga("bulb", 32, 32, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  const d = Math.hypot(x, y) * 2;
  const body = smooth(0.82, 0.7, d);
  const halo = Math.pow(clamp(1 - d), 2) * 0.5;
  const spec = Math.exp(-(Math.pow((x + 0.12) / 0.1, 2) + Math.pow((y + 0.12) / 0.08, 2)));
  const c = mixc([0.85, 0.85, 0.85], [1, 1, 1], spec);
  return [...c, Math.max(body, halo)];
});

// Reel window shading: dark at top & bottom edge for a cylinder look
tga("shade", 64, 256, (u, v) => {
  const e = Math.min(v, 1 - v);
  return [0, 0, 0, Math.pow(smooth(0.3, 0, e), 1.6) * 0.92];
});

// Reel strip background (cylinder lit from the front)
tga("reelbg", 64, 256, (u, v) => {
  const lit = Math.sin(Math.PI * v);
  const side = 1 - Math.pow(Math.abs(u - 0.5) * 2, 6) * 0.35;
  return [...mixc(hex("#0f0904"), hex("#4a3418"), Math.pow(lit, 1.4) * side), 1];
});

// Cabinet background: crimson with art-deco diamond pattern and vignette
tga("cabinet", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  let c = mixc(hex("#2a0303"), hex("#6e0c06"), Math.pow(1 - Math.abs(y) * 1.6, 1.5));
  const p = (Math.abs(((u * 18 + v * 18) % 2) - 1) < 0.04 || Math.abs(((u * 18 - v * 18 + 100) % 2) - 1) < 0.04) ? 1 : 0;
  c = mixc(c, hex("#b0651a"), p * 0.16);
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0, 0, 0], vig * 0.85);
  return [...c, 1];
});

// Glass reflection for the reel window
tga("gloss", 256, 256, (u, v) => {
  const band = Math.exp(-Math.pow((u * 0.8 + v - 0.55) / 0.12, 2)) * 0.16;
  const top = smooth(0.2, 0, v) * 0.12;
  return [1, 1, 1, band + top];
});

// Ring for shockwaves
tga("ring", 128, 128, (u, v) => {
  const d = Math.hypot(u - 0.5, v - 0.5) * 2;
  return [1, 1, 1, Math.exp(-Math.pow((d - 0.86) / 0.07, 2))];
});

// Rounded rectangle helper (signed distance, in pixels of a w x h image)
function rrect(u, v, w, h, r, inset = 0) {
  const px = u * w, py = v * h;
  const qx = Math.abs(px - w / 2) - (w / 2 - r - inset);
  const qy = Math.abs(py - h / 2) - (h / 2 - r - inset);
  return Math.hypot(Math.max(qx, 0), Math.max(qy, 0)) + Math.min(Math.max(qx, qy), 0) - r;
}

// Metallic plaque (tinted per jackpot)
tga("plaque", 256, 64, (u, v) => {
  const d = rrect(u, v, 256, 64, 14, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const rim = d > -4;
  let c = mixc([0.55, 0.55, 0.55], [1, 1, 1], Math.pow(1 - v, 1.3));
  if (rim) c = mixc([0.35, 0.35, 0.35], [1, 1, 1], 1 - v);
  else c = mixc(c, [0.12, 0.12, 0.12], 0.62);
  return [...c, a];
});

// LED readout panel
tga("led", 256, 64, (u, v) => {
  const d = rrect(u, v, 256, 64, 10, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = d > -3 ? mixc(hex("#d8a740"), hex("#6b4510"), v) : hex("#070302");
  if (d <= -3 && d > -8) c = mixc(c, [0, 0, 0], 0.4);
  return [...c, a];
});

// Generic dark panel
tga("panel", 256, 256, (u, v) => {
  const d = rrect(u, v, 256, 256, 24, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = mixc(hex("#2a1206"), hex("#0a0402"), v);
  if (d > -5) c = mixc(hex("#ffd36a"), hex("#8a5a12"), v);
  return [...c, a * 0.96];
});

// Big round SPIN button: normal, pushed, and a glow ring
function spinButton(name, base, dark) {
  tga(name, 128, 128, (u, v) => {
    const x = u - 0.5, y = v - 0.5;
    const d = Math.hypot(x, y) * 2;
    if (d > 1.0) return [0, 0, 0, 0];
    const edge = smooth(1.0, 0.95, d);
    let c;
    if (d > 0.82) c = mixc(hex("#7a4a08"), hex("#ffe08a"), clamp(0.5 - (x + y) * 1.6)); // gold rim
    else {
      c = mixc(hex(dark), hex(base), clamp(0.75 - y * 1.6 - Math.hypot(x, y) * 0.5));
      const spec = Math.exp(-(Math.pow(x / 0.28, 2) + Math.pow((y + 0.2) / 0.12, 2)));
      c = mixc(c, [1, 1, 1], spec * 0.55);
    }
    return [...c, edge];
  });
}
spinButton("spin", "#ff3b1a", "#5a0800");
spinButton("spin_down", "#c02008", "#300400");
spinButton("spin_off", "#6a6a6a", "#202020");

// Diagonal shimmer band
tga("sweep", 128, 64, (u, v) => {
  const t = u - v * 0.4;
  return [1, 1, 1, Math.exp(-Math.pow((t - 0.3) / 0.08, 2)) * 0.8];
});

// Small rounded button skin (tinted)
tga("btn", 128, 32, (u, v) => {
  const d = rrect(u, v, 128, 32, 9, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = mixc([1, 1, 1], [0.45, 0.45, 0.45], v);
  if (d > -2.5) c = [0.95, 0.85, 0.5];
  const spec = smooth(0.5, 0.1, v) * 0.35;
  return [...mixc(c, [1, 1, 1], spec), a];
});

// Symbol tile plate: dark inset with a thin bevelled gold edge
tga("tile", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 9, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = mixc(hex("#2b1a0a"), hex("#120a04"), v);
  if (d > -2.2) c = mixc(hex("#ffdf8a"), hex("#7a4f10"), v);
  else if (d > -3.5) c = hex("#050302");
  return [...c, a];
});

// Outline glow around a tile (ADD blend, tinted)
tga("tileglow", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 12, 6);
  return [1, 1, 1, Math.exp(-Math.pow(d / 3.2, 2)) + (d < 0 ? 0.12 : 0)];
});

// ---------------------------------------------------------------- Spirit Wolves skin
const hash2 = (x, y) => { const h = Math.sin(x * 127.1 + y * 311.7) * 43758.5453; return h - Math.floor(h); };

// Frost cabinet: night-blue with a faint runic zigzag, drifting snow specks, vignette
tga("cabinet_wolf", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  let c = mixc(hex("#040a18"), hex("#173a63"), Math.pow(1 - Math.abs(y) * 1.6, 1.5));
  // zigzag bands (tribal)
  const zz = Math.abs(((u * 12 + Math.abs(((v * 24) % 2) - 1)) % 1) - 0.5);
  const band = Math.abs(((v * 6) % 1) - 0.5) < 0.012 ? 1 : 0;
  c = mixc(c, hex("#8fc4ff"), (zz < 0.02 ? 0.10 : 0) + band * 0.12);
  // snow specks
  const gx = Math.floor(u * 160), gy = Math.floor(v * 160);
  const r = hash2(gx, gy);
  if (r > 0.985) c = mixc(c, [1, 1, 1], 0.35 * (r - 0.985) / 0.015);
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0, 0, 0], vig * 0.85);
  return [...c, 1];
});

tga("panel_wolf", 256, 256, (u, v) => {
  const d = rrect(u, v, 256, 256, 24, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = mixc(hex("#0c1a30"), hex("#03060d"), v);
  if (d > -5) c = mixc(hex("#e6f3ff"), hex("#4a6a95"), v);
  return [...c, a * 0.96];
});

tga("led_wolf", 256, 64, (u, v) => {
  const d = rrect(u, v, 256, 64, 10, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = d > -3 ? mixc(hex("#d6ecff"), hex("#3b5a85"), v) : hex("#02050b");
  if (d <= -3 && d > -8) c = mixc(c, [0, 0, 0], 0.4);
  return [...c, a];
});

tga("tile_wolf", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 9, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = mixc(hex("#13233d"), hex("#070d18"), v);
  if (d > -2.2) c = mixc(hex("#eaf6ff"), hex("#4b6c96"), v);
  else if (d > -3.5) c = hex("#02040a");
  return [...c, a];
});

function spinButtonCold(name, base, dark) {
  tga(name, 128, 128, (u, v) => {
    const x = u - 0.5, y = v - 0.5;
    const d = Math.hypot(x, y) * 2;
    if (d > 1.0) return [0, 0, 0, 0];
    const edge = smooth(1.0, 0.95, d);
    let c;
    if (d > 0.82) c = mixc(hex("#3c5470"), hex("#f2f8ff"), clamp(0.5 - (x + y) * 1.6)); // silver rim
    else {
      c = mixc(hex(dark), hex(base), clamp(0.75 - y * 1.6 - Math.hypot(x, y) * 0.5));
      const spec = Math.exp(-(Math.pow(x / 0.28, 2) + Math.pow((y + 0.2) / 0.12, 2)));
      c = mixc(c, [1, 1, 1], spec * 0.55);
    }
    return [...c, edge];
  });
}
spinButtonCold("spin_wolf", "#3fa8ff", "#06203f");
spinButtonCold("spin_wolf_down", "#2a78c0", "#031327");

// Full moon for the marquee
tga("moon", 128, 128, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  const d = Math.hypot(x, y) * 2;
  if (d > 1) return [0, 0, 0, 0];
  const craters = [[0.38, 0.35, 0.12], [0.62, 0.55, 0.09], [0.45, 0.68, 0.07], [0.68, 0.3, 0.06], [0.3, 0.55, 0.05]];
  let crater = 0;
  for (const [cx, cy, cr] of craters) crater += 0.13 * smooth(cr, cr * 0.6, Math.hypot(u - cx, v - cy));
  const shade = 0.8 + 0.2 * (1 - d) - crater - 0.15 * Math.max(0, x + y);
  const c = mixc(hex("#9fb6d4"), hex("#f4f8ff"), clamp(shade));
  return [...c, smooth(1, 0.94, d)];
});


// ---------------------------------------------------------------- Blood Hoard skin (Razorfen Kraul)
// Root-wood cabinet: dark red-brown grain, twisting thorn vines, blood-red glints, vignette
tga("cabinet_boar", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  const grain = 0.5 + 0.5 * Math.sin(u * 40 + Math.sin(v * 9) * 3 + Math.sin(v * 31) * 0.6);
  let c = mixc(hex("#1a0703"), hex("#4a1a0b"), Math.pow(1 - Math.abs(y) * 1.5, 1.4) * (0.75 + 0.25 * grain));
  // thorn vines: a few sine curves with spikes
  for (let k = 0; k < 5; k++) {
    const cy = (k + 0.5) / 5 + 0.04 * Math.sin(u * 14 + k * 2.1);
    const dv = Math.abs(v - cy);
    const vine = smooth(0.012, 0.004, dv);
    const spikePhase = ((u * 28 + k * 0.37) % 1);
    const spike = spikePhase < 0.12 && dv < 0.03 * (1 - spikePhase / 0.12) && (v < cy) === (k % 2 === 0) ? 1 : 0;
    c = mixc(c, hex("#2b3a12"), Math.max(vine, spike) * 0.55);
  }
  // blood glints
  const gx = Math.floor(u * 120), gy = Math.floor(v * 120);
  const r = hash2(gx + 7, gy + 3);
  if (r > 0.992) c = mixc(c, hex("#ff2030"), 0.6 * (r - 0.992) / 0.008);
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0, 0, 0], vig * 0.85);
  return [...c, 1];
});

tga("panel_boar", 256, 256, (u, v) => {
  const d = rrect(u, v, 256, 256, 24, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = mixc(hex("#2a0c06"), hex("#0b0302"), v);
  if (d > -5) c = mixc(hex("#e8d2a8"), hex("#6b2a16"), v); // bone to dried blood
  return [...c, a * 0.96];
});

tga("led_boar", 256, 64, (u, v) => {
  const d = rrect(u, v, 256, 64, 10, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = d > -3 ? mixc(hex("#f0dcb8"), hex("#7a2a18"), v) : hex("#0a0201");
  if (d <= -3 && d > -8) c = mixc(c, [0, 0, 0], 0.4);
  return [...c, a];
});

tga("tile_boar", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 9, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = mixc(hex("#2e120a"), hex("#120503"), v);
  if (d > -2.2) c = mixc(hex("#f2e0bc"), hex("#7a3a1c"), v);
  else if (d > -3.5) c = hex("#060100");
  return [...c, a];
});

function spinButtonBone(name, base, dark) {
  tga(name, 128, 128, (u, v) => {
    const x = u - 0.5, y = v - 0.5;
    const d = Math.hypot(x, y) * 2;
    if (d > 1.0) return [0, 0, 0, 0];
    const edge = smooth(1.0, 0.95, d);
    let c;
    if (d > 0.82) {
      // bone rim with tusk notches
      const ang = Math.atan2(y, x);
      const notch = Math.abs(((ang / (2 * Math.PI) * 10) % 1) - 0.5) < 0.06 ? 0.35 : 0;
      c = mixc(mixc(hex("#6b4a2a"), hex("#fff0d0"), clamp(0.5 - (x + y) * 1.6)), [0.2, 0.1, 0.05], notch);
    } else {
      // faceted gem face
      const ang = Math.atan2(y, x);
      const facet = 0.12 * Math.cos(Math.floor((ang + Math.PI) / (Math.PI / 4)) * 1.7);
      c = mixc(hex(dark), hex(base), clamp(0.75 - y * 1.6 - Math.hypot(x, y) * 0.5 + facet));
      const spec = Math.exp(-(Math.pow(x / 0.28, 2) + Math.pow((y + 0.2) / 0.12, 2)));
      c = mixc(c, [1, 1, 1], spec * 0.55);
    }
    return [...c, edge];
  });
}
spinButtonBone("spin_boar", "#ff2a36", "#3a0206");
spinButtonBone("spin_boar_down", "#b81a24", "#220104");

// Big faceted gem (white-ish so it can be tinted blood red or gold): an octagon cut
// with a table facet, used for fused gems in the Hoard Lock
tga("gem", 128, 128, (u, v) => {
  const x = (u - 0.5) * 2, y = (v - 0.5) * 2;
  const oct = Math.max(Math.abs(x), Math.abs(y), (Math.abs(x) + Math.abs(y)) / 1.38);
  if (oct > 0.96) return [0, 0, 0, 0];
  const edge = smooth(0.96, 0.9, oct);
  const table = Math.max(Math.abs(x), Math.abs(y), (Math.abs(x) + Math.abs(y)) / 1.38) < 0.5;
  let shade;
  if (table) shade = 0.85 - 0.25 * (x + y) * 0.5;
  else {
    const ang = Math.atan2(y, x);
    const sector = Math.floor((ang + Math.PI) / (Math.PI / 4));
    shade = 0.45 + 0.35 * Math.cos(sector * 1.9 + 0.6);
  }
  const rim = smooth(0.84, 0.96, oct);
  shade = shade * (1 - rim * 0.5);
  const spec = Math.exp(-(Math.pow((x + 0.3) / 0.18, 2) + Math.pow((y + 0.35) / 0.1, 2)));
  const c = mixc([shade, shade, shade], [1, 1, 1], spec * 0.8);
  return [...c, edge];
});

// Thorn (ambient particle): a curved spike
tga("thorn", 32, 32, (u, v) => {
  const x = u - 0.15, y = v - 0.5;
  const along = clamp(x / 0.8);
  const width = 0.14 * (1 - along);
  const curve = 0.12 * along * along;
  const dy = Math.abs(y - curve);
  if (x < 0 || x > 0.8 || dy > width) return [0, 0, 0, 0];
  return [0.55, 0.65, 0.3, smooth(width, width * 0.6, dy)];
});

// ---------------------------------------------------------------- Rainbow Catch skin (murloc coast)
// Sea-green cabinet: deep water gradient, caustic light ripples, rising bubbles, vignette
tga("cabinet_fish", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  let c = mixc(hex("#0a5a5c"), hex("#021a24"), clamp(v * 1.1));
  const caus = Math.abs(Math.sin(u * 23 + Math.sin(v * 11) * 2.2) * Math.sin(v * 19 + Math.sin(u * 13) * 1.7));
  c = mixc(c, hex("#5fe8d8"), Math.pow(caus, 6) * 0.35 * (1 - v));
  for (let k = 0; k < 40; k++) {
    const bx = hash2(k, 1.3), by = hash2(k, 7.9), br = 0.006 + 0.014 * hash2(k, 4.4);
    const d = Math.hypot(u - bx, v - by);
    if (d < br) c = mixc(c, hex("#bff8ff"), 0.25 + 0.5 * smooth(br * 0.6, br, d));
  }
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0, 0.02, 0.04], vig * 0.85);
  return [...c, 1];
});

tga("panel_fish", 256, 256, (u, v) => {
  const d = rrect(u, v, 256, 256, 24, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = mixc(hex("#06323a"), hex("#021016"), v);
  if (d > -5) c = mixc(hex("#ffe9a8"), hex("#2a8a7a"), v); // sandy gold to sea green
  return [...c, a * 0.96];
});

tga("led_fish", 256, 64, (u, v) => {
  const d = rrect(u, v, 256, 64, 10, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = d > -3 ? mixc(hex("#c8fff4"), hex("#1f7a70"), v) : hex("#010c10");
  if (d <= -3 && d > -8) c = mixc(c, [0, 0, 0], 0.4);
  return [...c, a];
});

tga("tile_fish", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 9, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = mixc(hex("#0c3c46"), hex("#03161c"), v);
  if (d > -2.2) c = mixc(hex("#a8fff0"), hex("#1c6a66"), v);
  else if (d > -3.5) c = hex("#000a0c");
  return [...c, a];
});

// Golden shoal: a gold tile with a sandy sheen, laid under a cell
tga("shoal", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 9, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const sheen = 0.5 + 0.5 * Math.sin((u + v) * 9);
  let c = mixc(hex("#7a4a08"), hex("#ffd760"), clamp(0.35 + 0.45 * (1 - v) + 0.2 * sheen));
  if (d > -2.5) c = mixc(hex("#fff4c0"), hex("#a8700c"), v);
  return [...c, a * 0.95];
});
spinButtonCold("spin_fish", "#2ae8c8", "#033a33");
spinButtonCold("spin_fish_down", "#1cae96", "#022622");

// Rainbow Pearl: an iridescent orb (hue sweeps around it) with a bright highlight
tga("pearl", 128, 128, (u, v) => {
  const x = (u - 0.5) * 2, y = (v - 0.5) * 2;
  const d = Math.hypot(x, y);
  if (d > 1) return [0, 0, 0, 0];
  const hue = (Math.atan2(y, x) / (2 * Math.PI) + 0.5 + d * 0.35) % 1;
  const hc = [0, 1 / 3, 2 / 3].map((o) => 0.5 + 0.5 * Math.cos(2 * Math.PI * (hue - o)));
  let c = mixc([1, 1, 1], hc, 0.35 + 0.35 * d);
  c = mixc(c, [0.25, 0.25, 0.35], Math.pow(d, 3) * 0.5);
  const spec = Math.exp(-(Math.pow((x + 0.35) / 0.25, 2) + Math.pow((y + 0.4) / 0.18, 2)));
  c = mixc(c, [1, 1, 1], spec * 0.9);
  return [...c, smooth(1, 0.93, d)];
});

// Bubble (ambient particle): a thin bright ring with a highlight
tga("bubble", 32, 32, (u, v) => {
  const x = (u - 0.5) * 2, y = (v - 0.5) * 2;
  const d = Math.hypot(x, y);
  if (d > 1) return [0, 0, 0, 0];
  const ring = smooth(0.7, 0.92, d) * smooth(1, 0.94, d);
  const spec = Math.exp(-(Math.pow((x + 0.35) / 0.2, 2) + Math.pow((y + 0.35) / 0.2, 2)));
  return [0.85, 1, 1, clamp(ring * 0.9 + spec * 0.9 + 0.08)];
});

// ---------------------------------------------------------------- sounds
const SR = 44100;
function render(seconds, fn) {
  const n = Math.floor(seconds * SR);
  const out = new Float32Array(n);
  for (let i = 0; i < n; i++) out[i] = fn(i / SR, i);
  return out;
}
let seed = 1234567;
const noise = () => { seed = (seed * 1103515245 + 12345) & 0x7fffffff; return seed / 0x3fffffff - 1; };
const env = (t, a, d, total) => (t < a ? t / a : Math.max(0, 1 - (t - a) / d)) * (t < total ? 1 : 0);
const expd = (t, k) => Math.exp(-t * k);
const sin = (f, t) => Math.sin(2 * Math.PI * f * t);
const saw = (f, t) => 2 * ((f * t) % 1) - 1;
const sq = (f, t) => (((f * t) % 1) < 0.5 ? 1 : -1);
const note = (n) => 440 * Math.pow(2, (n - 69) / 12);

function lowpass(buf, cutoff) {
  const rc = 1 / (2 * Math.PI * cutoff), dt = 1 / SR, a = dt / (rc + dt);
  let y = 0;
  for (let i = 0; i < buf.length; i++) { y += a * (buf[i] - y); buf[i] = y; }
  return buf;
}
function reverb(buf, mixAmt = 0.25) {
  const out = new Float32Array(buf.length + SR);
  out.set(buf);
  const taps = [[0.029, 0.5], [0.037, 0.45], [0.053, 0.38], [0.079, 0.3], [0.113, 0.22]];
  for (let i = 0; i < out.length; i++) {
    let s = 0;
    for (const [d, g] of taps) { const j = i - Math.floor(d * SR); if (j >= 0) s += out[j] * g; }
    out[i] = (i < buf.length ? buf[i] : 0) + s * mixAmt;
  }
  let end = out.length;
  while (end > buf.length && Math.abs(out[end - 1]) < 1e-4) end--;
  return out.slice(0, end);
}
function normalize(buf, peak = 0.85) {
  let m = 0;
  for (const s of buf) m = Math.max(m, Math.abs(s));
  if (m > 0) for (let i = 0; i < buf.length; i++) buf[i] = (buf[i] / m) * peak;
  // 5 ms fades to avoid clicks
  const f = Math.floor(0.005 * SR);
  for (let i = 0; i < f && i < buf.length; i++) { buf[i] *= i / f; buf[buf.length - 1 - i] *= i / f; }
  return buf;
}
function wav(name, buf, peak) {
  normalize(buf, peak);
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

// Mix several voices: list of [startSeconds, Float32Array, gain]
function layer(seconds, parts) {
  const out = new Float32Array(Math.floor(seconds * SR));
  for (const [start, b, g] of parts) {
    const o = Math.floor(start * SR);
    for (let i = 0; i < b.length && o + i < out.length; i++) out[o + i] += b[i] * (g ?? 1);
  }
  return out;
}

const bellTone = (f, dur, decay = 3) => render(dur, (t) =>
  (sin(f, t) + 0.5 * sin(f * 2.76, t) * expd(t, decay * 2) + 0.3 * sin(f * 5.4, t) * expd(t, decay * 3) + 0.2 * sin(f * 8.93, t) * expd(t, decay * 5)) * expd(t, decay) * Math.min(1, t * 400));
const click = (f = 2500, dur = 0.03) => render(dur, (t) => (noise() * 0.6 + sin(f, t)) * expd(t, 160));
const thump = (f = 90, dur = 0.25) => render(dur, (t) => sin(f * (1 + 2 * expd(t, 40)), t) * expd(t, 14));

// Lever pull + reels starting
wav("spin_start", layer(0.7, [
  [0, render(0.12, (t, i) => (noise() * 0.5 + saw(70 + t * 300, t) * 0.4) * expd(t, 25)), 0.8],
  [0.06, lowpass(render(0.6, (t) => noise() * Math.sin(Math.PI * t / 0.6)), 1800), 0.9],
  [0.0, click(1800), 0.7], [0.1, click(1500), 0.6],
]));

// Reel whirr loop (~2 s) with fast ticks
wav("reel_loop", render(2.0, (t) => {
  const tick = expd((t * 16) % 1, 9) * (noise() * 0.6 + sin(1900, t) * 0.4);
  return tick * 0.55 + lowpass_s(noise()) * 0.35;
}));
function lowpass_s(x) { lowpass_s.y = (lowpass_s.y || 0) + 0.05 * (x - lowpass_s.y || 0); return lowpass_s.y; }

// Reel stop thunk
wav("reel_stop", layer(0.3, [[0, thump(70, 0.28), 1], [0, click(1200, 0.05), 0.5]]));

// Anticipation: rising tremolo
wav("anticipation", render(1.8, (t) => {
  const f = note(57) * Math.pow(2, t / 1.8);
  const trem = 0.5 + 0.5 * Math.sin(2 * Math.PI * (8 + t * 10) * t);
  return (saw(f, t) * 0.35 + sin(f * 2, t) * 0.4 + noise() * 0.08) * trem * Math.min(1, t * 3);
}));

// Small win chime: C E G
wav("win_small", reverb(layer(0.9, [
  [0, bellTone(note(84), 0.6, 6), 0.8], [0.08, bellTone(note(88), 0.6, 6), 0.8], [0.16, bellTone(note(91), 0.7, 5), 0.9],
]), 0.3));

// Big win fanfare
function brass(f, dur) {
  return render(dur, (t) => {
    const vib = 1 + 0.006 * Math.sin(2 * Math.PI * 5.5 * t) * Math.min(1, t * 3);
    let s = 0;
    for (let h = 1; h <= 8; h++) s += saw(f * h * vib, t) / (h * h * 0.7 + 1);
    return s * env(t, 0.03, dur * 0.9, dur) ;
  });
}
wav("win_big", reverb(lowpass(layer(2.6, [
  [0.0, brass(note(60), 0.25)], [0.22, brass(note(64), 0.25)], [0.44, brass(note(67), 0.25)],
  [0.66, brass(note(72), 1.6)], [0.66, brass(note(64), 1.6), 0.6], [0.66, brass(note(67), 1.6), 0.6],
  [0.66, bellTone(note(96), 1.5, 2), 0.3],
]), 5000), 0.35));

// Coin tick (for count-ups)
wav("coin", render(0.18, (t) =>
  (sin(5200, t) * 0.6 + sin(7900, t) * 0.4 + sin(3100, t) * 0.5) * expd(t, 30) + noise() * expd(t, 200) * 0.3));

// Kettle landing: deep bong + sizzle
wav("kettle", reverb(layer(0.9, [
  [0, bellTone(note(43), 0.8, 4), 1], [0, thump(60, 0.3), 0.8],
  [0.03, lowpass(render(0.5, (t) => noise() * expd(t, 7)), 6000), 0.25],
]), 0.25));

// Scatter landing (three rising pitches)
[76, 79, 84].forEach((n, i) => wav("scatter" + (i + 1), reverb(layer(1.0, [
  [0, bellTone(note(n), 0.8, 4), 1], [0.05, bellTone(note(n + 12), 0.6, 6), 0.4],
]), 0.4)));

// Feature trigger: gong + rising whoosh
wav("feature", reverb(layer(2.5, [
  [0, bellTone(note(38), 2.3, 1.4), 1], [0, bellTone(note(50), 2.0, 2), 0.5],
  [0, lowpass(render(1.2, (t) => noise() * Math.pow(t / 1.2, 2)), 3000), 0.5],
]), 0.4));

// Fire whoosh (pot stoke, respin)
wav("whoosh", lowpass(render(0.8, (t) => noise() * Math.sin(Math.PI * Math.min(1, t / 0.8)) * (0.6 + 0.4 * Math.sin(t * 40))), 2500));

// Respin landing slam
wav("slam", reverb(layer(0.6, [[0, thump(55, 0.4), 1], [0, click(900, 0.08), 0.6], [0.02, bellTone(note(55), 0.5, 7), 0.4]]), 0.2));

// Jackpot bell (classic slot alarm bell)
wav("jackpot", render(3.2, (t) => {
  const strike = expd((t * 14) % 1 / 14, 30);
  return (sin(2100, t) + 0.6 * sin(3300, t) + 0.4 * sin(5100, t)) * (0.35 + 0.65 * strike) * Math.min(1, (3.2 - t) * 2);
}));

// Cash register "ka-ching" for Gallywix's Bribe
wav("bribe", reverb(layer(0.9, [
  [0, click(1400, 0.06), 0.8], [0.05, click(2000, 0.05), 0.6],
  [0.12, bellTone(note(93), 0.7, 5), 1], [0.12, bellTone(note(100), 0.6, 7), 0.6],
]), 0.25));

// Button click
wav("click", click(3000, 0.04));

// Nudge ratchet
wav("nudge", layer(0.55, [[0, click(800, 0.06), 1], [0.12, click(700, 0.06), 1], [0.24, click(600, 0.06), 1], [0.3, thump(80, 0.25), 1]]));

// Mega kettle collect: rising sweep + chime
wav("collect", reverb(layer(1.0, [
  [0, render(0.6, (t) => sin(400 * Math.pow(4, t / 0.6), t) * Math.sin(Math.PI * t / 0.6)), 0.6],
  [0.55, bellTone(note(96), 0.45, 6), 0.8],
]), 0.3));

// Free spin start: magical sparkle run
wav("freespins", reverb(layer(1.6, [72, 76, 79, 84, 88, 91, 96].map((n, i) => [i * 0.08, bellTone(note(n), 0.8, 5), 0.7])), 0.45));

// Wolf howl (Spirit Wolves): a voice that slides up, holds with vibrato, then falls away
function howlVoice(base, dur) {
  let ph = 0;
  return render(dur, (t) => {
    const u = t / dur;
    const glide = u < 0.25 ? 0.72 + 0.28 * Math.sin((u / 0.25) * Math.PI / 2) : (u < 0.7 ? 1 : 1 - 0.35 * Math.pow((u - 0.7) / 0.3, 1.6));
    const vib = 1 + 0.012 * Math.sin(2 * Math.PI * 5.2 * t) * Math.min(1, t * 2);
    const f = base * glide * vib;
    ph += f / SR;
    const p = 2 * Math.PI * ph;
    const v = Math.sin(p) + 0.35 * Math.sin(2 * p) + 0.12 * Math.sin(3 * p) + 0.05 * noise();
    return v * Math.min(1, t * 5) * Math.min(1, (dur - t) * 1.5);
  });
}
wav("howl", reverb(lowpass(layer(2.8, [[0, howlVoice(520, 2.4), 1], [0.35, howlVoice(390, 2.2), 0.45]]), 3500), 0.55));

// Tribal drum hit for Spirit Totems
wav("drum", reverb(layer(0.7, [
  [0, render(0.6, (t) => sin(68 * (1 + 1.4 * expd(t, 22)), t) * expd(t, 7)), 1],
  [0, lowpass(render(0.12, (t) => noise() * expd(t, 45)), 2500), 0.5],
  [0.11, render(0.4, (t) => sin(98 * (1 + expd(t, 30)), t) * expd(t, 12)), 0.5],
]), 0.25));


// Blood gem locking in place: crystal clink over a thud
wav("gem_lock", reverb(layer(0.8, [
  [0, thump(70, 0.3), 0.8],
  [0.01, bellTone(note(88), 0.6, 7), 0.8], [0.02, bellTone(note(95), 0.5, 9), 0.45], [0.03, bellTone(note(100), 0.4, 11), 0.3],
]), 0.35));

// Gem cracking open: shatter noise + glassy shards + low boom
wav("crack", reverb(layer(1.2, [
  [0, thump(48, 0.5), 1],
  [0, lowpass(render(0.35, (t) => noise() * expd(t, 14)), 9000), 0.7],
  ...[0.04, 0.09, 0.13, 0.2, 0.26].map((st, i) => [st, bellTone(note(96 + (i * 5) % 12), 0.4, 12), 0.35]),
]), 0.4));

// Quilboar grunt (fallback when the game's own quilboar sounds are missing)
wav("grunt", lowpass(render(0.55, (t) => {
  const f = 95 * (1 + 0.4 * Math.sin(Math.PI * Math.min(1, t / 0.55)));
  const pulse = 0.6 + 0.4 * Math.sin(2 * Math.PI * 24 * t);
  return (saw(f, t) * 0.6 + noise() * 0.5) * pulse * Math.sin(Math.PI * Math.min(1, t / 0.55));
}), 1200));

// Thornwheel tick
wav("tick", click(1800, 0.03));

// Splash: noise burst, low thump, then droplets
wav("splash", reverb(layer(1.0, [
  [0, lowpass(render(0.5, (t) => noise() * expd(t, 7) * Math.min(1, t * 200)), 4000), 1],
  [0, thump(60, 0.3), 0.6],
  ...[0.18, 0.26, 0.31, 0.4, 0.47].map((st, i) => [st, render(0.08, (t) => sin(900 + i * 230 + 2600 * t, t) * expd(t, 50)), 0.35]),
]), 0.3));

// Bubble pop: a quick upward blip
wav("bubble", render(0.12, (t) => sin(500 * (1 + 6 * t), t) * expd(t, 30) * Math.min(1, t * 600)));

// Shoal opening: shell click + bright coin chime
wav("shoal_open", reverb(layer(0.6, [
  [0, click(3200), 0.6], [0.02, bellTone(note(91), 0.5, 8), 0.7], [0.05, bellTone(note(98), 0.4, 10), 0.4],
]), 0.25));

// Cascade: a watery whoosh
wav("cascade", lowpass(render(0.5, (t) => noise() * Math.sin(Math.PI * t / 0.5) * (0.6 + 0.4 * sin(7, t))), 2200));

// Murloc gurgle (fallback when the game's murloc sounds are missing): a warbling burble
wav("gurgle", lowpass(render(0.7, (t) => {
  const f = 260 + 140 * Math.sin(2 * Math.PI * 9 * t) + 120 * Math.sin(2 * Math.PI * 2.5 * t);
  const am = 0.5 + 0.5 * Math.sin(2 * Math.PI * 17 * t);
  return (sq(f, t) * 0.5 + saw(f * 1.5, t) * 0.3 + noise() * 0.15) * am * Math.sin(Math.PI * Math.min(1, t / 0.7));
}), 1800));

// ---------------------------------------------------------------- Four Winds skin (Skywall)
// Storm cabinet: indigo sky, drifting cloud bands, a faint lightning fork, vignette
tga("cabinet_winds", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  let c = mixc(hex("#28306e"), hex("#070a22"), clamp(v * 1.15));
  const band = 0.5 + 0.5 * Math.sin(v * 18 + Math.sin(u * 7) * 1.6 + Math.sin(u * 17 + v * 5) * 0.6);
  c = mixc(c, hex("#8aa0e0"), Math.pow(band, 5) * 0.22 * (1 - v * 0.6));
  // a lightning fork down the left side
  const bx = 0.22 + 0.05 * Math.sin(v * 31) + 0.025 * Math.sin(v * 83);
  const bolt = Math.exp(-Math.pow((u - bx) / 0.004, 2)) * (v < 0.75 ? 1 : 0);
  const glowb = Math.exp(-Math.pow((u - bx) / 0.03, 2)) * (v < 0.75 ? 1 : 0);
  c = mixc(c, hex("#dfe8ff"), clamp(bolt * 0.55 + glowb * 0.12));
  for (let k = 0; k < 30; k++) {
    const sx = hash2(k, 2.7), sy = hash2(k, 9.1) * 0.55;
    const d = Math.hypot(u - sx, v - sy);
    if (d < 0.003) c = mixc(c, [1, 1, 1], 0.5);
  }
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0.01, 0.01, 0.05], vig * 0.85);
  return [...c, 1];
});

tga("panel_winds", 256, 256, (u, v) => {
  const d = rrect(u, v, 256, 256, 24, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = mixc(hex("#1a2156"), hex("#06081c"), v);
  if (d > -5) c = mixc(hex("#f0f4ff"), hex("#5868b8"), v); // silver to storm blue
  return [...c, a * 0.96];
});

tga("led_winds", 256, 64, (u, v) => {
  const d = rrect(u, v, 256, 64, 10, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = d > -3 ? mixc(hex("#e0e8ff"), hex("#4050a0"), v) : hex("#03041a");
  if (d <= -3 && d > -8) c = mixc(c, [0, 0, 0], 0.4);
  return [...c, a];
});

tga("tile_winds", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 9, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = mixc(hex("#1e2660"), hex("#070a20"), v);
  if (d > -2.2) c = mixc(hex("#e8eeff"), hex("#4858a8"), v);
  else if (d > -3.5) c = hex("#02030c");
  return [...c, a];
});
spinButtonCold("spin_winds", "#7f8cff", "#121648");
spinButtonCold("spin_winds_down", "#5a64c8", "#0a0c30");

// Storm Orb: a violet-blue sphere with a bright core and lightning cracks
tga("orb", 128, 128, (u, v) => {
  const x = (u - 0.5) * 2, y = (v - 0.5) * 2;
  const d = Math.hypot(x, y);
  if (d > 1) return [0, 0, 0, 0];
  const ang = Math.atan2(y, x);
  let c = mixc(hex("#f4f6ff"), hex("#5a3cc8"), clamp(d * 1.1));
  c = mixc(c, hex("#1a0e50"), Math.pow(d, 4) * 0.7);
  const crack = Math.max(0, Math.sin(ang * 5 + d * 9 + Math.sin(d * 23) * 0.8));
  c = mixc(c, hex("#c8e8ff"), Math.pow(crack, 30) * clamp(d * 1.5) * 0.9);
  const spec = Math.exp(-(Math.pow((x + 0.35) / 0.25, 2) + Math.pow((y + 0.42) / 0.16, 2)));
  c = mixc(c, [1, 1, 1], spec * 0.8);
  return [...c, smooth(1, 0.93, d)];
});

// Wisp (ambient particle): a soft cloud puff
tga("wisp", 64, 64, (u, v) => {
  const x = (u - 0.5) * 2, y = (v - 0.5) * 2;
  const d = Math.hypot(x * 0.8, y * 1.3);
  const lump = 0.12 * Math.sin(Math.atan2(y, x) * 4) ;
  return [0.85, 0.9, 1, clamp(Math.pow(clamp(1 - d - lump * d), 1.8) * 0.8)];
});

// Thunder: a crack, then a long rolling low rumble
wav("thunder", reverb(layer(2.4, [
  [0, lowpass(render(0.25, (t) => noise() * expd(t, 18)), 7000), 0.9],
  [0.05, lowpass(render(2.2, (t) => noise() * (0.6 + 0.4 * Math.sin(2 * Math.PI * 3.1 * t)) * expd(t, 1.6) * Math.min(1, t * 20)), 260), 1],
  [0, thump(42, 0.9), 0.6],
]), 0.45));

// Gust: filtered wind that swells and fades
wav("gust", lowpass(render(1.3, (t) => noise() * Math.pow(Math.sin(Math.PI * t / 1.3), 2) * (0.7 + 0.3 * Math.sin(2 * Math.PI * 2.2 * t))), 1400));

// Storm Orb landing: an electric zap over a bright ping
wav("orb_land", reverb(layer(0.7, [
  [0, render(0.25, (t) => sq(180 + 900 * expd(t, 9), t) * expd(t, 11) * (0.5 + 0.5 * noise())), 0.5],
  [0.02, bellTone(note(93), 0.5, 8), 0.7], [0.04, bellTone(note(100), 0.4, 10), 0.4],
]), 0.3));

// Tumble: an airy whoosh as symbols blow away
wav("tumble", lowpass(render(0.45, (t) => noise() * Math.sin(Math.PI * t / 0.45) * (0.6 + 0.4 * sin(11, t))), 3200));

// ---------------------------------------------------------------- Hallow's Treats skin (Hallow's End)
// Pumpkin night: purple dusk over a dark orchard, a harvest moon glow, jack-o-lantern grins, vignette
tga("cabinet_treats", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  // dusk sky: deep violet to plum, a big soft harvest moon with a clean rim
  let c = mixc(hex("#2a0e3c"), hex("#5a2050"), clamp(v * 1.4));
  const md = Math.hypot(u - 0.7, v - 0.2);
  c = mixc(c, hex("#ff9a3c"), Math.exp(-Math.pow(md / 0.2, 2)) * 0.35);
  if (md < 0.085) c = mixc(hex("#ffe2a0"), hex("#ffc060"), clamp(md / 0.085 + 0.15 * Math.sin(u * 60) * Math.sin(v * 50)));
  // far hills and near ground, crisp silhouettes
  const far = 0.66 + 0.03 * Math.sin(u * 9 + 1) + 0.015 * Math.sin(u * 23);
  if (v > far) c = mixc(c, hex("#1c0822"), 0.85);
  const near = 0.76 + 0.02 * Math.sin(u * 6 + 2);
  const sil = hex("#0b0310");
  if (v > near) c = sil;
  // tombstones
  for (let k = 0; k < 6; k++) {
    const tx = 0.1 + k * 0.16 + 0.03 * Math.sin(k * 7), tw = 0.035, th = 0.06 + 0.02 * ((k * 5) % 3);
    const top = near - th;
    if (Math.abs(u - tx) < tw && v > top + tw * 0.6 && v < near + 0.01) c = sil;
    if (Math.hypot((u - tx) / tw, (v - (top + tw * 0.6)) / (tw * 0.9)) < 1) c = sil;
  }
  // a fence along the ridge
  const fx = (u * 46) % 1;
  if (v > near - 0.045 && v < near && (fx < 0.18 || Math.abs(v - (near - 0.03)) < 0.004)) c = sil;
  // a gnarled tree on the left
  const tx = 0.16, base = near;
  const trunkW = 0.018 + (base - v) * 0.05 * 0 + 0.006 * Math.sin(v * 40);
  if (v > 0.42 && v < base && Math.abs(u - tx - 0.03 * Math.sin((base - v) * 9)) < trunkW * (0.6 + (v - 0.42) * 2.2)) c = sil;
  for (let k = 0; k < 5; k++) {
    const by = 0.45 + k * 0.05, dir = k % 2 ? 1 : -1, len = 0.16 - k * 0.02;
    const bx0 = tx + 0.03 * Math.sin((base - by) * 9);
    const tt = (u - bx0) * dir;
    if (tt > 0 && tt < len) {
      const yy = by - tt * (0.6 + 0.3 * k / 5) - 0.04 * Math.sin(tt * 30);
      if (Math.abs(v - yy) < 0.006 * (1 - tt / len) + 0.0015) c = sil;
    }
  }
  // stars
  const st = Math.sin(u * 912.3 + v * 1231.7) * 43758.5;
  if (v < 0.55 && st - Math.floor(st) > 0.9975) c = mixc(c, [1, 0.95, 0.9], 0.8);
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0.03, 0, 0.04], vig * 0.8);
  return [...c, 1];
});

tga("panel_treats", 256, 256, (u, v) => {
  const d = rrect(u, v, 256, 256, 24, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = mixc(hex("#2c0e36"), hex("#0c0410"), v);
  if (d > -5) c = mixc(hex("#ffd070"), hex("#c04a08"), v); // candle gold to pumpkin orange
  return [...c, a * 0.96];
});

tga("led_treats", 256, 64, (u, v) => {
  const d = rrect(u, v, 256, 64, 10, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = d > -3 ? mixc(hex("#ffe0a0"), hex("#a0400a"), v) : hex("#120408");
  if (d <= -3 && d > -8) c = mixc(c, [0, 0, 0], 0.4);
  return [...c, a];
});

tga("tile_treats", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 12, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = mixc(hex("#3a1446"), hex("#14061a"), v);
  if (d > -2.2) c = mixc(hex("#ffc870"), hex("#8a3008"), v);
  else if (d > -3.5) c = hex("#0a0208");
  return [...c, a];
});
spinButtonBone("spin_treats", "#ff8a1c", "#4a1400");
spinButtonBone("spin_treats_down", "#c8640c", "#300c00");

// A marked spot: sticky caramel glaze laid under a cell
tga("spot", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 12, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const drip = 0.5 + 0.5 * Math.sin(u * 21 + Math.sin(v * 9) * 2);
  let c = mixc(hex("#7a3a08"), hex("#ffb040"), clamp(0.3 + 0.5 * (1 - v) + 0.2 * drip));
  if (d > -2.5) c = mixc(hex("#ffe8b0"), hex("#9a4c08"), v);
  return [...c, a * 0.9];
});

// Leaf (ambient particle): an autumn leaf
tga("leaf", 32, 32, (u, v) => {
  const x = (u - 0.5) * 2, y = (v - 0.5) * 2;
  const r = Math.hypot(x * 1.6, y);
  const lobes = 0.85 + 0.15 * Math.cos(Math.atan2(y, x) * 5);
  if (r > lobes) return [0, 0, 0, 0];
  const vein = Math.exp(-Math.pow(x / 0.06, 2)) * 0.4;
  return [...mixc([1, 0.55, 0.15], [0.7, 0.2, 0.05], clamp(r + vein)), smooth(lobes, lobes - 0.08, r)];
});

// Chomp: a crunchy bite
wav("chomp", lowpass(layer(0.3, [
  [0, render(0.12, (t) => noise() * expd(t, 30)), 1], [0.09, render(0.1, (t) => noise() * expd(t, 40)), 0.7], [0, thump(140, 0.15), 0.5],
]), 5000));

// Candle lighting: a soft whoomp and a rising chime
wav("candle", reverb(layer(0.9, [
  [0, lowpass(render(0.3, (t) => noise() * Math.sin(Math.PI * t / 0.3)), 1800), 0.7],
  [0.08, bellTone(note(86), 0.6, 6), 0.6], [0.16, bellTone(note(93), 0.5, 7), 0.5],
]), 0.35));

// Evil laugh (fallback when the Horseman's laughs are missing): a descending cackle
wav("laugh", reverb(lowpass(render(1.4, (t) => {
  const k = Math.floor(t / 0.16), ph = (t % 0.16) / 0.16;
  const f = 210 - k * 14;
  return (saw(f, t) * 0.6 + sq(f * 2, t) * 0.2) * Math.sin(Math.PI * Math.min(1, ph * 1.4)) * Math.min(1, (1.4 - t) * 3);
}), 1500), 0.5));

// ---------------------------------------------------------------- Most Wanted skin (Westfall)
// Westfall dusk: a burnt-orange sky over dark fields, a windmill silhouette, weathered plank frame
tga("cabinet_wanted", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  let c = mixc(hex("#e07a30"), hex("#3a1208"), clamp(v * 1.3));
  const sun = Math.exp(-Math.pow(Math.hypot(u - 0.25, v - 0.42) / 0.1, 2));
  c = mixc(c, hex("#ffd890"), sun * 0.6);
  // rolling fields
  const hill = 0.62 + 0.04 * Math.sin(u * 7) + 0.02 * Math.sin(u * 19 + 1);
  if (v > hill) c = mixc(hex("#2a1206"), hex("#120602"), clamp((v - hill) * 3));
  // windmill silhouette
  const mx = 0.74, my = 0.5;
  const tower = Math.abs(u - mx) < 0.018 + (v - my) * 0.06 && v > my && v < hill + 0.02;
  const ang = Math.atan2(v - my, u - mx), rr = Math.hypot(u - mx, v - my);
  const blade = rr < 0.13 && Math.abs(Math.sin(ang * 2 + 0.4)) < 0.12;
  if (tower || blade) c = hex("#1a0804");
  // planks around the edge
  const edge = Math.max(Math.abs(x), Math.abs(y));
  if (edge > 0.44) {
    const plank = 0.5 + 0.5 * Math.sin((Math.abs(x) > Math.abs(y) ? v : u) * 80 + Math.sin(u * 13) * 2);
    c = mixc(hex("#5a3416"), hex("#2a1408"), plank * 0.6 + (edge - 0.44) * 4);
  }
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0.05, 0.01, 0], vig * 0.8);
  return [...c, 1];
});

tga("panel_wanted", 256, 256, (u, v) => {
  const d = rrect(u, v, 256, 256, 18, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const grain = 0.5 + 0.5 * Math.sin(v * 90 + Math.sin(u * 11) * 3);
  let c = mixc(hex("#3a2010"), hex("#1a0c04"), clamp(v * 0.8 + grain * 0.2));
  if (d > -5) c = mixc(hex("#e8c070"), hex("#8a1a10"), v); // brass to Defias red
  return [...c, a * 0.96];
});

tga("led_wanted", 256, 64, (u, v) => {
  const d = rrect(u, v, 256, 64, 8, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = d > -3 ? mixc(hex("#f0d090"), hex("#7a4a18"), v) : hex("#140804");
  if (d <= -3 && d > -8) c = mixc(c, [0, 0, 0], 0.4);
  return [...c, a];
});

// parchment tiles, like a wanted poster
tga("tile_wanted", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 6, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const stain = 0.5 + 0.5 * Math.sin(u * 9 + v * 7) * Math.sin(v * 13 - u * 5);
  let c = mixc(hex("#5a3a1c"), hex("#2a180a"), clamp(v * 0.7 + stain * 0.3));
  if (d > -2.2) c = mixc(hex("#e8c890"), hex("#7a4418"), v);
  else if (d > -3.5) c = hex("#120804");
  return [...c, a];
});
spinButton("spin_wanted", "#c83a1c", "#3a0a04");
spinButton("spin_wanted_down", "#962a10", "#240602");

// ---------------------------------------------------------------- Booty Bay Boys skin (Booty Bay)
// a pink-and-gold sunset over the harbour, a pirate ship and a palm, rope round the edge
tga("cabinet_booty", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  let c = mixc(hex("#ff9a6a"), hex("#6a2a6a"), clamp(v * 1.5));
  const sun = Math.exp(-Math.pow(Math.hypot(u - 0.62, v - 0.5) / 0.09, 2));
  c = mixc(c, hex("#fff0a0"), sun * 0.7);
  // the sea, with the sun's path on it
  const sea = 0.56;
  if (v > sea) {
    c = mixc(hex("#2a5a8a"), hex("#0a1830"), clamp((v - sea) * 2.4));
    const glint = Math.exp(-Math.pow((u - 0.62) / 0.05, 2)) * (0.5 + 0.5 * Math.sin(v * 160 + Math.sin(u * 40) * 2));
    c = mixc(c, hex("#ffd890"), glint * 0.5 * clamp(1 - (v - sea) * 2));
  }
  // a ship: hull and two sails
  const sx = 0.36, sy = sea;
  const hull = v > sy - 0.035 && v < sy + 0.005 && Math.abs(u - sx) < 0.11 - (v - (sy - 0.035)) * 0.9;
  const mast = Math.abs(u - sx) < 0.004 && v > sy - 0.19 && v < sy;
  const sail1 = v > sy - 0.17 && v < sy - 0.06 && u > sx - 0.07 + (sy - 0.06 - v) * 0.2 && u < sx - 0.006;
  const sail2 = v > sy - 0.15 && v < sy - 0.05 && u > sx + 0.006 && u < sx + 0.06 - (sy - 0.05 - v) * 0.2;
  if (hull || mast) c = hex("#1a0a10");
  if (sail1 || sail2) c = mixc(hex("#3a1a24"), hex("#1a0a10"), 0.4);
  // a palm leaning in from the right
  const px = 0.88 - (0.75 - v) * 0.12;
  if (v > 0.32 && v < 0.75 && Math.abs(u - px) < 0.012) c = hex("#1a0a10");
  const fx = 0.86, fy = 0.31, fr = Math.hypot(u - fx, v - fy), fa = Math.atan2(v - fy, u - fx);
  if (fr < 0.13 && Math.abs(Math.sin(fa * 3)) < 0.18 - fr * 0.9) c = hex("#1a0a10");
  // rope round the edge
  const edge = Math.max(Math.abs(x), Math.abs(y));
  if (edge > 0.445) {
    const along = Math.abs(x) > Math.abs(y) ? v : u;
    const twist = 0.5 + 0.5 * Math.sin(along * 140 + (edge - 0.445) * 220);
    c = mixc(hex("#e8c890"), hex("#7a5428"), twist);
  }
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0.06, 0.01, 0.05], vig * 0.75);
  return [...c, 1];
});

tga("panel_booty", 256, 256, (u, v) => {
  const d = rrect(u, v, 256, 256, 18, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const wave = 0.5 + 0.5 * Math.sin(u * 40 + Math.sin(v * 9) * 3);
  let c = mixc(hex("#1a3050"), hex("#0a1424"), clamp(v * 0.8 + wave * 0.15));
  if (d > -5) c = mixc(hex("#ffd8a0"), hex("#d0508a"), v); // gold to sunset pink
  return [...c, a * 0.96];
});

tga("led_booty", 256, 64, (u, v) => {
  const d = rrect(u, v, 256, 64, 8, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = d > -3 ? mixc(hex("#ffd8b0"), hex("#a03a6a"), v) : hex("#08101c");
  if (d <= -3 && d > -8) c = mixc(c, [0, 0, 0], 0.4);
  return [...c, a];
});

// sun-bleached deck planks
tga("tile_booty", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 6, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const grain = 0.5 + 0.5 * Math.sin(v * 60 + Math.sin(u * 8) * 2);
  let c = mixc(hex("#3a4a5a"), hex("#1a2430"), clamp(v * 0.6 + grain * 0.25));
  if (d > -2.2) c = mixc(hex("#ffd0a0"), hex("#8a3a5a"), v);
  else if (d > -3.5) c = hex("#0a0c14");
  return [...c, a];
});
spinButton("spin_booty", "#e0508a", "#3a0a24");
spinButton("spin_booty_down", "#b03a6a", "#24061a");

// ---------------------------------------------------------------- Onyxia's Hoard skin (Onyxia's Lair)
// a dark lair: lava cracks glowing through black rock, a heap of gold, a dragon's wing over it all
tga("cabinet_onyxia", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  let c = mixc(hex("#2a0c2a"), hex("#0a0208"), clamp(Math.hypot(x, y) * 1.6));
  // lava cracks
  const crack = Math.abs(Math.sin(u * 23 + Math.sin(v * 11) * 2.4) * Math.sin(v * 17 + Math.sin(u * 7) * 3));
  const lava = Math.exp(-Math.pow(crack / 0.05, 2)) * clamp((v - 0.35) * 2);
  c = mixc(c, hex("#ff6a10"), lava * 0.8);
  // the hoard: a mound of gold at the bottom
  const mound = 0.86 - 0.16 * Math.exp(-Math.pow((u - 0.5) / 0.28, 2));
  if (v > mound) {
    const glint = 0.5 + 0.5 * Math.sin(u * 90) * Math.sin(v * 110);
    c = mixc(hex("#ffd060"), hex("#7a4010"), clamp((v - mound) * 4 + glint * 0.3));
  }
  // a dragon's wing: ribs fanning from the top left
  const wx = 0.08, wy = 0.06, wr = Math.hypot(u - wx, v - wy), wa = Math.atan2(v - wy, u - wx);
  if (wr < 0.62 && wa > 0.05 && wa < 1.2) {
    const rib = Math.abs(Math.sin(wa * 9));
    const membrane = wr < 0.62 - 0.1 * Math.abs(Math.sin(wa * 4.5));
    if (rib < 0.06) c = hex("#120410");
    else if (membrane) c = mixc(c, hex("#1a0618"), 0.75);
  }
  // obsidian edge with a fiery rim
  const edge = Math.max(Math.abs(x), Math.abs(y));
  if (edge > 0.445) c = mixc(hex("#ff8a30"), hex("#3a0a2a"), clamp((edge - 0.445) * 30));
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0.03, 0, 0.03], vig * 0.7);
  return [...c, 1];
});

tga("panel_onyxia", 256, 256, (u, v) => {
  const d = rrect(u, v, 256, 256, 18, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const smoke = 0.5 + 0.5 * Math.sin(u * 13 + Math.sin(v * 7) * 3);
  let c = mixc(hex("#2a0a2a"), hex("#0c020c"), clamp(v * 0.8 + smoke * 0.15));
  if (d > -5) c = mixc(hex("#ffb040"), hex("#a02a10"), v);
  return [...c, a * 0.96];
});

tga("led_onyxia", 256, 64, (u, v) => {
  const d = rrect(u, v, 256, 64, 8, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = d > -3 ? mixc(hex("#ffc060"), hex("#8a2a8a"), v) : hex("#0c040c");
  if (d <= -3 && d > -8) c = mixc(c, [0, 0, 0], 0.4);
  return [...c, a];
});

// obsidian scale
tga("tile_onyxia", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 6, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const scale = 0.5 + 0.5 * Math.sin(u * 30 + Math.abs(Math.sin(v * 15)) * 6);
  let c = mixc(hex("#3a1a3a"), hex("#140614"), clamp(v * 0.6 + scale * 0.25));
  if (d > -2.2) c = mixc(hex("#ffb050"), hex("#7a2010"), v);
  else if (d > -3.5) c = hex("#0a020a");
  return [...c, a];
});
spinButton("spin_onyxia", "#f06a18", "#3a0a20");
spinButton("spin_onyxia_down", "#c04a10", "#240614");

// ---------------------------------------------------------------- Mulgore Gold skin (Mulgore)
// golden plains at sunset, a mesa with Thunder Bluff's totems, tall grass, a hide-and-wood frame
tga("cabinet_kodo", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  let c = mixc(hex("#ffb050"), hex("#7a3a2a"), clamp(v * 1.4));
  const sun = Math.exp(-Math.pow(Math.hypot(u - 0.3, v - 0.48) / 0.1, 2));
  c = mixc(c, hex("#fff0b0"), sun * 0.75);
  // the mesa with totem poles on top
  const mesa = v > 0.36 && v < 0.6 && u > 0.55 && u < 0.92 - (0.6 - v) * 0.15;
  if (mesa) c = mixc(hex("#5a2a18"), hex("#2a1008"), (v - 0.36) * 3);
  for (const tx of [0.62, 0.7, 0.8]) if (Math.abs(u - tx) < 0.008 && v > 0.27 && v < 0.37) c = hex("#2a1008");
  // the plains, with tall grass
  if (v > 0.6) {
    const grass = 0.5 + 0.5 * Math.sin(u * 220 + Math.sin(v * 30) * 3);
    c = mixc(hex("#d8a040"), hex("#5a3a10"), clamp((v - 0.6) * 2.2 + grass * 0.25));
  }
  // hide-and-wood frame
  const edge = Math.max(Math.abs(x), Math.abs(y));
  if (edge > 0.445) {
    const stitch = Math.abs(Math.sin((Math.abs(x) > Math.abs(y) ? v : u) * 120)) > 0.9;
    c = stitch ? hex("#f0d8a0") : mixc(hex("#a06a30"), hex("#4a2a10"), clamp((edge - 0.445) * 20));
  }
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0.05, 0.02, 0], vig * 0.7);
  return [...c, 1];
});

tga("panel_kodo", 256, 256, (u, v) => {
  const d = rrect(u, v, 256, 256, 18, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const hide = 0.5 + 0.5 * Math.sin(u * 17 + Math.sin(v * 13) * 2);
  let c = mixc(hex("#3a2410"), hex("#1a0e04"), clamp(v * 0.8 + hide * 0.15));
  if (d > -5) c = mixc(hex("#ffd070"), hex("#a05a20"), v);
  return [...c, a * 0.96];
});

tga("led_kodo", 256, 64, (u, v) => {
  const d = rrect(u, v, 256, 64, 8, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = d > -3 ? mixc(hex("#ffe0a0"), hex("#a06020"), v) : hex("#140a02");
  if (d <= -3 && d > -8) c = mixc(c, [0, 0, 0], 0.4);
  return [...c, a];
});

// tanned hide
tga("tile_kodo", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 6, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const grain = 0.5 + 0.5 * Math.sin(u * 23 + Math.sin(v * 19) * 2);
  let c = mixc(hex("#5a3a1a"), hex("#2a1808"), clamp(v * 0.6 + grain * 0.2));
  if (d > -2.2) c = mixc(hex("#ffd890"), hex("#8a5020"), v);
  else if (d > -3.5) c = hex("#140a02");
  return [...c, a];
});
spinButton("spin_kodo", "#f0a830", "#3a2006");
spinButton("spin_kodo_down", "#c08020", "#241404");

// ---------------------------------------------------------------- Queen Azshara skin (Zin-Azshari)
// a moonlit palace over the Well of Eternity: night sky, a crescent moon, spires, a glowing
// whirl of water below, silver-and-pearl trim
tga("cabinet_azshara", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  let c = mixc(hex("#1a2a6a"), hex("#05081a"), clamp(v * 1.2));
  const stars = (Math.sin(u * 913) * Math.sin(v * 677)) > 0.985 ? 1 : 0;
  c = mixc(c, hex("#e0e8ff"), stars * 0.8 * clamp(1 - v * 1.6));
  // a crescent moon
  const m1 = Math.hypot(u - 0.72, v - 0.2), m2 = Math.hypot(u - 0.75, v - 0.18);
  if (m1 < 0.07 && m2 > 0.06) c = hex("#e8f0ff");
  // palace spires
  for (const [sx, h] of [[0.18, 0.28], [0.26, 0.2], [0.34, 0.32], [0.42, 0.24]]) {
    const top = 0.62 - h, w = 0.018 + (v - top) * 0.08;
    if (v > top && v < 0.62 && Math.abs(u - sx) < w) c = mixc(hex("#2a1a5a"), hex("#100828"), (v - top) * 3);
  }
  // the Well of Eternity: a glowing whirl
  if (v > 0.62) {
    const wr = Math.hypot((u - 0.5) * 1.2, (v - 0.82) * 2.4), wa = Math.atan2(v - 0.82, u - 0.5);
    const swirl = 0.5 + 0.5 * Math.sin(wa * 3 + wr * 30);
    c = mixc(hex("#2a5aff"), hex("#081040"), clamp(wr * 1.6 - swirl * 0.25));
    c = mixc(c, hex("#a0e0ff"), Math.exp(-wr * 6) * 0.8);
  }
  const edge = Math.max(Math.abs(x), Math.abs(y));
  if (edge > 0.445) {
    const pearl = Math.abs(Math.sin((Math.abs(x) > Math.abs(y) ? v : u) * 90)) > 0.85;
    c = pearl ? hex("#f0f0ff") : mixc(hex("#b0c0e0"), hex("#3a4a7a"), clamp((edge - 0.445) * 20));
  }
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0, 0.01, 0.05], vig * 0.7);
  return [...c, 1];
});

tga("panel_azshara", 256, 256, (u, v) => {
  const d = rrect(u, v, 256, 256, 18, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const wave = 0.5 + 0.5 * Math.sin(u * 21 + Math.sin(v * 11) * 3);
  let c = mixc(hex("#14204a"), hex("#060a1c"), clamp(v * 0.8 + wave * 0.15));
  if (d > -5) c = mixc(hex("#d8e8ff"), hex("#5a6ab0"), v);
  return [...c, a * 0.96];
});

tga("led_azshara", 256, 64, (u, v) => {
  const d = rrect(u, v, 256, 64, 8, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = d > -3 ? mixc(hex("#e0ecff"), hex("#5a4ab0"), v) : hex("#04081a");
  if (d <= -3 && d > -8) c = mixc(c, [0, 0, 0], 0.4);
  return [...c, a];
});

// moonlit marble
tga("tile_azshara", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 6, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const vein = Math.abs(Math.sin(u * 9 + Math.sin(v * 14) * 2.5));
  let c = mixc(hex("#2a3a7a"), hex("#0c1230"), clamp(v * 0.6 + vein * 0.2));
  if (d > -2.2) c = mixc(hex("#e8f0ff"), hex("#6a6ac0"), v);
  else if (d > -3.5) c = hex("#04061a");
  return [...c, a];
});
spinButton("spin_azshara", "#5a8aff", "#0a1040");
spinButton("spin_azshara_down", "#3a6ae0", "#060a2a");

tga("cabinet_vault", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  // carved stone hall, lit by the forge below
  let c = mixc(hex("#3a3028"), hex("#14100c"), clamp(v * 0.9));
  const brick = (Math.abs(Math.sin(v * 40)) < 0.06 || Math.abs(Math.sin(u * 22 + Math.floor(v * 40 / Math.PI) * 1.6)) < 0.05) ? 1 : 0;
  c = mixc(c, hex("#0a0806"), brick * 0.6);
  // the round vault door
  const dr = Math.hypot(x * 1.15, (v - 0.32) * 1.3);
  if (dr < 0.2) {
    const ring = Math.abs(dr - 0.17) < 0.012 || Math.abs(dr - 0.06) < 0.01;
    const spoke = Math.abs(Math.sin(Math.atan2(v - 0.32, x) * 4)) < 0.08 && dr > 0.06 && dr < 0.17;
    c = mixc(hex("#c0a060"), hex("#5a4020"), dr * 4);
    if (ring || spoke) c = hex("#f0d890");
  }
  // forge glow from the floor
  c = mixc(c, hex("#ff7020"), clamp((v - 0.7) * 2.4) * 0.55);
  const edge = Math.max(Math.abs(x), Math.abs(y));
  if (edge > 0.445) {
    const rivet = (Math.abs(Math.sin((Math.abs(x) > Math.abs(y) ? v : u) * 60)) > 0.92) ? 1 : 0;
    c = rivet ? hex("#ffe0a0") : mixc(hex("#b08a50"), hex("#4a3418"), clamp((edge - 0.445) * 20));
  }
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0.03, 0.02, 0.01], vig * 0.7);
  return [...c, 1];
});

tga("panel_vault", 256, 256, (u, v) => {
  const d = rrect(u, v, 256, 256, 18, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const grain = 0.5 + 0.5 * Math.sin(u * 37 + Math.sin(v * 9) * 2);
  let c = mixc(hex("#2a2218"), hex("#0e0a06"), clamp(v * 0.8 + grain * 0.12));
  if (d > -5) c = mixc(hex("#f0d8a0"), hex("#7a5a28"), v);
  return [...c, a * 0.96];
});

tga("led_vault", 256, 64, (u, v) => {
  const d = rrect(u, v, 256, 64, 8, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = d > -3 ? mixc(hex("#f0dca0"), hex("#8a5a20"), v) : hex("#0c0804");
  if (d <= -3 && d > -8) c = mixc(c, [0, 0, 0], 0.4);
  return [...c, a];
});

// polished steel with a brass rim
tga("tile_vault", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 6, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const brush = 0.5 + 0.5 * Math.sin(u * 3 + v * 70);
  let c = mixc(hex("#5a5a60"), hex("#1c1c22"), clamp(v * 0.7 + brush * 0.12));
  if (d > -2.2) c = mixc(hex("#f8e0a0"), hex("#8a6028"), v);
  else if (d > -3.5) c = hex("#0a0806");
  return [...c, a];
});
spinButton("spin_vault", "#e09040", "#3a1c08");
spinButton("spin_vault_down", "#c07028", "#2a1204");

// ---- table games ----
function tableCabinet(name, top, bottom, accent, rim, deco) {
  tga(name, 512, 512, (u, v) => {
    const x = u - 0.5, y = v - 0.5;
    let c = mixc(hex(top), hex(bottom), clamp(v * 1.1));
    c = deco(u, v, c);
    const edge = Math.max(Math.abs(x), Math.abs(y));
    if (edge > 0.445) {
      const stud = Math.abs(Math.sin((Math.abs(x) > Math.abs(y) ? v : u) * 70)) > 0.9;
      c = stud ? hex(accent) : mixc(hex(rim), hex("#1a0e06"), clamp((edge - 0.445) * 20));
    }
    const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
    c = mixc(c, [0.02, 0.01, 0.01], vig * 0.7);
    return [...c, 1];
  });
}
function tablePanel(name, a, b, trim1, trim2) {
  tga(name, 256, 256, (u, v) => {
    const d = rrect(u, v, 256, 256, 18, 1);
    if (d > 1) return [0, 0, 0, 0];
    let c = mixc(hex(a), hex(b), clamp(v * 0.9));
    if (d > -5) c = mixc(hex(trim1), hex(trim2), v);
    return [...c, clamp(1 - d) * 0.96];
  });
}
function tableLed(name, trim1, trim2, face) {
  tga(name, 256, 64, (u, v) => {
    const d = rrect(u, v, 256, 64, 8, 1);
    if (d > 1) return [0, 0, 0, 0];
    let c = d > -3 ? mixc(hex(trim1), hex(trim2), v) : hex(face);
    if (d <= -3 && d > -8) c = mixc(c, [0, 0, 0], 0.4);
    return [...c, clamp(1 - d)];
  });
}
function tableTile(name, a, b, trim1, trim2, grain) {
  tga(name, 64, 64, (u, v) => {
    const d = rrect(u, v, 64, 64, 6, 0.5);
    if (d > 1) return [0, 0, 0, 0];
    let c = mixc(hex(a), hex(b), clamp(v * 0.7 + grain(u, v) * 0.15));
    if (d > -2.2) c = mixc(hex(trim1), hex(trim2), v);
    else if (d > -3.5) c = hex("#060404");
    return [...c, clamp(1 - d)];
  });
}

// Steamwheedle Roulette: red felt, brass, a goblin sun of gears
tableCabinet("cabinet_roulette", "#6a1410", "#1a0404", "#ffd070", "#b07a30", (u, v, c) => {
  const r = Math.hypot(u - 0.5, (v - 0.3) * 1.2), a = Math.atan2(v - 0.3, u - 0.5);
  if (r < 0.24) c = mixc(c, hex("#d8a040"), (0.5 + 0.5 * Math.sin(a * 12)) * clamp((0.24 - r) * 8) * 0.5);
  if (v > 0.62) c = mixc(c, hex("#0e4a22"), 0.85);
  return c;
});
tablePanel("panel_roulette", "#3a0a08", "#120202", "#f0c870", "#7a4a18");
tableLed("led_roulette", "#f0c870", "#7a2a10", "#100202");
tableTile("tile_roulette", "#5a1410", "#200404", "#f0c870", "#7a4a18", (u, v) => Math.abs(Math.sin(u * 40)));
spinButton("spin_roulette", "#e04030", "#3a0806");
spinButton("spin_roulette_down", "#c02818", "#2a0402");
{
  const W = [0, 32, 15, 19, 4, 21, 2, 25, 17, 34, 6, 27, 13, 36, 11, 30, 8, 23, 10, 5, 24, 16, 33, 1, 20, 14, 31, 9, 22, 18, 29, 7, 28, 12, 35, 3, 26];
  const RED = new Set([1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36]);
  const step = Math.PI * 2 / 37;
  tga("roulette_wheel", 256, 256, (u, v) => {
    const x = u - 0.5, y = 0.5 - v, r = Math.hypot(x, y);
    if (r > 0.5) return [0, 0, 0, 0];
    let phi = Math.atan2(x, y); if (phi < 0) phi += Math.PI * 2;
    const i = Math.floor((phi + step / 2) / step) % 37;
    const local = ((phi + step / 2) % step) / step;
    let c;
    if (r > 0.47) c = mixc(hex("#e8c070"), hex("#6a4010"), (r - 0.47) * 30);          // brass rim
    else if (r > 0.36) {                                                              // number ring
      const n = W[i];
      c = n === 0 ? hex("#18a040") : (RED.has(n) ? hex("#c81810") : hex("#141418"));
      if (local < 0.04 || local > 0.96) c = hex("#e0c070");                            // frets
    } else if (r > 0.33) c = hex("#d8b060");
    else {                                                                            // the cone and its spokes
      c = mixc(hex("#7a4a20"), hex("#2a1406"), r * 2.5);
      const spoke = Math.abs(Math.sin(phi * 2)) < 0.06 && r > 0.06;
      if (spoke || r < 0.05) c = mixc(hex("#f0d080"), hex("#9a7030"), r * 3);
    }
    const a = r > 0.49 ? clamp((0.5 - r) * 100) : 1;
    return [...c, a];
  });
}

// Tinker Town Keno: steel blue, rivets, a gear wheel
tableCabinet("cabinet_keno", "#1a3050", "#060c18", "#a0e0ff", "#7a8a9a", (u, v, c) => {
  const r = Math.hypot(u - 0.5, (v - 0.28) * 1.1), a = Math.atan2(v - 0.28, u - 0.5);
  const teeth = 0.2 + 0.02 * Math.sign(Math.sin(a * 16));
  if (r < teeth && r > 0.08) c = mixc(hex("#8aa0b8"), hex("#3a4a5a"), r * 4);
  if (Math.abs(Math.sin(u * 60)) > 0.97 && v > 0.55) c = mixc(c, hex("#40c0ff"), 0.35);
  return c;
});
tablePanel("panel_keno", "#0e1e34", "#040810", "#b0e0ff", "#3a5a7a");
tableLed("led_keno", "#b0e0ff", "#2a4a6a", "#02060c");
tableTile("tile_keno", "#2a4a6a", "#0a1626", "#c0e8ff", "#4a6a8a", (u, v) => Math.abs(Math.sin(v * 30)));
spinButton("spin_keno", "#40a8ff", "#08203a");
spinButton("spin_keno_down", "#2888e0", "#04142a");

// Grim Guzzler Dice: dark wood, lava glow, ale
tableCabinet("cabinet_dice", "#4a2410", "#140804", "#ffb050", "#8a5a28", (u, v, c) => {
  const plank = Math.abs(Math.sin(u * 26)) < 0.05 ? 0.5 : 0;
  c = mixc(c, hex("#0a0402"), plank);
  c = mixc(c, hex("#ff5010"), clamp((v - 0.75) * 3) * 0.5);
  const mug = Math.hypot((u - 0.5) * 1.4, (v - 0.3) * 1.2);
  if (mug < 0.12) c = mixc(hex("#ffc040"), hex("#a06010"), mug * 6);
  if (mug < 0.12 && v < 0.24) c = hex("#fff0d0");
  return c;
});
tablePanel("panel_dice", "#2a1408", "#0c0402", "#ffc070", "#7a4a18");
tableLed("led_dice", "#ffc070", "#7a3a10", "#0c0402");
tableTile("tile_dice", "#6a3c1c", "#2a1408", "#d0a060", "#5a3410", (u, v) => Math.abs(Math.sin(u * 9 + Math.sin(v * 5) * 2)));
spinButton("spin_dice", "#e08a30", "#3a1a06");
spinButton("spin_dice_down", "#c06a18", "#2a1002");

// Undermine Blackjack: green baize, gold trim, the four suits in a fan
tableCabinet("cabinet_blackjack", "#0e3a22", "#020a06", "#ffd870", "#a07a30", (u, v, c) => {
  // a dealer's arc of gold across the felt
  const arc = Math.hypot(u - 0.5, (v - 0.05) * 1.25);
  if (Math.abs(arc - 0.42) < 0.008) c = mixc(c, hex("#e0b850"), 0.8);
  // four suit pips in a fan up top
  const pips = [[0.38, 0.2], [0.46, 0.17], [0.54, 0.17], [0.62, 0.2]];
  for (let k = 0; k < 4; k++) {
    const [px, py] = pips[k];
    const dx = (u - px) * 18, dy = (v - py) * 18;
    let inside;
    if (k === 1) inside = Math.abs(dx) + Math.abs(dy) * 0.75 < 0.9;                       // diamond
    else if (k === 2) inside = (Math.hypot(dx + 0.38, dy + 0.25) < 0.45 || Math.hypot(dx - 0.38, dy + 0.25) < 0.45 || (dy > -0.2 && Math.abs(dx) < 0.82 - dy * 0.9 && dy < 0.85)); // heart
    else if (k === 0) inside = (Math.hypot(dx + 0.38, dy - 0.2) < 0.42 || Math.hypot(dx - 0.38, dy - 0.2) < 0.42 || (dy < 0.3 && Math.abs(dx) < 0.8 + dy * 0.9 && dy > -0.85) || (Math.abs(dx) < 0.1 && dy > 0 && dy < 0.85)); // spade
    else inside = Math.hypot(dx, dy + 0.4) < 0.36 || Math.hypot(dx - 0.4, dy + 0.05) < 0.36 || Math.hypot(dx + 0.4, dy + 0.05) < 0.36 || (Math.abs(dx) < 0.1 && dy > 0 && dy < 0.85); // club
    if (inside) c = mixc(c, (k === 1 || k === 2) ? hex("#c82818") : hex("#0a0a0c"), 0.75);
  }
  return c;
});
tablePanel("panel_blackjack", "#0a2a18", "#020a04", "#f0d080", "#6a5018");
tableLed("led_blackjack", "#f0d080", "#2a5a30", "#020a04");
tableTile("tile_blackjack", "#0e3a22", "#04140a", "#f0d080", "#6a5018", (u, v) => Math.abs(Math.sin((u + v) * 30)));
spinButton("spin_blackjack", "#30b060", "#063a16");
spinButton("spin_blackjack_down", "#209048", "#042a0e");

// a duel reel: a tall red-and-gold blaze laid over the whole reel
tga("duelreel", 64, 256, (u, v) => {
  const x = (u - 0.5) * 2;
  const flick = 0.6 + 0.4 * Math.sin(v * 40 + Math.sin(u * 17) * 3);
  const core = Math.exp(-Math.pow(x / 0.55, 2));
  const edge = Math.exp(-Math.pow((Math.abs(x) - 0.92) / 0.06, 2));
  const c = mixc(hex("#ffd060"), hex("#c01808"), clamp(Math.abs(x) * 1.1 + 0.2 * flick));
  return [...c, clamp(core * 0.55 * flick + edge * 0.9)];
});

// dust (ambient particle): a soft puff of Westfall dust
tga("dust", 32, 32, (u, v) => {
  const r = Math.hypot(u - 0.5, v - 0.5) * 2;
  const lumpy = 0.75 + 0.25 * Math.sin(Math.atan2(v - 0.5, u - 0.5) * 3 + u * 5);
  return [0.85, 0.65, 0.4, clamp(1 - r / lumpy) * 0.8];
});

// Gunshot: a sharp crack and a rolling echo
wav("gunshot", reverb(layer(1.0, [
  [0, render(0.05, (t) => noise() * expd(t, 60)), 1],
  [0, thump(70, 0.3), 0.8],
  [0.01, lowpass(render(0.6, (t) => noise() * expd(t, 7)), 900), 0.6],
]), 0.45));

// Ricochet: a whining zing
wav("ricochet", reverb(render(0.5, (t) => {
  const f = 3200 - t * 4200;
  return (sin(f, t) * 0.6 + noise() * 0.15) * expd(t, 5) * Math.min(1, t * 80);
}), 0.3));

// Duel stinger: a lonesome whistled call
wav("whistle", reverb(layer(1.8, [
  [0, render(0.5, (t) => sin(note(81) * (1 + 0.01 * Math.sin(t * 30)), t) * Math.sin(Math.PI * t / 0.5)), 0.6],
  [0.5, render(0.9, (t) => sin(note(76 + 3 * Math.min(1, t * 2)) * (1 + 0.012 * Math.sin(t * 32)), t) * Math.sin(Math.PI * t / 0.9)), 0.6],
  [0.4, render(0.3, (t) => saw(note(45), t) * expd(t, 9)), 0.25],
]), 0.6));

// Card flip / chip: the Dead Man's Hand collects
wav("card", layer(0.25, [
  [0, render(0.04, (t) => noise() * expd(t, 90)), 0.8],
  [0.03, bellTone(note(88), 0.2, 14), 0.4],
]));

// ---------------------------------------------------------------- Gilneas Moonrage skin (worgen)
// Gilneas at night: a huge pale moon in green-grey fog over steep gabled rooftops, iron frame
tga("cabinet_worgen", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  let c = mixc(hex("#2a3a34"), hex("#070c0a"), clamp(v * 1.2));
  const md = Math.hypot(u - 0.66, v - 0.3);
  const moon = clamp((0.12 - md) * 60);
  const halo = Math.exp(-Math.pow(md / 0.24, 2));
  c = mixc(c, hex("#8fa89a"), halo * 0.45);
  c = mixc(c, mixc(hex("#f2f4e6"), hex("#c8cfb8"), clamp(0.5 + 0.5 * Math.sin(u * 40) * Math.sin(v * 33))), moon);
  // fog bands
  const fog = 0.5 + 0.5 * Math.sin(u * 9 + Math.sin(v * 7) * 2 + v * 4);
  c = mixc(c, hex("#5a7066"), fog * 0.12 * clamp(1 - Math.abs(v - 0.55) * 3));
  // gabled rooftops and chimneys
  const k = Math.floor(u * 7), f = u * 7 - k;
  const h0 = 0.6 + 0.05 * Math.sin(k * 2.7);
  const roof = h0 - 0.12 * (1 - Math.abs(f - 0.5) * 2);
  const chimney = Math.abs(f - 0.72) < 0.05 && v > roof - 0.06 + 0.02 * Math.sin(k);
  if (v > roof || chimney) {
    c = mixc(hex("#0c1310"), hex("#040705"), clamp((v - roof) * 2));
    const win = Math.abs(f - 0.35) < 0.06 && v > h0 + 0.05 && v < h0 + 0.1 && (k % 3 !== 1);
    if (win) c = hex("#c89a40");
  }
  // wrought-iron frame
  const edge = Math.max(Math.abs(x), Math.abs(y));
  if (edge > 0.44) {
    const rivet = Math.pow(0.5 + 0.5 * Math.sin((Math.abs(x) > Math.abs(y) ? v : u) * 120), 12);
    c = mixc(hex("#3a4440"), hex("#121816"), (edge - 0.44) * 10 - rivet * 0.3);
  }
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0, 0.01, 0.005], vig * 0.8);
  return [...c, 1];
});

tga("panel_worgen", 256, 256, (u, v) => {
  const d = rrect(u, v, 256, 256, 18, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = mixc(hex("#1c2a24"), hex("#08100c"), v);
  if (d > -5) c = mixc(hex("#c8d0c0"), hex("#3a4a40"), v); // pewter rim
  return [...c, a * 0.96];
});

tga("led_worgen", 256, 64, (u, v) => {
  const d = rrect(u, v, 256, 64, 8, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = d > -3 ? mixc(hex("#d0d8c8"), hex("#46524a"), v) : hex("#050a07");
  if (d <= -3 && d > -8) c = mixc(c, [0, 0, 0], 0.4);
  return [...c, a];
});

tga("tile_worgen", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 6, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = mixc(hex("#22322a"), hex("#0a120e"), v);
  if (d > -2.2) c = mixc(hex("#b8c4b0"), hex("#34423a"), v);
  else if (d > -3.5) c = hex("#040806");
  return [...c, a];
});
spinButtonCold("spin_worgen", "#6a9a80", "#0c1a12");
spinButtonCold("spin_worgen_down", "#4a7460", "#06100a");

// claw slash: three pale scratches across a reel
tga("claws", 64, 256, (u, v) => {
  let a = 0;
  for (let i = 0; i < 3; i++) {
    const cx = 0.25 + i * 0.25 + (v - 0.5) * 0.35;
    const w = 0.05 * Math.sin(Math.PI * clamp(v * 1.1 - 0.05));
    a = Math.max(a, clamp(1 - Math.abs(u - cx) / Math.max(w, 0.001)));
  }
  return [0.85, 1, 0.9, a * 0.9];
});

// Growl: a low rumbling snarl
wav("growl", reverb(lowpass(render(1.1, (t) => {
  const f = 70 + 18 * Math.sin(t * 9) + 30 * expd(t, 3);
  const rasp = 0.6 + 0.4 * Math.sin(t * 2 * Math.PI * 23);
  return (saw(f, t) * 0.6 + noise() * 0.35) * rasp * Math.min(1, t * 8) * Math.min(1, (1.1 - t) * 4);
}), 700), 0.35));

// Bell toll: the Gilneas cathedral bell
wav("toll", reverb(layer(2.2, [
  [0, bellTone(note(45), 2.2, 1.5), 0.8],
  [0, bellTone(note(57) * 1.01, 1.6, 2.2), 0.4],
  [0, bellTone(note(64) * 1.19, 1.0, 3), 0.25],
]), 0.6));

// ---------------------------------------------------------------- Faire Sweets skin (Darkmoon Faire)
// The Darkmoon Faire at night: purple sky, striped tent tops, a lit ferris wheel, string lights
tga("cabinet_faire", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  let c = mixc(hex("#3a1450"), hex("#0c0418"), clamp(v * 1.1));
  // stars
  const st = hash2(Math.floor(u * 160), Math.floor(v * 160));
  if (st > 0.993 && v < 0.5) c = mixc(c, [1, 1, 1], 0.7);
  // ferris wheel
  const fx = 0.72, fy = 0.38, fr = Math.hypot(u - fx, v - fy);
  const ang = Math.atan2(v - fy, u - fx);
  const rim = Math.abs(fr - 0.17) < 0.006;
  const spoke = fr < 0.17 && Math.abs(Math.sin(ang * 6)) < 0.04;
  const bulbs = Math.abs(fr - 0.17) < 0.014 && Math.abs(Math.sin(ang * 12)) > 0.97;
  if (rim || spoke) c = mixc(c, hex("#b070e0"), 0.6);
  if (bulbs) c = hex("#ffe080");
  // tents
  const k = Math.floor(u * 4), f = u * 4 - k;
  const peak = 0.6 - 0.1 * (1 - Math.abs(f - 0.5) * 2);
  if (v > peak) {
    const stripe = Math.floor((f + (v - peak) * 0.5) * 8) % 2 === 0;
    c = stripe ? mixc(hex("#a01858"), hex("#400820"), clamp((v - 0.6) * 3)) : mixc(hex("#e8d0a0"), hex("#503820"), clamp((v - 0.6) * 3));
  }
  // string lights
  const sag = 0.2 + 0.05 * Math.pow(Math.sin(u * Math.PI * 3), 2);
  if (Math.abs(v - sag) < 0.006 && Math.sin(u * 140) > 0.6) c = hex("#ffd060");
  // gilded frame
  const edge = Math.max(Math.abs(x), Math.abs(y));
  if (edge > 0.44) {
    const band = 0.5 + 0.5 * Math.sin((Math.abs(x) > Math.abs(y) ? v : u) * 60);
    c = mixc(hex("#d8a840"), hex("#4a2a60"), (edge - 0.44) * 12 - band * 0.2);
  }
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0.02, 0, 0.04], vig * 0.75);
  return [...c, 1];
});

tga("panel_faire", 256, 256, (u, v) => {
  const d = rrect(u, v, 256, 256, 18, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = mixc(hex("#2a0c3a"), hex("#0e0416"), v);
  if (d > -5) c = mixc(hex("#ffd870"), hex("#8a3aa0"), v);
  return [...c, a * 0.96];
});

tga("led_faire", 256, 64, (u, v) => {
  const d = rrect(u, v, 256, 64, 8, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = d > -3 ? mixc(hex("#ffe090"), hex("#8a4a20"), v) : hex("#10041a");
  if (d <= -3 && d > -8) c = mixc(c, [0, 0, 0], 0.4);
  return [...c, a];
});

// candy-striped tiles
tga("tile_faire", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 8, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = mixc(hex("#3a1450"), hex("#1a0628"), v);
  if (d > -2.2) c = (Math.floor((u + v) * 10) % 2 === 0) ? hex("#ffe0f0") : hex("#e04090");
  else if (d > -3.5) c = hex("#0a0210");
  return [...c, a];
});
spinButton("spin_faire", "#c83ac8", "#3a0a40");
spinButton("spin_faire_down", "#962a96", "#240624");

// confetti (ambient particle)
tga("confetti", 16, 16, (u, v) => {
  const d = Math.max(Math.abs(u - 0.5) * 2.4, Math.abs(v - 0.5) * 1.2);
  return [1, 1, 1, clamp((1 - d) * 4)];
});

// Firework: a whistle up and a crackling bang
wav("firework", reverb(layer(1.4, [
  [0, render(0.45, (t) => sin(1200 + t * 2400, t) * 0.4 * Math.min(1, t * 20)), 0.5],
  [0.45, render(0.08, (t) => noise() * expd(t, 40)), 1],
  [0.45, thump(60, 0.4), 0.8],
  [0.5, render(0.8, (t) => (Math.random() < 0.04 ? noise() : 0) * expd(t, 3)), 0.6],
]), 0.5));

// Calliope jingle: a little fairground organ run for the free spins
wav("calliope", reverb(layer(1.6, [72, 76, 79, 84, 79, 76, 72, 79].map((n, i) => [i * 0.16, render(0.22, (t) => (sq(note(n), t) * 0.3 + sin(note(n) * 2, t) * 0.3) * expd(t, 6)), 0.5]).concat([[1.28, render(0.32, (t) => (sq(note(84), t) * 0.3 + sin(note(88), t) * 0.3) * expd(t, 4)), 0.6]])), 0.4));

// ---------------------------------------------------------------- Big Splash skin (Stranglethorn fishing)
// A Stranglethorn lagoon at sunset: warm sky, jungle silhouettes, a pier, rippling water
tga("cabinet_bass", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  let c = mixc(hex("#f0a050"), hex("#3a5a7a"), clamp(v * 1.6));
  const sun = Math.exp(-Math.pow(Math.hypot(u - 0.3, v - 0.42) / 0.08, 2));
  c = mixc(c, hex("#fff0b0"), sun * 0.8);
  // jungle canopy on the far shore
  const shore = 0.5 + 0.03 * Math.sin(u * 23) + 0.02 * Math.sin(u * 57 + 2) - 0.06 * Math.exp(-Math.pow((u - 0.82) / 0.06, 2));
  if (v > shore - 0.04 && v < 0.52) c = mixc(c, hex("#14281a"), 0.85);
  // water
  if (v >= 0.52) {
    const ripple = 0.5 + 0.5 * Math.sin(v * 160 + Math.sin(u * 20) * 2);
    c = mixc(hex("#2a6a8a"), hex("#0a2030"), clamp((v - 0.52) * 2.2));
    const glint = Math.exp(-Math.pow((u - 0.3) / (0.05 + (v - 0.52) * 0.4), 2)) * ripple;
    c = mixc(c, hex("#ffd890"), glint * 0.5);
  }
  // pier
  if (u > 0.62 && v > 0.6 && v < 0.64) c = hex("#3a2210");
  for (const px of [0.65, 0.75, 0.85, 0.95]) if (Math.abs(u - px) < 0.008 && v > 0.6 && v < 0.75) c = hex("#2a1808");
  // driftwood frame
  const edge = Math.max(Math.abs(x), Math.abs(y));
  if (edge > 0.44) {
    const grain = 0.5 + 0.5 * Math.sin((Math.abs(x) > Math.abs(y) ? v : u) * 70 + Math.sin(u * 9) * 3);
    c = mixc(hex("#9a7048"), hex("#3a2614"), grain * 0.6 + (edge - 0.44) * 4);
  }
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0.02, 0.03, 0.04], vig * 0.75);
  return [...c, 1];
});

tga("panel_bass", 256, 256, (u, v) => {
  const d = rrect(u, v, 256, 256, 18, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = mixc(hex("#123040"), hex("#06121a"), v);
  if (d > -5) c = mixc(hex("#e0c080"), hex("#5a3a1a"), v); // rope and brass
  return [...c, a * 0.96];
});

tga("led_bass", 256, 64, (u, v) => {
  const d = rrect(u, v, 256, 64, 8, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = d > -3 ? mixc(hex("#e8d0a0"), hex("#5a4020"), v) : hex("#04101a");
  if (d <= -3 && d > -8) c = mixc(c, [0, 0, 0], 0.4);
  return [...c, a];
});

// sea-glass tiles
tga("tile_bass", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 6, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const wave = 0.5 + 0.5 * Math.sin(u * 14 + Math.sin(v * 9) * 2);
  let c = mixc(hex("#1a4a5a"), hex("#082028"), clamp(v * 0.8 + wave * 0.2));
  if (d > -2.2) c = mixc(hex("#c8e8f0"), hex("#2a5a6a"), v);
  else if (d > -3.5) c = hex("#020a0e");
  return [...c, a];
});
spinButtonCold("spin_bass", "#3aa0c8", "#06283a");
spinButtonCold("spin_bass_down", "#2a7896", "#041a26");

// ---------------------------------------------------------------- Golden Heist skin (Ravenholdt rogues)
// Moonlit rooftops: a deep violet night, a moon, slate roofs, a lit window, gold coin glints
tga("cabinet_heist", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  let c = mixc(hex("#2a1840"), hex("#08060e"), clamp(v * 1.3));
  const moon = Math.hypot(u - 0.74, v - 0.2);
  c = mixc(c, hex("#fff4d0"), clamp((0.07 - moon) * 60));
  c = mixc(c, hex("#6a5a90"), Math.exp(-Math.pow(moon / 0.16, 2)) * 0.35);
  // stars
  const st = Math.sin(u * 912.1 + v * 77.3) * Math.sin(v * 523.7 + u * 31.1);
  if (st > 0.985 && v < 0.5) c = mixc(c, [1, 1, 1], 0.7);
  // rooftops
  const roof = 0.58 + 0.08 * Math.abs(((u * 4.3) % 1) - 0.5) * 2 - 0.05 * Math.exp(-Math.pow((u - 0.3) / 0.05, 2));
  if (v > roof) {
    const tile = 0.5 + 0.5 * Math.sin(v * 140) * Math.sin(u * 60);
    c = mixc(hex("#1a1a2a"), hex("#0a0a12"), tile * 0.5 + (v - roof) * 1.5);
    // a lit window
    if (Math.abs(u - 0.22) < 0.03 && Math.abs(v - (roof + 0.08)) < 0.035) c = hex("#ffc860");
  }
  // gilded frame
  const edge = Math.max(Math.abs(x), Math.abs(y));
  if (edge > 0.44) {
    const band = 0.5 + 0.5 * Math.sin((Math.abs(x) > Math.abs(y) ? v : u) * 90);
    c = mixc(hex("#e0b850"), hex("#4a3010"), band * 0.4 + (edge - 0.44) * 5);
  }
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0.01, 0.01, 0.02], vig * 0.7);
  return [...c, 1];
});

// dark velvet with gold trim
tga("panel_heist", 256, 256, (u, v) => {
  const d = rrect(u, v, 256, 256, 18, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const nap = 0.5 + 0.5 * Math.sin(u * 200 + v * 40);
  let c = mixc(hex("#2a1030"), hex("#0c0610"), v * 0.8 + nap * 0.1);
  if (d > -5) c = mixc(hex("#ffe08a"), hex("#6a4010"), v);
  return [...c, a * 0.96];
});

tga("led_heist", 256, 64, (u, v) => {
  const d = rrect(u, v, 256, 64, 8, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = d > -3 ? mixc(hex("#ffe08a"), hex("#6a4010"), v) : hex("#0c0610");
  if (d <= -3 && d > -8) c = mixc(c, [0, 0, 0], 0.4);
  return [...c, a];
});

// slate tiles with a thin gilt edge
tga("tile_heist", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 6, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = mixc(hex("#2a2438"), hex("#120e1a"), v);
  if (d > -2.2) c = mixc(hex("#d8b860"), hex("#4a3418"), v);
  else if (d > -3.5) c = hex("#06040a");
  return [...c, a];
});

// a golden square: a burnished plate the winning symbol leaves behind
tga("goldsq", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 7, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const sheen = Math.exp(-Math.pow((u + v - 0.7) / 0.18, 2));
  let c = mixc(hex("#ffd860"), hex("#a06a10"), clamp(Math.hypot(u - 0.4, v - 0.35) * 1.4));
  c = mixc(c, [1, 1, 0.9], sheen * 0.45);
  if (d > -2.5) c = mixc(hex("#fff0b0"), hex("#6a4008"), v);
  return [...c, a];
});
spinButtonCold("spin_heist", "#d0a040", "#3a2408");
spinButtonCold("spin_heist_down", "#a07a28", "#281804");

// Heist sting: a sly plucked-string run down, then a bright coin chime
wav("sneak", reverb(layer(1.3, [64, 63, 60, 59, 55].map((n, i) => [i * 0.13, render(0.18, (t) => (saw(note(n), t) * 0.2 + sin(note(n), t) * 0.35 + sin(note(n) * 2, t) * 0.15) * expd(t, 14)), 0.5]).concat(
  [[0.75, render(0.5, (t) => (sin(note(88), t) * 0.35 + sin(note(95), t) * 0.25) * expd(t, 5)), 0.6]])), 0.35));

// ---------------------------------------------------------------- Plague Crew skin (Naxxramas)
// The necropolis floating over a plague-green sky, frost-blue light, a bone frame
tga("cabinet_crew", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  let c = mixc(hex("#2a4a2a"), hex("#060a10"), clamp(v * 1.2));
  const haze = 0.5 + 0.5 * Math.sin(u * 13 + Math.sin(v * 7) * 2);
  c = mixc(c, hex("#5aa040"), haze * 0.12 * (1 - v));
  // the necropolis: an inverted ziggurat with frost-lit windows
  const nx = Math.abs(u - 0.5), ny = v - 0.18;
  if (ny > 0 && ny < 0.26 && nx < 0.3 - ny * 0.9) {
    c = mixc(hex("#141c28"), hex("#06080c"), ny * 3);
    if (Math.abs(((u * 18) % 1) - 0.5) < 0.12 && Math.abs(((v * 22) % 1) - 0.5) < 0.15 && ny > 0.04) c = hex("#7ad8ff");
  }
  if (ny >= 0.26 && ny < 0.34 && nx < 0.02 * (0.34 - ny) * 30) c = hex("#0a0e14");
  // frost glow beneath it
  c = mixc(c, hex("#90e0ff"), Math.exp(-Math.pow(Math.hypot(u - 0.5, v - 0.5) / 0.12, 2)) * 0.3);
  // ruined ground
  if (v > 0.78 + 0.02 * Math.sin(u * 31)) c = mixc(hex("#1a2414"), hex("#080a06"), (v - 0.78) * 4);
  // bone frame
  const edge = Math.max(Math.abs(x), Math.abs(y));
  if (edge > 0.44) {
    const knob = 0.5 + 0.5 * Math.sin((Math.abs(x) > Math.abs(y) ? v : u) * 60);
    c = mixc(hex("#e8e0c8"), hex("#5a5040"), knob * 0.5 + (edge - 0.44) * 5);
  }
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0.01, 0.02, 0.02], vig * 0.75);
  return [...c, 1];
});

tga("panel_crew", 256, 256, (u, v) => {
  const d = rrect(u, v, 256, 256, 18, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const frost = 0.5 + 0.5 * Math.sin(u * 90 + v * 50) * Math.sin(v * 70);
  let c = mixc(hex("#14222a"), hex("#05090c"), v * 0.8 + frost * 0.08);
  if (d > -5) c = mixc(hex("#c8f0ff"), hex("#2a4a5a"), v);
  return [...c, a * 0.96];
});

tga("led_crew", 256, 64, (u, v) => {
  const d = rrect(u, v, 256, 64, 8, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = d > -3 ? mixc(hex("#d8f4ff"), hex("#2a4a5a"), v) : hex("#04080a");
  if (d <= -3 && d > -8) c = mixc(c, [0, 0, 0], 0.4);
  return [...c, a];
});

// dark ice tiles with a pale bone edge
tga("tile_crew", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 6, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const crack = Math.abs(Math.sin(u * 9 + v * 4) * Math.sin(v * 11 - u * 3)) < 0.04 ? 1 : 0;
  let c = mixc(hex("#1a3040"), hex("#08121a"), v);
  c = mixc(c, hex("#7ad0f0"), crack * 0.35);
  if (d > -2.2) c = mixc(hex("#e8e0c8"), hex("#4a4436"), v);
  else if (d > -3.5) c = hex("#020608");
  return [...c, a];
});
spinButtonCold("spin_crew", "#5ac8e0", "#0a2a30");
spinButtonCold("spin_crew_down", "#3a96aa", "#061c20");

// An irritated cat: a rising-then-falling nasal "mrrow"
wav("meow", reverb(render(0.55, (t) => {
  const f0 = 520 + 380 * Math.sin(Math.min(1, t / 0.5) * Math.PI) - 120 * t;
  const form = sin(f0, t) * 0.5 + sin(f0 * 2, t) * 0.3 + sin(f0 * 3, t) * 0.15 + saw(f0, t) * 0.05;
  return form * Math.min(1, t * 30) * expd(Math.max(0, t - 0.35), 10);
}), 0.2));

// ---------------------------------------------------------------- Hand of the Anubisath skin (Ahn'Qiraj)
// The Scarab Wall under a violet night, sandstone pillars, C'Thun's eye low on the horizon
tga("cabinet_anubis", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  let c = mixc(hex("#3a1c4a"), hex("#d08a3a"), clamp((v - 0.1) * 1.4));
  // the eye on the horizon
  const ex = (u - 0.5) / 0.16, ey = (v - 0.62) / 0.07;
  const er = Math.hypot(ex, ey);
  if (er < 1) {
    c = mixc(hex("#f0c060"), hex("#6a2a10"), er);
    if (Math.hypot(ex * 0.16 / 0.035, ey) < 0.9) c = hex("#120608");
  }
  c = mixc(c, hex("#ffb050"), Math.exp(-Math.pow(er / 2.2, 2)) * 0.25);
  // dunes
  const dune = 0.7 + 0.04 * Math.sin(u * 9) + 0.02 * Math.sin(u * 23 + 1);
  if (v > dune) c = mixc(hex("#c89048"), hex("#5a3a18"), (v - dune) * 3.2 + 0.08 * Math.sin(u * 60 + v * 40));
  // sandstone pillars with carved scarabs
  const px = Math.abs(x);
  if (px > 0.34 && px < 0.42 && v > 0.12) {
    c = mixc(hex("#d8a868"), hex("#6a4420"), (px - 0.34) * 12);
    if (Math.abs(((v * 10) % 1) - 0.5) < 0.08) c = mixc(c, hex("#3a2410"), 0.6);
  }
  // gold frame with lapis inlay
  const edge = Math.max(Math.abs(x), Math.abs(y));
  if (edge > 0.44) {
    const inlay = Math.abs(((Math.abs(x) > Math.abs(y) ? v : u) * 24) % 1 - 0.5) < 0.18;
    c = inlay && edge < 0.47 ? hex("#2a4aa0") : mixc(hex("#f0c860"), hex("#6a4a18"), (edge - 0.44) * 10);
  }
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0.03, 0.01, 0.02], vig * 0.7);
  return [...c, 1];
});

tga("panel_anubis", 256, 256, (u, v) => {
  const d = rrect(u, v, 256, 256, 18, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  const grain = 0.5 + 0.5 * Math.sin(u * 70 + Math.sin(v * 30) * 3);
  let c = mixc(hex("#2a1c10"), hex("#0c0804"), v * 0.8 + grain * 0.06);
  if (d > -5) c = mixc(hex("#f0c860"), hex("#5a3a14"), v);
  return [...c, a * 0.96];
});

tga("led_anubis", 256, 64, (u, v) => {
  const d = rrect(u, v, 256, 64, 8, 1);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = d > -3 ? mixc(hex("#f8d890"), hex("#5a3a14"), v) : hex("#0a0602");
  if (d <= -3 && d > -8) c = mixc(c, [0, 0, 0], 0.4);
  return [...c, a];
});

// sandstone tiles with a gold rim and a faint carved glyph
tga("tile_anubis", 64, 64, (u, v) => {
  const d = rrect(u, v, 64, 64, 6, 0.5);
  if (d > 1) return [0, 0, 0, 0];
  const a = clamp(1 - d);
  let c = mixc(hex("#4a3418"), hex("#1a1006"), v);
  const gx = Math.abs(u - 0.5), gy = Math.abs(v - 0.5);
  if (Math.abs(Math.hypot(gx, gy * 1.4) - 0.22) < 0.025 || (gx < 0.02 && gy < 0.3)) c = mixc(c, hex("#d8a050"), 0.3);
  if (d > -2.2) c = mixc(hex("#f0c860"), hex("#6a4a18"), v);
  else if (d > -3.5) c = hex("#080402");
  return [...c, a];
});
spinButtonCold("spin_anubis", "#e0a840", "#3a2008");
spinButtonCold("spin_anubis_down", "#a87a28", "#281404");

// cabinet shade: darkens real loading-screen art so the machine stays readable
tga("cabshade", 256, 256, (u, v) => {
  const vig = clamp(Math.pow(Math.hypot((u - 0.5) * 1.2, (v - 0.5)) * 1.6, 2));
  return [1, 1, 1, clamp(0.38 + 0.5 * vig)];
});

// ---------------------------------------------------------------- wave 2 slots
// Firelands 1000: a molten cavern, lava rivers glowing through black rock, rising embers
tga("cabinet_firelands", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  let c = mixc(hex("#3a0c02"), hex("#0a0200"), clamp(v * 1.1));
  // cracked rock: cells of dark stone with glowing seams
  const n = Math.sin(u * 23 + Math.sin(v * 11) * 2.2) * Math.sin(v * 19 + Math.sin(u * 13) * 2.5);
  const seam = Math.exp(-Math.pow(n / 0.06, 2));
  c = mixc(c, hex("#ff6a10"), seam * (0.25 + 0.5 * v));
  // a lava river along the bottom
  const river = smooth(0.78, 0.9, v) * (0.6 + 0.4 * Math.sin(u * 14 + v * 9));
  c = mixc(c, hex("#ffa030"), river * 0.6);
  for (let k = 0; k < 40; k++) {
    const ex = hash2(k, 4.2), ey = hash2(k, 7.7);
    const d = Math.hypot(u - ex, v - ey);
    if (d < 0.004) c = mixc(c, hex("#ffd080"), 0.7);
  }
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0.03, 0.005, 0], vig * 0.8);
  return [...c, 1];
});
tablePanel("panel_firelands", "#3a0a02", "#0e0200", "#ffd080", "#a03a08");
tableLed("led_firelands", "#ffd080", "#7a2008", "#0a0200");
tableTile("tile_firelands", "#4a1004", "#120300", "#ffc060", "#8a2a06", (u, v) => Math.abs(Math.sin(u * 20 + Math.sin(v * 15) * 2)));
spinButton("spin_firelands", "#ff6a18", "#3a0800");
spinButton("spin_firelands_down", "#d04a10", "#2a0500");

// Smokywood Sweets 1000: a snowy night, a garland of lights, falling snow
tga("cabinet_smokywood", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  let c = mixc(hex("#14305a"), hex("#040a1a"), clamp(v * 1.1));
  // a garland across the top with coloured bulbs
  const gy = 0.12 + 0.05 * Math.cos((u - 0.5) * 6.3);
  if (Math.abs(v - gy) < 0.008) c = mixc(c, hex("#1e6a30"), 0.9);
  for (let k = 0; k < 11; k++) {
    const bx = 0.05 + k * 0.09, by = 0.12 + 0.05 * Math.cos((bx - 0.5) * 6.3) + 0.02;
    const d = Math.hypot(u - bx, v - by);
    const col = [hex("#ff3030"), hex("#ffd040"), hex("#40c0ff"), hex("#40ff70")][k % 4];
    if (d < 0.012) c = mixc(c, col, 0.95); else if (d < 0.04) c = mixc(c, col, (0.04 - d) * 10);
  }
  // snow drifts along the bottom
  const drift = 0.82 + 0.03 * Math.sin(u * 9) + 0.015 * Math.sin(u * 23);
  if (v > drift) c = mixc(hex("#e8f0ff"), hex("#9ab0d8"), clamp((v - drift) * 6));
  for (let k = 0; k < 70; k++) {
    const sx = hash2(k, 1.3), sy = hash2(k, 5.9);
    if (Math.hypot(u - sx, v - sy) < 0.0035) c = mixc(c, [1, 1, 1], 0.8);
  }
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0.01, 0.02, 0.05], vig * 0.8);
  return [...c, 1];
});
tablePanel("panel_smokywood", "#5a0a10", "#1a0204", "#f0f4ff", "#2a6a3a");
tableLed("led_smokywood", "#f0f4ff", "#a01820", "#08040a");
tableTile("tile_smokywood", "#f4f0ea", "#c8d0e0", "#e02030", "#1e6a30", (u, v) => Math.abs(Math.sin((u - v) * 22)));
spinButton("spin_smokywood", "#e02838", "#3a0408");
spinButton("spin_smokywood_down", "#b01828", "#2a0206");

// Lunar Fortunes: lacquer red, gold clouds, a full moon and hanging lanterns
tga("cabinet_lunar", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  let c = mixc(hex("#8a0c0c"), hex("#2a0202"), clamp(v * 1.1));
  // the moon behind
  const m = Math.hypot(u - 0.5, (v - 0.32) * 1.0);
  if (m < 0.2) c = mixc(c, hex("#fff0c0"), 0.35 * clamp((0.2 - m) * 12));
  // gold cloud scrolls
  const cl = Math.sin(u * 30 + Math.sin(v * 12) * 3) * Math.sin(v * 24);
  if (v > 0.6) c = mixc(c, hex("#e8b040"), Math.exp(-Math.pow(cl / 0.08, 2)) * 0.35);
  // lanterns hanging at the sides
  for (const lx of [0.12, 0.88]) {
    const d = Math.hypot((u - lx) * 1.3, v - 0.2);
    if (d < 0.06) c = mixc(c, hex("#ff4020"), 0.9);
    if (d < 0.045) c = mixc(c, hex("#ffb040"), 0.5);
    if (Math.abs(u - lx) < 0.003 && v < 0.14) c = mixc(c, hex("#e8b040"), 0.9);
  }
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0.05, 0, 0], vig * 0.8);
  return [...c, 1];
});
tablePanel("panel_lunar", "#5a0606", "#1a0202", "#ffe090", "#a07018");
tableLed("led_lunar", "#ffe090", "#8a1010", "#0a0202");
tableTile("tile_lunar", "#7a0a0a", "#2a0202", "#ffd870", "#8a6010", (u, v) => Math.abs(Math.sin(u * 16) * Math.sin(v * 16)));
spinButton("spin_lunar", "#e8b040", "#4a1002");
spinButton("spin_lunar_down", "#c08a20", "#3a0a02");


// Darkmoon Drop: a purple-and-gold striped Faire tent, a ring of marquee bulbs
tga("cabinet_plinko", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  // tent stripes fanning down from the peak
  const ang = Math.atan2(u - 0.5, v + 0.25);
  const stripe = Math.sin(ang * 26) > 0;
  let c = stripe ? hex("#3a1260") : hex("#20083a");
  c = mixc(c, hex("#0a0214"), clamp(v * 0.9));
  // gold scallops at the top
  const sc = Math.abs(Math.sin(u * Math.PI * 9));
  if (v < 0.1 + 0.03 * sc && v > 0.07) c = mixc(c, hex("#e8b040"), 0.8);
  // marquee bulbs around the edge
  const edge = Math.min(u, 1 - u, v, 1 - v);
  if (edge < 0.04) {
    const t = (u < 0.04 || u > 0.96) ? v : u;
    const b = Math.abs(((t * 22) % 1) - 0.5);
    c = mixc(hex("#2a0a10"), hex("#ffe080"), b < 0.18 ? 1 - b * 3 : 0);
  }
  // a crescent moon over the board
  const m = Math.hypot(u - 0.5, v - 0.2), m2 = Math.hypot(u - 0.535, v - 0.19);
  if (m < 0.06 && m2 > 0.055) c = mixc(c, hex("#f0e8ff"), 0.7);
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0.02, 0, 0.04], vig * 0.7);
  return [...c, 1];
});
tablePanel("panel_plinko", "#2a0a44", "#0c0218", "#ffe080", "#7a3ab0");
tableLed("led_plinko", "#ffe080", "#5a1a8a", "#08020e");
tableTile("tile_plinko", "#2a0a44", "#10031c", "#e8b040", "#6a2aa0", (u, v) => Math.abs(Math.sin(u * 20) * Math.sin(v * 20)));
spinButton("spin_plinko", "#a050e0", "#1a0430");
spinButton("spin_plinko_down", "#7a30b0", "#12021e");

// Gurubashi Brawl: the arena pit seen from the stands. Sand floor, a ring of old troll
// stone, the crowd as specks of torchlight, Horde red banners left and Alliance blue right.
tga("cabinet_arena", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  let c = mixc(hex("#3a2410"), hex("#120a04"), clamp(v * 1.1));
  // the stands: rows of stone with the crowd's torches
  const row = (v * 22) % 1;
  if (v < 0.55 && row < 0.08) c = mixc(c, hex("#0a0602"), 0.6);
  for (let k = 0; k < 90; k++) {
    const cx = hash2(k, 2.1), cy = hash2(k, 8.3) * 0.5;
    const d = Math.hypot(u - cx, v - cy);
    if (d < 0.004) c = mixc(c, hex("#ffc060"), 0.8); else if (d < 0.012) c = mixc(c, hex("#ff8020"), (0.012 - d) * 30);
  }
  // the pit: an oval of sand with a darker ring wall
  const p = Math.hypot(x * 1.1, (v - 0.78) * 2.2);
  if (p < 0.42) c = mixc(c, mixc(hex("#c89a58"), hex("#8a6030"), clamp(p * 2.4)), 0.85);
  if (Math.abs(p - 0.42) < 0.012) c = mixc(c, hex("#2a1a08"), 0.9);
  // banners: Horde red on the left, Alliance blue on the right
  for (const [bx, col] of [[0.1, "#c01818"], [0.9, "#1848c0"]]) {
    if (Math.abs(u - bx) < 0.05 && v > 0.06 && v < 0.42 - Math.abs(u - bx) * 1.2) c = mixc(c, hex(col), 0.9);
    if (Math.abs(u - bx) < 0.055 && Math.abs(v - 0.06) < 0.008) c = mixc(c, hex("#e8b040"), 0.9);
  }
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0.03, 0.015, 0], vig * 0.8);
  return [...c, 1];
});
tablePanel("panel_arena", "#3a240e", "#100802", "#e8b040", "#8a1818");
tableLed("led_arena", "#ffd070", "#7a1a10", "#0a0602");
tableTile("tile_arena", "#5a3c1c", "#1e1206", "#e8b040", "#6a2a10", (u, v) => Math.abs(Math.sin(u * 16 + Math.sin(v * 9)) * Math.sin(v * 14)));
spinButton("spin_arena", "#e0a030", "#3a1a04");
spinButton("spin_arena_down", "#b07818", "#2a1202");

// Gadgetzan Deathroll: a goblin dice pit in the Tanaris sun. Baked sand, iron rivets,
// a ring of chalked tally marks round the pit, and a red skull for whoever rolls the 1.
tableCabinet("cabinet_pit", "#6a3a14", "#180a02", "#ffcc60", "#9a5a18", (u, v, c) => {
  // sun-baked cracks in the sand
  const crack = Math.abs(Math.sin(u * 37 + Math.sin(v * 13) * 3) * Math.sin(v * 29 + u * 5));
  if (crack < 0.04) c = mixc(c, hex("#2a1004"), 0.55);
  c = mixc(c, hex("#ff8a20"), clamp((0.3 - v) * 2) * 0.35);
  // the pit: a ring of chalk tallies
  const r = Math.hypot((u - 0.5) * 1.3, (v - 0.55) * 1.1);
  if (Math.abs(r - 0.3) < 0.012 && Math.abs(Math.sin(Math.atan2(v - 0.55, u - 0.5) * 24)) > 0.6) c = mixc(c, hex("#f0e0c0"), 0.75);
  // the skull, up top
  const sk = Math.hypot((u - 0.5) * 1.5, (v - 0.22) * 1.3);
  if (sk < 0.09) c = mixc(hex("#e8d8c0"), hex("#8a1a10"), sk * 8);
  const eye = Math.min(Math.hypot(u - 0.47, v - 0.21), Math.hypot(u - 0.53, v - 0.21));
  if (eye < 0.014) c = hex("#ff2010");
  return c;
});
tablePanel("panel_pit", "#3a1e08", "#100602", "#ffcc60", "#8a2010");
tableLed("led_pit", "#ffd060", "#8a2a10", "#0c0402");
tableTile("tile_pit", "#7a4a1c", "#2e1606", "#e8c080", "#6a2a0c", (u, v) => Math.abs(Math.sin(u * 13 + v * 3) * Math.sin(v * 11 - u * 2)));
spinButton("spin_pit", "#e04a20", "#3a0e04");
spinButton("spin_pit_down", "#b83410", "#2a0802");

if (process.env.GK_PACHINKO) { // shelved: see archive/pachinko/RESTORE.md
// Blood God Pachinko: a Zul'Gurub temple face, jungle-green stone with blood-red runes,
// a serpent coiling round the edge and a ring of chrome balls
tga("cabinet_pachinko", 512, 512, (u, v) => {
  const x = u - 0.5, y = v - 0.5;
  // stepped temple stone
  const brick = ((Math.floor(v * 18) % 2) ? (u * 9 + 0.5) : (u * 9)) % 1;
  const course = (v * 18) % 1;
  let c = mixc(hex("#123a24"), hex("#0a2014"), clamp(v * 0.9));
  if (brick < 0.04 || course < 0.06) c = mixc(c, hex("#040c06"), 0.7);
  // blood runes in a band near the top
  const rune = Math.abs(Math.sin(u * 60) * Math.cos(v * 41));
  if (v > 0.1 && v < 0.16 && rune > 0.82) c = mixc(c, hex("#e02020"), 0.8);
  // a serpent coiling round the frame: a red-and-gold scaled band
  const edge = Math.min(u, 1 - u, v, 1 - v);
  if (edge < 0.05) {
    const t = (u < 0.05 || u > 0.95) ? v : u;
    const scale = Math.abs(Math.sin(t * 90)) > 0.5;
    c = mixc(hex("#5a0a0a"), scale ? hex("#c02018") : hex("#e8b040"), 0.85 - edge * 6);
  }
  // chrome balls studding the inner border
  const inner = Math.min(u, 1 - u, v, 1 - v);
  if (inner > 0.055 && inner < 0.075) {
    const t = (u < 0.075 || u > 0.925) ? v : u;
    const b = Math.abs(((t * 30) % 1) - 0.5);
    if (b < 0.2) c = mixc(c, hex("#e8e8f0"), 1 - b * 4);
  }
  // the blood god's eye over the board
  const e = Math.hypot((u - 0.5) * 1.6, v - 0.2);
  if (e < 0.06) c = mixc(c, hex("#ff3020"), 1 - e / 0.06);
  if (e < 0.015) c = mixc(c, hex("#200000"), 0.9);
  const vig = Math.pow(clamp(Math.hypot(x * 1.1, y) * 1.5), 2.2);
  c = mixc(c, [0.02, 0.01, 0], vig * 0.75);
  return [...c, 1];
});
tablePanel("panel_pachinko", "#0e3020", "#040c08", "#ff5040", "#a01818");
tableLed("led_pachinko", "#ff6050", "#4a0a0a", "#060202");
tableTile("tile_pachinko", "#123a24", "#06140c", "#e8b040", "#7a1414", (u, v) => Math.abs(Math.sin(u * 24 + v * 7) * Math.sin(v * 22)));
spinButton("spin_pachinko", "#e03020", "#300404");
spinButton("spin_pachinko_down", "#b02018", "#200202");
}

const files = fs.readdirSync(OUT);
let bytes = 0;
for (const f of files) bytes += fs.statSync(path.join(OUT, f)).size;
console.log(`${files.length} files, ${(bytes / 1024).toFixed(0)} KB in ${OUT}`);
