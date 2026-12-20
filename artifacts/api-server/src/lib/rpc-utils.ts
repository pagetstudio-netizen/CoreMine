import { randomBytes } from "node:crypto";
import { pool } from "@workspace/db";
import type { AuthenticatedUser } from "../middlewares/auth";
import { verifyPassword } from "./security";

const siteRefAlphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

export function generateSiteReference(prefix: "DEP" | "RET"): string {
  const bytes = randomBytes(10);
  let code = "";
  for (let i = 0; i < 10; i++) {
    code += siteRefAlphabet[bytes[i] % siteRefAlphabet.length];
  }
  const tag = prefix === "DEP" ? "D" : "R";
  return `CM-${tag}${code.slice(0, 4)}-${code.slice(4, 9)}`;
}

export interface QueryRunner {
  query<Row = Record<string, unknown>>(
    text: string,
    values?: any[],
  ): Promise<{ rows: Row[]; rowCount: number | null }>;
}

export class RpcError extends Error {
  constructor(
    message: string,
    public readonly status = 400,
    public readonly code = "P0001",
  ) {
    super(message);
  }
}

export function requireUser(user: AuthenticatedUser | undefined): AuthenticatedUser {
  if (!user) throw new RpcError("authentication_required", 401, "28000");
  return user;
}

export async function requireAdmin(
  client: QueryRunner,
  user: AuthenticatedUser | undefined,
  requireAccessCode = false,
): Promise<AuthenticatedUser> {
  const actor = requireUser(user);
  const result = await client.query(
    `SELECT 1 FROM balance_admins WHERE user_id = $1`,
    [actor.id],
  );
  if (!result.rowCount) {
    throw new RpcError("admin_only", 403, "42501");
  }
  if (requireAccessCode) {
    const access = await client.query<{
      code_hash: string;
      grant_until: Date | null;
      grant_session_id: string | null;
    }>(
      `SELECT code_hash, grant_until, grant_session_id
       FROM admin_access_codes WHERE user_id = $1`,
      [actor.id],
    );
    const row = access.rows[0];
    if (
      !row ||
      !row.grant_until ||
      row.grant_until.getTime() <= Date.now() ||
      row.grant_session_id !== actor.sessionId
    ) {
      throw new RpcError("admin_access_code_required", 403, "42501");
    }
  }
  return actor;
}

export async function verifyAdminCode(
  client: QueryRunner,
  user: AuthenticatedUser,
  code: string,
): Promise<boolean> {
  const result = await client.query<{
    code_hash: string;
    failed_attempts: number;
    locked_until: Date | null;
  }>(
    `SELECT code_hash, failed_attempts, locked_until
     FROM admin_access_codes WHERE user_id = $1 FOR UPDATE`,
    [user.id],
  );
  const access = result.rows[0];
  if (!access || (access.locked_until && access.locked_until > new Date())) {
    return false;
  }
  const matches = await verifyPassword(code, access.code_hash);
  if (matches) {
    await client.query(
      `UPDATE admin_access_codes
       SET failed_attempts = 0, locked_until = NULL,
           grant_until = now() + interval '15 minutes',
           grant_session_id = $2, updated_at = now()
       WHERE user_id = $1`,
      [user.id, user.sessionId],
    );
    return true;
  }
  const attempts = access.failed_attempts + 1;
  await client.query(
    `UPDATE admin_access_codes
     SET failed_attempts = $2,
         locked_until = CASE WHEN $2 >= 4 THEN now() + interval '15 minutes'
                             ELSE NULL END,
         grant_until = NULL, grant_session_id = NULL,
         updated_at = now()
     WHERE user_id = $1`,
    [user.id, attempts],
  );
  return false;
}

export async function recordAdminAction(
  client: QueryRunner,
  actorId: string,
  targetId: string | null,
  action: string,
  details: Record<string, unknown> = {},
): Promise<void> {
  await client.query(
    `INSERT INTO admin_action_log (actor_id, target_id, action, details)
     VALUES ($1, $2, $3, $4::jsonb)`,
    [actorId, targetId, action, JSON.stringify(details)],
  );
}

export async function applyBalanceDelta(
  client: QueryRunner,
  userId: string,
  delta: number,
  allowNegative = false,
): Promise<number | null> {
  const result = await client.query<{ solde: number }>(
    `UPDATE "user" SET
       solde = coalesce(solde, 0) + $2,
       revenu_auj = CASE
         WHEN revenu_auj_jour = (now() AT TIME ZONE 'Africa/Lagos')::date
           THEN coalesce(revenu_auj, 0)
         ELSE 0
       END + greatest($2, 0),
       revenu_auj_jour = (now() AT TIME ZONE 'Africa/Lagos')::date
     WHERE id = $1
       AND ($3::boolean OR coalesce(solde, 0) + $2 >= 0)
     RETURNING solde`,
    [userId, delta, allowNegative],
  );
  return result.rows[0]?.solde ?? null;
}

export function stringArg(
  args: Record<string, unknown>,
  key: string,
  required = true,
): string | null {
  const value = args[key];
  if (value == null && !required) return null;
  if (typeof value !== "string") {
    throw new RpcError(`invalid_${key}`, 400, "22023");
  }
  return value;
}

export function numberArg(
  args: Record<string, unknown>,
  key: string,
  required = true,
): number | null {
  const value = args[key];
  if (value == null && !required) return null;
  const parsed = typeof value === "number" ? value : Number(value);
  if (!Number.isFinite(parsed)) {
    throw new RpcError(`invalid_${key}`, 400, "22023");
  }
  return parsed;
}

export function booleanArg(
  args: Record<string, unknown>,
  key: string,
  required = true,
): boolean | null {
  const value = args[key];
  if (value == null && !required) return null;
  if (typeof value !== "boolean") {
    throw new RpcError(`invalid_${key}`, 400, "22023");
  }
  return value;
}

export function isValidSupportContactUrl(
  platform: string,
  value: string,
): boolean {
  try {
    const url = new URL(value);
    if (
      url.protocol !== "https:" ||
      url.username ||
      url.password ||
      url.port !== "" ||
      value.length > 500
    ) {
      return false;
    }
    const hostname = url.hostname.toLowerCase().replace(/\.$/, "");
    const allowedHosts =
      platform === "telegram"
        ? new Set(["t.me", "telegram.me"])
        : platform === "whatsapp"
          ? new Set([
              "wa.me",
              "api.whatsapp.com",
              "chat.whatsapp.com",
              "whatsapp.com",
              "www.whatsapp.com",
            ])
          : new Set<string>();
    return allowedHosts.has(hostname);
  } catch {
    return false;
  }
}

export async function inTransaction<T>(
  fn: (client: QueryRunner) => Promise<T>,
): Promise<T> {
  const client = await pool.connect();
  try {
    await client.query("BEGIN");
    const result = await fn(client);
    await client.query("COMMIT");
    return result;
  } catch (error) {
    await client.query("ROLLBACK");
    throw error;
  } finally {
    client.release();
  }
}
