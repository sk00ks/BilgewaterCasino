// Local-only preview of ../website: node serve_site.js [port]. Listens on 127.0.0.1 only.
const http = require("http"), fs = require("fs"), path = require("path");
const root = path.join(__dirname, "../website"), port = +process.argv[2] || 8765;
const TYPES = { ".html": "text/html", ".js": "text/javascript", ".json": "application/json", ".css": "text/css", ".png": "image/png" };
http.createServer((req, res) => {
  const p = path.normalize(path.join(root, decodeURIComponent(req.url.split("?")[0]) === "/" ? "index.html" : decodeURIComponent(req.url.split("?")[0])));
  if (!p.startsWith(root)) { res.writeHead(403); return res.end(); }
  fs.readFile(p, (e, b) => { if (e) { res.writeHead(404); return res.end("not found"); } res.writeHead(200, { "Content-Type": TYPES[path.extname(p)] || "application/octet-stream" }); res.end(b); });
}).listen(port, "127.0.0.1", () => console.log("site on http://127.0.0.1:" + port));
