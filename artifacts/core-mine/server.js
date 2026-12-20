/**
 * Serveur Node.js autonome pour l'application Flutter Web CoreMine.
 * Compatible Plesk (Phusion Passenger / Node.js) et Replit.
 * Aucune dépendance npm externe requise.
 */

import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));

const CANDIDATE_WEB_ROOTS = [
  path.resolve(__dirname, "public"),
  path.resolve(__dirname, "dist", "public"),
  path.resolve(__dirname, "core_mine", "build", "web"),
];

const WEB_ROOT =
  CANDIDATE_WEB_ROOTS.find((dir) =>
    fs.existsSync(path.join(dir, "index.html")),
  ) || CANDIDATE_WEB_ROOTS[0];

const MIME_TYPES = {
  ".html": "text/html; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".mjs": "application/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".wasm": "application/wasm",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".webp": "image/webp",
  ".gif": "image/gif",
  ".svg": "image/svg+xml",
  ".ico": "image/x-icon",
  ".ttf": "font/ttf",
  ".otf": "font/otf",
  ".woff": "font/woff",
  ".woff2": "font/woff2",
  ".mp3": "audio/mpeg",
  ".wav": "audio/wav",
  ".ogg": "audio/ogg",
  ".mp4": "video/mp4",
  ".webm": "video/webm",
  ".pdf": "application/pdf",
  ".txt": "text/plain; charset=utf-8",
  ".xml": "application/xml; charset=utf-8",
  ".map": "application/json; charset=utf-8",
  ".frag": "application/octet-stream",
  ".bin": "application/octet-stream",
};

const COMPRESSIBLE_EXTS = new Set([
  ".js",
  ".mjs",
  ".css",
  ".json",
  ".wasm",
  ".svg",
  ".html",
]);

const LONG_CACHE_EXTS = new Set([
  ".png",
  ".jpg",
  ".jpeg",
  ".webp",
  ".gif",
  ".svg",
  ".ico",
  ".ttf",
  ".otf",
  ".woff",
  ".woff2",
  ".wasm",
]);

const gzipCache = new Map();
const MAX_CACHE_ENTRIES = 16;

function realPathInsideWebRoot(candidatePath) {
  try {
    const realRoot = fs.realpathSync(WEB_ROOT);
    const realCandidate = fs.realpathSync(candidatePath);
    if (
      realCandidate !== realRoot &&
      !realCandidate.startsWith(realRoot + path.sep)
    ) {
      return null;
    }
    return realCandidate;
  } catch {
    return null;
  }
}

function getGzipped(filePath, mtimeMs, size) {
  const key = `${filePath}:${mtimeMs}:${size}`;
  const cached = gzipCache.get(key);
  if (cached) return cached;

  const raw = fs.readFileSync(filePath);
  const compressed = zlib.gzipSync(raw, { level: 6 });

  if (gzipCache.size >= MAX_CACHE_ENTRIES) {
    const oldestKey = gzipCache.keys().next().value;
    gzipCache.delete(oldestKey);
  }
  gzipCache.set(key, compressed);
  return compressed;
}

function resolveRequestFile(urlPathname) {
  let decodedPath;
  try {
    decodedPath = decodeURIComponent(urlPathname);
  } catch {
    return { status: 400 };
  }
  if (decodedPath.split(/[\\/]/).some((segment) => segment === "..")) {
    return { status: 403 };
  }

  const normalized = path.posix.normalize(decodedPath).replace(/^\/+/, "");
  const lowerNormalized = normalized.toLowerCase();
  if (lowerNormalized === "admin" || lowerNormalized.startsWith("admin/")) {
    return { status: 404 };
  }
  let targetPath = path.resolve(WEB_ROOT, normalized);

  if (
    targetPath !== WEB_ROOT &&
    !targetPath.startsWith(WEB_ROOT + path.sep)
  ) {
    return { status: 403 };
  }

  if (fs.existsSync(targetPath) && fs.statSync(targetPath).isDirectory()) {
    targetPath = path.join(targetPath, "index.html");
  }

  if (fs.existsSync(targetPath) && fs.statSync(targetPath).isFile()) {
    const safePath = realPathInsideWebRoot(targetPath);
    return safePath ? { status: 200, filePath: safePath } : { status: 403 };
  }

  // Fallback SPA pour les routes Flutter GoRouter (ex: /register, /login)
  // Les fichiers statiques manquants avec extension restent en 404.
  if (!path.extname(decodedPath)) {
    const indexPath = path.join(WEB_ROOT, "index.html");
    if (fs.existsSync(indexPath)) {
      const safePath = realPathInsideWebRoot(indexPath);
      return safePath ? { status: 200, filePath: safePath } : { status: 403 };
    }
  }

  return { status: 404 };
}

