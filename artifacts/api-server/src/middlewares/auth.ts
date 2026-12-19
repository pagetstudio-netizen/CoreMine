import type { NextFunction, Request, Response } from "express";
import { pool } from "@workspace/db";
import { bearerToken, verifyAccessToken } from "../lib/security";

export interface AuthenticatedUser {
  id: string;
  phone: string;
  sessionId: string;
  role: string;
  isBanned: boolean;
}

declare global {
  namespace Express {
    interface Request {
      authUser?: AuthenticatedUser;
    }
  }
}

export async function optionalAuth(
  req: Request,
  _res: Response,
  next: NextFunction,
): Promise<void> {
  try {
    const token = bearerToken(req.header("authorization"));
    if (!token) {
      next();
      return;
    }
    const claims = verifyAccessToken(token);
    if (!claims) {
      next();
      return;
    }
    const result = await pool.query<{
      id: string;
      phone: string;
      role: string | null;
      is_banned: boolean | null;
    }>(
      `SELECT a.id, a.phone, p.role, p.is_banned
       FROM auth_accounts a
       JOIN auth_sessions s ON s.account_id = a.id
       LEFT JOIN "user" p ON p.id = a.id
       WHERE a.id = $1 AND s.id = $2
         AND s.revoked_at IS NULL AND s.expires_at > now()`,
      [claims.sub, claims.sid],
    );
    const account = result.rows[0];
    if (!account || account.is_banned) {
      next();
      return;
    }
    req.authUser = {
      id: account.id,
      phone: account.phone,
      sessionId: claims.sid,
      role: account.role ?? "user",
      isBanned: account.is_banned ?? false,
    };
    next();
  } catch (error) {
    next(error);
  }
}

export function requireAuth(
  req: Request,
  res: Response,
  next: NextFunction,
): void {
  if (!req.authUser) {
    res.status(401).json({
      code: "PGRST301",
      message: "Authentication required",
      details: null,
      hint: null,
    });
    return;
  }
  next();
}
