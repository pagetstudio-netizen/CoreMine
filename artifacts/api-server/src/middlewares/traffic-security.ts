import { isIP } from "node:net";
import type { NextFunction, Request, Response } from "express";
import { pool } from "@workspace/db";

interface Bucket {
  count: number;
  resetAt: number;
}

const buckets = new Map<string, Bucket>();
const maxBuckets = 100_000;
let nextSweepAt = 0;

export function clientIp(req: Request): string | null {
  const raw = req.ip?.trim().toLowerCase();
  if (!raw) return null;
  let normalized = raw.replace(/^\[|\]$/g, "").split("%", 1)[0] ?? "";
  if (normalized.startsWith("::ffff:")) {
    normalized = normalized.slice("::ffff:".length);
  }
  return isIP(normalized) ? normalized : null;
}

type KeyGenerator = (req: Request) => string | null;

export function createRateLimit(options: {
  name: string;
  limit: number;
  windowMs: number;
  keyGenerator?: KeyGenerator;
}) {
  const generateKey = options.keyGenerator ?? clientIp;
  return (req: Request, res: Response, next: NextFunction): void => {
    const now = Date.now();
    if (now >= nextSweepAt) {
      for (const [key, bucket] of buckets) {
        if (bucket.resetAt <= now) buckets.delete(key);
      }
      nextSweepAt = now + 15_000;
    }

    const identity = generateKey(req);
    if (!identity) {
      res.status(429).json({ code: "rate_limited", message: "Too many requests." });
      return;
    }
    const key = `${options.name}:${identity}`;
    let bucket = buckets.get(key);
    if (!bucket || bucket.resetAt <= now) {
      if (buckets.size >= maxBuckets) {
        res.status(429).json({ code: "rate_limited", message: "Too many requests." });
        return;
      }
      bucket = { count: 0, resetAt: now + options.windowMs };
      buckets.set(key, bucket);
    }

    bucket.count += 1;
    const remaining = Math.max(0, options.limit - bucket.count);
    const resetSeconds = Math.max(1, Math.ceil((bucket.resetAt - now) / 1000));
    res.setHeader("RateLimit-Limit", options.limit);
    res.setHeader("RateLimit-Remaining", remaining);
    res.setHeader("RateLimit-Reset", resetSeconds);
    if (bucket.count > options.limit) {
      res.setHeader("Retry-After", resetSeconds);
      res.status(429).json({ code: "rate_limited", message: "Too many requests." });
      return;
    }
    next();
  };
}

export const apiIpRateLimit = createRateLimit({
  name: "api-ip",
  limit: 300,
  windowMs: 60_000,
});

export const authIpRateLimit = createRateLimit({
  name: "auth-ip",
  limit: 12,
  windowMs: 60_000,
});

export const accountRateLimit = createRateLimit({
  name: "api-account",
  limit: 300,
  windowMs: 60_000,
  keyGenerator: (req) => req.authUser?.id ?? clientIp(req),
});

export async function blockBannedIp(
  req: Request,
  res: Response,
  next: NextFunction,
): Promise<void> {
  const ip = clientIp(req);
  const originalPath = req.originalUrl.split("?", 1)[0] ?? "";
  if (!ip || originalPath.startsWith("/api/ppay/callback/")) {
    next();
    return;
  }
  try {
    const result = await pool.query(
      "SELECT 1 FROM auth_ip_blocks WHERE ip_address = $1 LIMIT 1",
      [ip],
    );
    if (result.rowCount) {
      res.status(403).json({
        code: "account_or_ip_blocked",
        message: "Access is blocked for this account or network.",
      });
      return;
    }
    next();
  } catch (error) {
    next(error);
  }
}

export async function rememberAccountIp(
  userId: string,
  ip: string | null,
): Promise<void> {
  if (!ip) return;
  await pool.query(
    `INSERT INTO auth_account_ips (user_id, ip_address)
     VALUES ($1, $2)
     ON CONFLICT (user_id, ip_address)
     DO UPDATE SET last_seen_at = now()`,
    [userId, ip],
  );
  await pool.query(
    `DELETE FROM auth_account_ips
     WHERE user_id = $1
       AND ip_address NOT IN (
         SELECT ip_address FROM auth_account_ips
         WHERE user_id = $1
         ORDER BY last_seen_at DESC LIMIT 20
       )`,
    [userId],
  );
}
