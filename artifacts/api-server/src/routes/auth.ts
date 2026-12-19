import {
  Router,
  type IRouter,
  type Request,
  type Response,
} from "express";
import { pool } from "@workspace/db";
import {
  bearerToken,
  createRefreshToken,
  hashPassword,
  hashRefreshToken,
  refreshExpiresAt,
  signAccessToken,
  verifyAccessToken,
  verifyPassword,
} from "../lib/security";
import { optionalAuth, requireAuth } from "../middlewares/auth";
import {
  authIpRateLimit,
  clientIp,
  rememberAccountIp,
} from "../middlewares/traffic-security";

const router: IRouter = Router();
const accessLifetime = 15 * 60;

interface AuthAccount {
  id: string;
  phone: string;
  created_at: Date;
  updated_at: Date;
}

function phoneFromEmail(email: unknown): string | null {
  if (typeof email !== "string") return null;
  const match = email.trim().toLowerCase().match(/^([0-9]{6,15})@gmail\.com$/);
  return match?.[1] ?? null;
}

function authUser(account: AuthAccount, lastSignInAt?: Date) {
  const email = `${account.phone}@gmail.com`;
  return {
    id: account.id,
    aud: "authenticated",
    role: "authenticated",
    email,
    phone: account.phone,
    app_metadata: { provider: "email", providers: ["email"] },
    user_metadata: { phone: account.phone },
    identities: [],
    created_at: account.created_at.toISOString(),
    updated_at: account.updated_at.toISOString(),
    last_sign_in_at: (lastSignInAt ?? account.updated_at).toISOString(),
    email_confirmed_at: account.created_at.toISOString(),
    confirmed_at: account.created_at.toISOString(),
  };
}

function authError(
  res: Response,
  status: number,
  message: string,
  code = "validation_failed",
) {
  res.status(status).json({ code, msg: message, message });
}

function sessionResponse(account: AuthAccount, sessionId: string, refreshToken: string) {
  const accessToken = signAccessToken(account.id, sessionId);
  const expiresAt = Math.floor(Date.now() / 1000) + accessLifetime;
  return {
    access_token: accessToken,
    token_type: "bearer",
    expires_in: accessLifetime,
    expires_at: expiresAt,
    refresh_token: refreshToken,
    user: authUser(account, new Date()),
  };
}

async function createSession(account: AuthAccount) {
  const refreshToken = createRefreshToken();
  const expiresAt = refreshExpiresAt();
  const inserted = await pool.query<{ id: string }>(
    `INSERT INTO auth_sessions (account_id, refresh_token_hash, expires_at)
     VALUES ($1, $2, $3)
     RETURNING id`,
    [account.id, hashRefreshToken(refreshToken), expiresAt],
  );
  return sessionResponse(account, inserted.rows[0].id, refreshToken);
}

async function getAccountFromRequest(req: Request): Promise<AuthAccount | null> {
  const token = bearerToken(req.header("authorization"));
  if (!token) return null;
  const claims = verifyAccessToken(token);
  if (!claims) return null;
  const result = await pool.query<AuthAccount>(
    `SELECT a.id, a.phone, a.created_at, a.updated_at
     FROM auth_accounts a
     JOIN auth_sessions s ON s.account_id = a.id
     WHERE a.id = $1 AND s.id = $2
       AND s.revoked_at IS NULL AND s.expires_at > now()`,
    [claims.sub, claims.sid],
  );
  return result.rows[0] ?? null;
}