const server = http.createServer((req, res) => {
  res.setHeader("X-Content-Type-Options", "nosniff");
  res.setHeader("X-Frame-Options", "DENY");
  res.setHeader("Referrer-Policy", "no-referrer");
  if (req.method !== "GET" && req.method !== "HEAD") {
    res.writeHead(405, {
      "Content-Type": "text/plain; charset=utf-8",
      "Cache-Control": "no-store",
      Allow: "GET, HEAD",
    });
    res.end("Method Not Allowed");
    return;
  }

  const rawPath = String(req.url || "/").split("?", 1)[0] || "/";
  const resolved = resolveRequestFile(rawPath);

  if (resolved.status !== 200 || !resolved.filePath) {
    res.writeHead(resolved.status, {
      "Content-Type": "text/plain; charset=utf-8",
      "Cache-Control": "no-store",
    });
    res.end(resolved.status === 404 ? "Not Found" : "Error");
    return;
  }

  const filePath = resolved.filePath;
  const ext = path.extname(filePath).toLowerCase();
  const contentType = MIME_TYPES[ext] || "application/octet-stream";
  const cacheControl = LONG_CACHE_EXTS.has(ext)
    ? "public, max-age=3600"
    : "no-cache";

  let stat;
  try {
    stat = fs.statSync(filePath);
  } catch {
    res.writeHead(404, { "Cache-Control": "no-store" });
    res.end("Not Found");
    return;
  }

  const acceptEncoding = String(req.headers["accept-encoding"] || "");
  const canGzip =
    COMPRESSIBLE_EXTS.has(ext) &&
    acceptEncoding.includes("gzip") &&
    !req.headers.range;

  const etag = `"${Math.trunc(stat.mtimeMs).toString(16)}-${stat.size.toString(16)}${canGzip ? "-gzip" : ""}"`;

  if (req.headers["if-none-match"] === etag) {
    res.writeHead(304, {
      ETag: etag,
      "Cache-Control": cacheControl,
      Vary: "Accept-Encoding",
    });
    res.end();
    return;
  }

  if (canGzip) {
    const body = getGzipped(filePath, stat.mtimeMs, stat.size);
    res.writeHead(200, {
      "Content-Type": contentType,
      "Content-Encoding": "gzip",
      "Content-Length": body.length,
      ETag: etag,
      "Last-Modified": stat.mtime.toUTCString(),
      "Cache-Control": cacheControl,
      Vary: "Accept-Encoding",
    });
    if (req.method === "HEAD") {
      res.end();
    } else {
      res.end(body);
    }
    return;
  }

  res.writeHead(200, {
    "Content-Type": contentType,
    "Content-Length": stat.size,
    ETag: etag,
    "Last-Modified": stat.mtime.toUTCString(),
    "Cache-Control": cacheControl,
  });

  if (req.method === "HEAD") {
    res.end();
    return;
  }

  fs.createReadStream(filePath).pipe(res);
});

if (!fs.existsSync(path.join(WEB_ROOT, "index.html"))) {
  console.error(
    `Erreur: index.html introuvable dans ${WEB_ROOT}. Compilez d'abord Flutter Web.`,
  );
  process.exit(1);
}

const port = Number(process.env.PORT || 3000);
const host = process.env.HOST || "0.0.0.0";

server.listen(port, host, () => {
  console.log(
    `CoreMine Node.js server listening on http://${host}:${port} (root: ${WEB_ROOT})`,
  );
});
