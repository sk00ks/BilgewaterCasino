// Flat "app" UI textures for the Emporium chrome: rounded boxes (drawn as
// 9-slices), rings, circles, fades, a soft shadow and a star.
// Usage: node make_ui_media.js   -> writes ../GallywixEmporium/Media/ui_*.tga
const fs = require("fs");
const path = require("path");
const OUT = path.join(__dirname, "..", "GallywixEmporium", "Media");
const clamp = (x, a = 0, b = 1) => Math.max(a, Math.min(b, x));

function tga(name, w, h, fn) {
  const buf = Buffer.alloc(18 + w * h * 4);
  buf[2] = 2; buf.writeUInt16LE(w, 12); buf.writeUInt16LE(h, 14); buf[16] = 32; buf[17] = 0x28;
  let o = 18;
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    let a = 0;
    for (let sy = 0; sy < 4; sy++) for (let sx = 0; sx < 4; sx++) a += clamp(fn((x + (sx + 0.5) / 4) / w, (y + (sy + 0.5) / 4) / h));
    buf[o++] = 255; buf[o++] = 255; buf[o++] = 255; buf[o++] = Math.round((a / 16) * 255);
  }
  fs.writeFileSync(path.join(OUT, name + ".tga"), buf);
}
// signed distance to a rounded square filling the texture, corner radius r (in 0..1 units)
function sdRound(u, v, r) {
  const qx = Math.abs(u - 0.5) - (0.5 - r), qy = Math.abs(v - 0.5) - (0.5 - r);
  return Math.hypot(Math.max(qx, 0), Math.max(qy, 0)) + Math.min(Math.max(qx, qy), 0) - r;
}
const R = 0.25; // corner radius = one quarter of the texture, which the 9-slice corners use
tga("ui_round", 64, 64, (u, v) => sdRound(u, v, R) <= 0 ? 1 : 0);
tga("ui_ring", 64, 64, (u, v) => { const d = sdRound(u, v, R); return d <= 0 && d > -2.5 / 64 ? 1 : 0; });
tga("ui_circle", 128, 128, (u, v) => Math.hypot(u - 0.5, v - 0.5) <= 0.5 ? 1 : 0);
tga("ui_circlering", 128, 128, (u, v) => { const d = Math.hypot(u - 0.5, v - 0.5); return d <= 0.5 && d > 0.5 - 4 / 128 ? 1 : 0; });
tga("ui_vfade", 8, 64, (u, v) => v * v * (3 - 2 * v));          // clear at top, solid at bottom
tga("ui_hfade", 64, 8, (u, v) => 1 - u * u * (3 - 2 * u) * 0.95); // solid at left, clear at right
// soft shadow: a rounded box blurred out to the texture edge
tga("ui_shadow", 64, 64, (u, v) => { const d = sdRound(u, v, 0.45); return Math.pow(clamp(-d / 0.3), 1.6); });
// five-point star (point-in-polygon over its 10 corners)
const STAR = [];
for (let i = 0; i < 10; i++) {
  const ang = -Math.PI / 2 + i * Math.PI / 5, r = i % 2 ? 0.2 : 0.48;
  STAR.push([0.5 + Math.cos(ang) * r, 0.53 + Math.sin(ang) * r]);
}
tga('ui_star', 64, 64, (u, v) => {
  let inside = false;
  for (let i = 0, j = STAR.length - 1; i < STAR.length; j = i++) {
    const [xi, yi] = STAR[i], [xj, yj] = STAR[j];
    if ((yi > v) !== (yj > v) && u < ((xj - xi) * (v - yi)) / (yj - yi) + xi) inside = !inside;
  }
  return inside ? 1 : 0;
});
// inverse rounded corner: paints the background colour back over square art corners
tga('ui_corner', 32, 32, (u, v) => Math.hypot(1 - u, 1 - v) > 1 ? 1 : 0);
console.log("ui textures written");