router.post("/auth/v1/signup", authIpRateLimit, async (req, res, next) => {
  const phone = phoneFromEmail(req.body?.email);
  const password = req.body?.password;
  if (!phone || typeof password !== "string" || password.length < 6) {
    authError(res, 400, "Enter a valid phone number and password.");
    return;
  }
  try {
    const passwordHash = await hashPassword(password);
    const result = await pool.query<AuthAccount>(
      `INSERT INTO auth_accounts (phone, password_hash)
       VALUES ($1, $2)
       RETURNING id, phone, created_at, updated_at`,
      [phone, passwordHash],
    );
    const account = result.rows[0];
    await rememberAccountIp(account.id, clientIp(req));
    res.status(200).json({
      ...await createSession(account),
      user: authUser(account, new Date()),
    });
  } catch (error) {
    if ((error as { code?: string }).code === "23505") {
      authError(res, 422, "User already registered", "user_already_exists");
      return;
    }
    next(error);
  }
});

router.post("/auth/v1/token", authIpRateLimit, async (req, res, next) => {
  const grantType = req.query.grant_type;
  try {
    if (grantType === "password") {
      const phone = phoneFromEmail(req.body?.email);
      const password = req.body?.password;
      if (!phone || typeof password !== "string") {
        authError(res, 400, "Invalid login credentials", "invalid_credentials");
        return;
      }
      const lockResult = await pool.query<{ locked_until: Date | null }>(
        "SELECT locked_until FROM auth_login_attempts WHERE phone = $1",
        [phone],
      );
      if (lockResult.rows[0]?.locked_until && lockResult.rows[0].locked_until > new Date()) {
        authError(res, 429, "Too many login attempts. Try again later.", "too_many_requests");
        return;
      }
      const result = await pool.query<
        AuthAccount & { password_hash: string; is_banned: boolean | null }
      >(
        `SELECT a.id, a.phone, a.created_at, a.updated_at, a.password_hash,
                p.is_banned
         FROM auth_accounts a LEFT JOIN "user" p ON p.id = a.id
         WHERE a.phone = $1`,
        [phone],
      );
      const account = result.rows[0];
      if (
        !account ||
        account.is_banned ||
        !(await verifyPassword(password, account.password_hash))
      ) {
        const attempt = await pool.query<{ locked_until: Date | null }>(
          `INSERT INTO auth_login_attempts
             (phone, window_started, failed_attempts, locked_until, updated_at)
           VALUES ($1, now(), 1, NULL, now())
           ON CONFLICT (phone) DO UPDATE SET
             window_started = CASE
               WHEN auth_login_attempts.window_started <= now() - interval '15 minutes'
               THEN now() ELSE auth_login_attempts.window_started END,
             failed_attempts = CASE
               WHEN auth_login_attempts.window_started <= now() - interval '15 minutes'
               THEN 1 ELSE auth_login_attempts.failed_attempts + 1 END,
             locked_until = CASE
               WHEN (CASE
                 WHEN auth_login_attempts.window_started <= now() - interval '15 minutes'
                 THEN 1 ELSE auth_login_attempts.failed_attempts + 1
               END) >= 5 THEN now() + interval '15 minutes'
               ELSE NULL END,
             updated_at = now()
           RETURNING locked_until`,
          [phone],
        );
        const locked = attempt.rows[0]?.locked_until;
        if (locked && locked > new Date()) {
          authError(res, 429, "Too many login attempts. Try again later.", "too_many_requests");
        } else {
          authError(res, 400, "Invalid login credentials", "invalid_credentials");
        }
        return;
      }
      await rememberAccountIp(account.id, clientIp(req));
      await pool.query("DELETE FROM auth_login_attempts WHERE phone = $1", [phone]);
      await pool.query("UPDATE auth_accounts SET updated_at = now() WHERE id = $1", [
        account.id,
      ]);
      res.status(200).json(await createSession(account));
      return;
    }

    if (grantType === "refresh_token") {
      const refreshToken = req.body?.refresh_token;
      if (typeof refreshToken !== "string" || refreshToken.length < 32) {
        authError(res, 400, "Invalid refresh token", "invalid_grant");
        return;
      }
      const client = await pool.connect();
      try {
        await client.query("BEGIN");
        const sessionResult = await client.query<{
          id: string;
          account_id: string;
          phone: string;
          created_at: Date;
          updated_at: Date;
        }>(
          `SELECT s.id, a.id AS account_id, a.phone, a.created_at, a.updated_at
           FROM auth_sessions s
           JOIN auth_accounts a ON a.id = s.account_id
           WHERE s.refresh_token_hash = $1 AND s.revoked_at IS NULL
             AND s.expires_at > now()
           FOR UPDATE OF s`,
          [hashRefreshToken(refreshToken)],
        );
        const session = sessionResult.rows[0];
        if (!session) {
          await client.query("ROLLBACK");
          authError(res, 400, "Invalid refresh token", "invalid_grant");
          return;
        }
        await client.query(
          "UPDATE auth_sessions SET revoked_at = now() WHERE id = $1",
          [session.id],
        );
        const nextRefresh = createRefreshToken();
        const expiry = refreshExpiresAt();
        const nextSession = await client.query<{ id: string }>(
          `INSERT INTO auth_sessions (account_id, refresh_token_hash, expires_at)
           VALUES ($1, $2, $3) RETURNING id`,
          [session.account_id, hashRefreshToken(nextRefresh), expiry],
        );
        await client.query("COMMIT");
        const account = {
          id: session.account_id,
          phone: session.phone,
          created_at: session.created_at,
          updated_at: session.updated_at,
        };
        res.status(200).json(
          sessionResponse(account, nextSession.rows[0].id, nextRefresh),
        );
      } catch (error) {
        await client.query("ROLLBACK");
        throw error;
      } finally {
        client.release();
      }
      return;
    }
    authError(res, 400, "Unsupported grant type", "unsupported_grant_type");
  } catch (error) {
    next(error);
  }
});

