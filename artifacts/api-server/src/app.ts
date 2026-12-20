import express, { type Express } from "express";
import cors from "cors";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import pinoHttp from "pino-http";
import type { NextFunction, Request, Response } from "express";
import router from "./routes";
import { logger } from "./lib/logger";
import {
  apiIpRateLimit,
  blockBannedIp,
} from "./middlewares/traffic-security";

const app: Express = express();
app.disable("x-powered-by");

const trustProxyHops = Number(process.env.TRUST_PROXY_HOPS ?? "1");
if (!Number.isInteger(trustProxyHops) || trustProxyHops < 0 || trustProxyHops > 5) {
  throw new Error("TRUST_PROXY_HOPS must be an integer from 0 to 5");
}
app.set("trust proxy", trustProxyHops);

app.use(
  pinoHttp({
    logger,
    serializers: {
      req(req) {
        return {
          id: req.id,
          method: req.method,
          url: req.url?.split("?")[0],
        };
      },
      res(res) {
        return {
          statusCode: res.statusCode,
        };
      },
    },
  }),
);
app.use((_req, res, next) => {
  res.setHeader("X-Content-Type-Options", "nosniff");
  res.setHeader("Referrer-Policy", "no-referrer");
  res.setHeader("X-Frame-Options", "DENY");
  res.setHeader("Permissions-Policy", "camera=(), microphone=(), geolocation=()");
  if (_req.secure) {
    res.setHeader("Strict-Transport-Security", "max-age=15552000");
  }
  next();
});

function allowedOrigins(): Set<string> {
  const candidates = [
    ...(process.env.CORS_ALLOWED_ORIGINS?.split(",") ?? []),
    ...(process.env.REPLIT_DOMAINS?.split(",") ?? []),
    process.env.REPLIT_DEV_DOMAIN ?? "",
    "http://localhost:3000",
    "http://localhost:5173",
    "http://localhost:22226",
    "http://127.0.0.1:22226",
  ];
  const origins = new Set<string>();
  for (const candidate of candidates) {
    const value = candidate.trim();
    if (!value) continue;
    try {
      const url = new URL(value.includes("://") ? value : `https://${value}`);
      origins.add(url.origin);
    } catch {
      logger.warn({ origin: value }, "Ignoring invalid CORS origin");
    }
  }
  return origins;
}

const corsOrigins = allowedOrigins();
app.use(
  cors({
    origin(origin, callback) {
      callback(null, !origin || corsOrigins.has(origin));
    },
    methods: ["GET", "POST", "PATCH", "DELETE", "OPTIONS"],
    allowedHeaders: [
      "Accept",
      "Authorization",
      "Content-Type",
      "Range",
      "apikey",
      "prefer",
      "x-client-info",
      "x-supabase-api-version",
    ],
    maxAge: 600,
  }),
);

app.use(
  "/api",
  apiIpRateLimit,
  blockBannedIp,
  express.json({ limit: "64kb", strict: false }),
  express.urlencoded({ extended: false, limit: "64kb" }),
  (req, res, next) => {
    if (req.body === null) {
      req.body = {};
    } else if (
      req.body !== undefined &&
      (typeof req.body !== "object" || Array.isArray(req.body))
    ) {
      res.status(400).json({
        code: "invalid_request",
        message: "The request body must be a JSON object.",
      });
      return;
    }
    next();
  },
  router,
);

// Déploiement unifié (ex. Plesk) : si un dossier public/ avec index.html existe
// à côté du bundle serveur, servir le site Flutter Web et bloquer /admin*.
const serverDir = path.dirname(fileURLToPath(import.meta.url));
const candidateWebRoots = [
  process.env.WEB_ROOT ? path.resolve(process.env.WEB_ROOT) : null,
  path.resolve(serverDir, "public"),
].filter((dir): dir is string => Boolean(dir));
const webRoot = candidateWebRoots.find((dir) =>
  fs.existsSync(path.join(dir, "index.html")),
);

if (webRoot) {
  app.use((req, res, next) => {
    const clean = req.path.replace(/^\/+/, "").toLowerCase();
    if (clean === "admin" || clean.startsWith("admin/")) {
      res.status(404).type("text/plain").send("Not Found");
      return;
    }
    next();
  });
  app.use(
    express.static(webRoot, {
      index: "index.html",
      maxAge: "1h",
      setHeaders(res, filePath) {
        if (filePath.endsWith(".html")) {
          res.setHeader("Cache-Control", "no-cache");
        }
      },
    }),
  );
  app.get("/{*splat}", (req, res, next) => {
    if (req.path.startsWith("/api/") || req.path === "/api") {
      next();
      return;
    }
    if (path.extname(req.path)) {
      res.status(404).type("text/plain").send("Not Found");
      return;
    }
    res.setHeader("Cache-Control", "no-cache");
    res.sendFile(path.join(webRoot, "index.html"));
  });
}
app.use(
  (error: unknown, _req: Request, res: Response, next: NextFunction) => {
    if (res.headersSent) {
      next(error);
      return;
    }
    logger.error({ err: error }, "API request failed");
    const parserError = error as { type?: string };
    const status = parserError.type === "entity.too.large" ? 413
      : parserError.type === "entity.parse.failed" ? 400
        : 500;
    res.status(status).json({
      code: status === 413 ? "request_too_large"
        : status === 400 ? "invalid_request"
          : "internal_error",
      message: status === 413 ? "The request body is too large."
        : status === 400 ? "The request body is invalid."
          : "The server could not complete the request.",
    });
  },
);

export default app;