router.post("/auth/v1/logout", optionalAuth, async (req, res, next) => {
  try {
    const token = bearerToken(req.header("authorization"));
    const claims = token ? verifyAccessToken(token) : null;
    if (claims) {
      await pool.query(
        "UPDATE auth_sessions SET revoked_at = now() WHERE id = $1",
        [claims.sid],
      );
    }
    res.status(204).end();
  } catch (error) {
    next(error);
  }
});

router.get("/auth/v1/user", optionalAuth, requireAuth, async (req, res, next) => {
  try {
    const account = await getAccountFromRequest(req);
    if (!account) {
      authError(res, 401, "Invalid token", "user_not_found");
      return;
    }
    res.json(authUser(account));
  } catch (error) {
    next(error);
  }
});

router.patch(
  "/auth/v1/user",
  optionalAuth,
  requireAuth,
  async (req, res, next) => {
    try {
      const account = await getAccountFromRequest(req);
      if (!account) {
        authError(res, 401, "Invalid token", "user_not_found");
        return;
      }
      if (typeof req.body?.password === "string") {
        if (req.body.password.length < 6) {
          authError(res, 400, "Password must be at least 6 characters.");
          return;
        }
        const passwordHash = await hashPassword(req.body.password);
        await pool.query(
          "UPDATE auth_accounts SET password_hash = $1, updated_at = now() WHERE id = $2",
          [passwordHash, account.id],
        );
        await pool.query(
          `UPDATE auth_sessions SET revoked_at = now()
           WHERE account_id = $1 AND id <> $2 AND revoked_at IS NULL`,
          [account.id, req.authUser!.sessionId],
        );
      }
      if (req.body?.email && phoneFromEmail(req.body.email) !== account.phone) {
        authError(
          res,
          400,
          "The login identifier is the registered phone number.",
        );
        return;
      }
      res.json(authUser(account));
    } catch (error) {
      next(error);
    }
  },
);

router.post("/auth/v1/recover", (_req, res) => {
  res.status(501).json({
    code: "recovery_unavailable",
    msg: "Password recovery is not configured for phone accounts.",
    message: "Contact support to recover access to this account.",
  });
});

export default router;
