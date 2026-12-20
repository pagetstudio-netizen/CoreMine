import { randomUUID } from "node:crypto";
import { pool } from "@workspace/db";
import type { AuthenticatedUser } from "../middlewares/auth";
import {
  applyBalanceDelta,
  booleanArg,
  inTransaction,
  isValidSupportContactUrl,
  numberArg,
  recordAdminAction,
  requireAdmin,
  requireUser,
  RpcError,
  stringArg,
  verifyAdminCode,
} from "./rpc-utils";
import { hashPassword, verifyPassword } from "./security";
import { getPlatformSettings } from "./platform-settings";

type Args = Record<string, unknown>;
type RpcHandler = (
  args: Args,
  user: AuthenticatedUser | undefined,
) => Promise<unknown>;

function positiveInteger(args: Args, key: string): number {
  const value = numberArg(args, key);
  if (value === null || !Number.isInteger(value) || value <= 0) {
    throw new RpcError(`invalid_${key}`, 400, "22023");
  }
  return value;
}

function validHttpUrl(value: string): boolean {
  try {
    const url = new URL(value);
    return url.protocol === "https:" || url.protocol === "http:";
  } catch {
    return false;
  }
}

function integerBetween(
  args: Args,
  key: string,
  minimum: number,
  maximum: number,
): number {
  const value = numberArg(args, key);
  if (
    value === null ||
    !Number.isInteger(value) ||
    value < minimum ||
    value > maximum
  ) {
    throw new RpcError(`invalid_${key}`, 400, "22023");
  }
  return value;
}

function validTime(value: string): boolean {
  return /^(?:[01]\d|2[0-3]):[0-5]\d$/.test(value);
}

function validTimeZone(value: string): boolean {
  try {
    new Intl.DateTimeFormat("en-US", { timeZone: value });
    return value.length <= 80;
  } catch {
    return false;
  }
}

function getConfiguredAdminRoute(): string {
  const raw = (process.env["ADMIN_PANEL_ROUTE"] ?? "").trim();
  const cleaned = raw.replace(/^\/+|\/+$/g, "");
  if (
    !cleaned ||
    !/^[a-zA-Z0-9/_-]{3,120}$/.test(cleaned) ||
    cleaned.toLowerCase() === "admin" ||
    cleaned.toLowerCase().startsWith("admin/")
  ) {
    throw new RpcError("admin_route_not_configured", 503, "P0001");
  }
  return `/${cleaned}`;
}

export const adminRpcHandlers: Record<string, RpcHandler> = {
  get_admin_panel_route: async (_args, user) => {
    await requireAdmin(pool, user, false);
    return { route: getConfiguredAdminRoute() };
  },
  is_balance_admin_member: async (_args, user) => {
    if (!user) return false;
    const result = await pool.query(
      "SELECT 1 FROM balance_admins WHERE user_id = $1",
      [user.id],
    );
    return Boolean(result.rowCount);
  },
  admin_has_access_code: async (_args, user) => {
    const actor = requireUser(user);
    const result = await pool.query(
      "SELECT 1 FROM admin_access_codes WHERE user_id = $1",
      [actor.id],
    );
    return Boolean(result.rowCount);
  },
  admin_verify_access_code: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user);
      const code = stringArg(args, "p_code") ?? "";
      if (!/^\d{6}$/.test(code)) return false;
      return verifyAdminCode(client, actor, code);
    }),
  admin_enroll_access_code: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user);
      const code = stringArg(args, "p_code") ?? "";
      if (!/^\d{6}$/.test(code)) {
        throw new RpcError("invalid_admin_access_code", 400, "22023");
      }
      const existing = await client.query(
        "SELECT 1 FROM admin_access_codes WHERE user_id = $1 FOR UPDATE",
        [actor.id],
      );
      if (existing.rowCount) {
        throw new RpcError("admin_access_code_already_set", 409, "23505");
      }
      await client.query(
        `INSERT INTO admin_access_codes (user_id, code_hash)
         VALUES ($1, $2)`,
        [actor.id, await hashPassword(code)],
      );
      await client.query(
        `UPDATE admin_access_codes SET grant_until = now() + interval '15 minutes',
         grant_session_id = $2 WHERE user_id = $1`,
        [actor.id, actor.sessionId],
      );
      return true;
    }),
  admin_change_access_code: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user);
      const current = stringArg(args, "p_current_code") ?? "";
      const next = stringArg(args, "p_new_code") ?? "";
      if (!/^\d{6}$/.test(current) || !/^\d{6}$/.test(next) || current === next) {
        throw new RpcError("invalid_admin_access_code", 400, "22023");
      }
      const stored = await client.query<{ code_hash: string }>(
        "SELECT code_hash FROM admin_access_codes WHERE user_id = $1 FOR UPDATE",
        [actor.id],
      );
      if (!stored.rows[0] || !(await verifyPassword(current, stored.rows[0].code_hash))) {
        throw new RpcError("admin_access_code_invalid", 403, "42501");
      }
      await client.query(
        `UPDATE admin_access_codes SET code_hash = $2, failed_attempts = 0,
         locked_until = NULL, grant_until = now() + interval '15 minutes',
         grant_session_id = $3,
         updated_at = now() WHERE user_id = $1`,
        [actor.id, await hashPassword(next), actor.sessionId],
      );
      return true;
    }),
  admin_dashboard_stats: async (args, user) =>
    inTransaction(async (client) => {
      await requireAdmin(client, user, true);
      const requestedDate = stringArg(args, "p_date", false)?.trim() || null;
      if (requestedDate && !/^\d{4}-\d{2}-\d{2}$/.test(requestedDate)) {
        throw new RpcError("invalid_date", 400, "22023");
      }
      const settingsRow = await client.query<{
        stats_reset_at: Date | null;
        withdrawal_timezone: string | null;
      }>(
        `SELECT stats_reset_at, withdrawal_timezone
         FROM platform_settings WHERE id = true LIMIT 1`,
      );
      const resetAt = settingsRow.rows[0]?.stats_reset_at ?? null;
      const tz = settingsRow.rows[0]?.withdrawal_timezone || "Africa/Lagos";
      const result = await client.query(
        `WITH ctx AS (
           SELECT
             coalesce($1::date, (now() AT TIME ZONE $2)::date) AS target_date,
             (now() AT TIME ZONE $2)::date AS today_date,
             $3::timestamptz AS reset_at
         )
         SELECT
           to_char(ctx.target_date, 'YYYY-MM-DD') AS selected_date,
           ctx.reset_at AS stats_reset_at,
           count(u.*)::int AS users_total,
           (count(u.*) FILTER (WHERE u.role = 'user'))::int AS users_regular,
           (count(u.*) FILTER (WHERE u.role = 'promoter'))::int AS users_promoter,
           (count(u.*) FILTER (WHERE u.role = 'admin'))::int AS users_admin,
           (count(u.*) FILTER (WHERE u.is_banned IS TRUE))::int AS users_banned,
           (count(u.*) FILTER (WHERE u.withdrawal_blocked IS TRUE))::int AS users_withdrawal_blocked,
           (count(u.*) FILTER (WHERE (u.created_at AT TIME ZONE $2)::date = ctx.target_date))::int AS new_users_selected_date,
           coalesce(sum(u.solde), 0)::double precision AS wallet_total,
           coalesce(sum(u.solde_bonus), 0)::double precision AS wallet_bonus_total,
           coalesce(sum(CASE WHEN u.revenu_auj_jour = ctx.today_date THEN u.revenu_auj ELSE 0 END), 0)::double precision AS revenue_today,
           coalesce(sum(u.tt_revenu), 0)::double precision AS revenue_all_time,
           coalesce(sum(u.valeur_produits), 0)::double precision AS product_value_total,
           coalesce(sum(u."TT_benefice"), 0)::double precision AS commissions_distributed_total,
           (SELECT count(DISTINCT id)::int FROM produit_user) AS users_with_products_count,
           (SELECT count(*)::int FROM recharge r, ctx
             WHERE r.termine IS NOT TRUE AND r.rejete IS NOT TRUE
               AND (ctx.reset_at IS NULL OR r.created_at >= ctx.reset_at)) AS deposits_pending_count,
           (SELECT coalesce(sum(r.montant), 0)::double precision FROM recharge r, ctx
             WHERE r.termine IS NOT TRUE AND r.rejete IS NOT TRUE
               AND (ctx.reset_at IS NULL OR r.created_at >= ctx.reset_at)) AS deposits_pending_amount,
           (SELECT count(*)::int FROM recharge r, ctx
             WHERE r.termine IS TRUE
               AND (ctx.reset_at IS NULL OR r.created_at >= ctx.reset_at)) AS deposits_approved_count,
           (SELECT coalesce(sum(r.montant), 0)::double precision FROM recharge r, ctx
             WHERE r.termine IS TRUE
               AND (ctx.reset_at IS NULL OR r.created_at >= ctx.reset_at)) AS deposits_approved_amount,
           (SELECT count(*)::int FROM recharge r, ctx
             WHERE r.rejete IS TRUE
               AND (ctx.reset_at IS NULL OR r.created_at >= ctx.reset_at)) AS deposits_rejected_count,
           (SELECT count(*)::int FROM recharge r, ctx
             WHERE r.termine IS TRUE
               AND (r.created_at AT TIME ZONE $2)::date = ctx.today_date
               AND (ctx.reset_at IS NULL OR r.created_at >= ctx.reset_at)) AS deposits_today_count,
           (SELECT coalesce(sum(r.montant), 0)::double precision FROM recharge r, ctx
             WHERE r.termine IS TRUE
               AND (r.created_at AT TIME ZONE $2)::date = ctx.today_date
               AND (ctx.reset_at IS NULL OR r.created_at >= ctx.reset_at)) AS deposits_today_amount,
           (SELECT count(*)::int FROM recharge r, ctx
             WHERE r.termine IS TRUE
               AND (r.created_at AT TIME ZONE $2)::date = ctx.target_date) AS deposits_selected_date_count,
           (SELECT coalesce(sum(r.montant), 0)::double precision FROM recharge r, ctx
             WHERE r.termine IS TRUE
               AND (r.created_at AT TIME ZONE $2)::date = ctx.target_date) AS deposits_selected_date_amount,
           (SELECT count(*)::int FROM retrait r, ctx
             WHERE r.termine IS NOT TRUE AND r.rejete IS NOT TRUE
               AND (ctx.reset_at IS NULL OR r.created_at >= ctx.reset_at)) AS withdrawals_pending_count,
           (SELECT coalesce(sum(r.montant), 0)::double precision FROM retrait r, ctx
             WHERE r.termine IS NOT TRUE AND r.rejete IS NOT TRUE
               AND (ctx.reset_at IS NULL OR r.created_at >= ctx.reset_at)) AS withdrawals_pending_amount,
           (SELECT count(*)::int FROM retrait r, ctx
             WHERE r.termine IS TRUE
               AND (ctx.reset_at IS NULL OR r.created_at >= ctx.reset_at)) AS withdrawals_approved_count,
           (SELECT coalesce(sum(r.montant), 0)::double precision FROM retrait r, ctx
             WHERE r.termine IS TRUE
               AND (ctx.reset_at IS NULL OR r.created_at >= ctx.reset_at)) AS withdrawals_approved_amount,
           (SELECT count(*)::int FROM retrait r, ctx
             WHERE r.rejete IS TRUE
               AND (ctx.reset_at IS NULL OR r.created_at >= ctx.reset_at)) AS withdrawals_rejected_count,
           (SELECT count(*)::int FROM retrait r, ctx
             WHERE r.termine IS TRUE
               AND (r.created_at AT TIME ZONE $2)::date = ctx.today_date
               AND (ctx.reset_at IS NULL OR r.created_at >= ctx.reset_at)) AS withdrawals_today_count,
           (SELECT coalesce(sum(r.montant), 0)::double precision FROM retrait r, ctx
             WHERE r.termine IS TRUE
               AND (r.created_at AT TIME ZONE $2)::date = ctx.today_date
               AND (ctx.reset_at IS NULL OR r.created_at >= ctx.reset_at)) AS withdrawals_today_amount,
           (SELECT count(*)::int FROM retrait r, ctx
             WHERE r.termine IS TRUE
               AND (r.created_at AT TIME ZONE $2)::date = ctx.target_date) AS withdrawals_selected_date_count,
           (SELECT coalesce(sum(r.montant), 0)::double precision FROM retrait r, ctx
             WHERE r.termine IS TRUE
               AND (r.created_at AT TIME ZONE $2)::date = ctx.target_date) AS withdrawals_selected_date_amount,
           (SELECT count(*)::int FROM produit_user) AS products_owned_count,
           (SELECT coalesce(sum(montant), 0)::double precision FROM produit_user) AS products_owned_value,
           (SELECT count(*)::int FROM "user" profile, ctx WHERE profile.bonus_claimed_on = ctx.target_date) AS daily_bonus_claims,
           (SELECT coalesce(sum(CASE greatest(1, least(7, profile.bonus_streak_day))
             WHEN 1 THEN 10 WHEN 2 THEN 20 WHEN 3 THEN 50 WHEN 4 THEN 80
             WHEN 5 THEN 150 WHEN 6 THEN 200 ELSE 500 END), 0)::double precision
            FROM "user" profile, ctx
            WHERE profile.bonus_claimed_on = ctx.target_date) AS daily_bonus_paid
         FROM "user" u
         CROSS JOIN ctx
         GROUP BY ctx.target_date, ctx.today_date, ctx.reset_at`,
        [requestedDate, tz, resetAt],
      );
      if (result.rows[0]) return result.rows[0];
      return {
        selected_date: requestedDate ?? new Date().toISOString().slice(0, 10),
        stats_reset_at: resetAt,
        users_total: 0,
        users_regular: 0,
        users_promoter: 0,
        users_admin: 0,
        users_banned: 0,
        users_withdrawal_blocked: 0,
        new_users_selected_date: 0,
        wallet_total: 0,
        wallet_bonus_total: 0,
        revenue_today: 0,
        revenue_all_time: 0,
        product_value_total: 0,
        commissions_distributed_total: 0,
        users_with_products_count: 0,
        deposits_pending_count: 0,
        deposits_pending_amount: 0,
        deposits_approved_count: 0,
        deposits_approved_amount: 0,
        deposits_rejected_count: 0,
        deposits_today_count: 0,
        deposits_today_amount: 0,
        deposits_selected_date_count: 0,
        deposits_selected_date_amount: 0,
        withdrawals_pending_count: 0,
        withdrawals_pending_amount: 0,
        withdrawals_approved_count: 0,
        withdrawals_approved_amount: 0,
        withdrawals_rejected_count: 0,
        withdrawals_today_count: 0,
        withdrawals_today_amount: 0,
        withdrawals_selected_date_count: 0,
        withdrawals_selected_date_amount: 0,
        products_owned_count: 0,
        products_owned_value: 0,
        daily_bonus_claims: 0,
        daily_bonus_paid: 0,
      };
    }),
  admin_reset_dashboard_stats: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const pin = stringArg(args, "p_pin")?.trim() ?? "";
      if (!/^\d{6}$/.test(pin)) {
        throw new RpcError("invalid_admin_pin", 400, "22023");
      }
      const verified = await verifyAdminCode(client, actor, pin);
      if (!verified) {
        throw new RpcError("invalid_admin_pin", 403, "42501");
      }
      await client.query(
        `INSERT INTO platform_settings (id, stats_reset_at, updated_by, updated_at)
         VALUES (true, now(), $1, now())
         ON CONFLICT (id) DO UPDATE
         SET stats_reset_at = now(), updated_by = EXCLUDED.updated_by, updated_at = now()`,
        [actor.id],
      );
      await recordAdminAction(client, actor.id, null, "dashboard_stats_reset");
      return true;
    }),
  admin_list_users: async (args, user) =>
    inTransaction(async (client) => {
      await requireAdmin(client, user, true);
      const role = stringArg(args, "p_role") ?? "";
      const search = stringArg(args, "p_search", false)?.trim() || null;
      if (!["all", "user", "promoter", "admin"].includes(role)) {
        throw new RpcError("invalid_user_role", 400, "22023");
      }
      const result = await client.query(
        `SELECT u.id, u.email, a.phone AS account_phone,
          coalesce(nullif(u.telephone, ''), nullif(u.whatsapp, ''), a.phone) AS telephone,
          u.whatsapp, u.pays, u.code_invitation, u.code_parrain, u.parrain_id,
          u.role, u.is_banned, u.withdrawal_blocked, u.require_referral_for_withdrawal,
          u.solde, u.revenu_auj, u.revenu_auj_jour,
          u.tt_recharge, u.tt_retrait, u.tt_revenu, u.valeur_produits,
          u."TT_benefice" AS total_commissions,
          u.uv_lv1, u.uv_lv2, u.uv_lv3, u.created_at
         FROM "user" u
         LEFT JOIN auth_accounts a ON a.id = u.id
         WHERE ($1 = 'all' OR u.role = $1)
           AND ($2::text IS NULL
             OR u.id::text ILIKE '%' || $2 || '%'
             OR coalesce(a.phone, '') ILIKE '%' || $2 || '%'
             OR coalesce(u.telephone, '') ILIKE '%' || $2 || '%'
             OR coalesce(u.whatsapp, '') ILIKE '%' || $2 || '%'
             OR coalesce(u.email, '') ILIKE '%' || $2 || '%'
             OR coalesce(u.code_invitation, '') ILIKE '%' || $2 || '%'
             OR coalesce(u.code_parrain, '') ILIKE '%' || $2 || '%')
         ORDER BY u.created_at DESC NULLS LAST, u.id LIMIT 250`,
        [role, search],
      );
      return result.rows;
    }),
  admin_get_user_profile: async (args, user) =>
    inTransaction(async (client) => {
      await requireAdmin(client, user, true);
      const userId = stringArg(args, "p_user_id") ?? "";
      const profileResult = await client.query(
        `SELECT u.num, u.id, u.email, a.phone AS account_phone,
          coalesce(nullif(u.telephone, ''), nullif(u.whatsapp, ''), a.phone) AS telephone,
          coalesce(nullif(u.whatsapp, ''), a.phone) AS whatsapp,
          u.role, u.is_banned, u.withdrawal_blocked, u.require_referral_for_withdrawal,
          u.solde, u.solde_bonus, u.tt_recharge, u.tt_retrait, u.tt_revenu,
          u.tt_revenucumule, u.revenu_auj, u.revenu_auj_jour, u.revenu_hash,
          u.tt_machine, u.valeur_produits, u.revenu_minage, u.valeur_minage,
          u.code_invitation, u.code_parrain, u.parrain_id, u.pays, u.niveau_cm,
          u.uv_lv1, u.uv_lv2, u.uv_lv3, u.tt_parrainage,
          u.benef_lv1, u.benef_lv2, u.benef_lv3, u."TT_benefice",
          u.has_purchased_product, u.created_at
         FROM "user" u
         LEFT JOIN auth_accounts a ON a.id = u.id
         WHERE u.id = $1`,
        [userId],
      );
      if (!profileResult.rows[0]) throw new RpcError("user_not_found", 404, "P0002");
      const accountResult = await client.query(
        `SELECT phone, created_at, updated_at AS last_sign_in_at
         FROM auth_accounts WHERE id = $1`,
        [userId],
      );
      const bankcardResult = await client.query(
        `SELECT numero, nom_client, methode, created_at
         FROM bankcard WHERE id = $1`,
        [userId],
      );
      const historyResult = await client.query(
        `SELECT id, ip_address, old_numero, new_numero,
          old_nom_client, new_nom_client, old_methode, new_methode, created_at
         FROM bankcard_audit_log
         WHERE user_id = $1
         ORDER BY created_at DESC, id DESC
         LIMIT 50`,
        [userId],
      );
      return {
        profile: profileResult.rows[0],
        account: accountResult.rows[0] ?? null,
        bankcard: bankcardResult.rows[0] ?? null,
        bankcard_history: historyResult.rows,
      };
    }),
  admin_change_user_role: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const userId = stringArg(args, "p_user_id") ?? "";
      const role = stringArg(args, "p_role") ?? "";
      const adminPin = stringArg(args, "p_admin_pin", false)?.trim() ?? "";
      if (!["user", "promoter", "admin"].includes(role)) {
        throw new RpcError("invalid_role_change", 400, "22023");
      }
      if (userId === actor.id && role !== actor.role) {
        throw new RpcError("cannot_change_own_admin_role", 403, "42501");
      }
      if (role === "admin" && !/^\d{6}$/.test(adminPin)) {
        throw new RpcError("admin_pin_required", 400, "22023");
      }
      const target = await client.query<{ role: string }>(
        'SELECT role FROM "user" WHERE id = $1 FOR UPDATE',
        [userId],
      );
      if (!target.rows[0]) throw new RpcError("user_not_found", 404, "P0002");
      const adminCount = await client.query<{ count: string }>(
        "SELECT count(*)::text AS count FROM balance_admins",
      );
      const member = await client.query(
        "SELECT 1 FROM balance_admins WHERE user_id = $1",
        [userId],
      );
      if (
        role !== "admin" &&
        member.rowCount &&
        Number(adminCount.rows[0].count) <= 1
      ) {
        throw new RpcError("cannot_remove_last_admin", 400, "P0001");
      }
      await client.query('UPDATE "user" SET role = $2 WHERE id = $1', [
        userId,
        role,
      ]);
      if (role === "admin") {
        await client.query(
          "INSERT INTO balance_admins (user_id) VALUES ($1) ON CONFLICT DO NOTHING",
          [userId],
        );
        const pinHash = await hashPassword(adminPin);
        await client.query(
          `INSERT INTO admin_access_codes
             (user_id, code_hash, failed_attempts, locked_until, grant_until, grant_session_id, updated_at)
           VALUES ($1, $2, 0, NULL, NULL, NULL, now())
           ON CONFLICT (user_id) DO UPDATE
             SET code_hash = EXCLUDED.code_hash,
                 failed_attempts = 0,
                 locked_until = NULL,
                 grant_until = NULL,
                 grant_session_id = NULL,
                 updated_at = now()`,
          [userId, pinHash],
        );
      } else {
        await client.query("DELETE FROM balance_admins WHERE user_id = $1", [
          userId,
        ]);
        await client.query("DELETE FROM admin_access_codes WHERE user_id = $1", [
          userId,
        ]);
      }
      await recordAdminAction(client, actor.id, userId, "role_changed", { role });
      return true;
    }),
  admin_delete_user: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const userId = stringArg(args, "p_user_id")?.trim() ?? "";
      const adminPin = stringArg(args, "p_admin_pin")?.trim() ?? "";

      if (!userId) {
        throw new RpcError("user_not_found", 404, "P0002");
      }
      if (!/^\d{6}$/.test(adminPin)) {
        throw new RpcError("invalid_admin_pin", 403, "42501");
      }
      if (userId === actor.id) {
        throw new RpcError("cannot_delete_own_admin_account", 403, "42501");
      }

      // Vérifie le code PIN de l'administrateur à chaque requête
      const pinRow = await client.query<{
        code_hash: string;
        failed_attempts: number;
        locked_until: Date | null;
      }>(
        `SELECT code_hash, failed_attempts, locked_until
         FROM admin_access_codes
         WHERE user_id = $1 FOR UPDATE`,
        [actor.id],
      );
      const storedPin = pinRow.rows[0];
      if (!storedPin) {
        throw new RpcError("admin_access_code_required", 403, "42501");
      }
      if (
        storedPin.locked_until &&
        new Date(storedPin.locked_until).getTime() > Date.now()
      ) {
        throw new RpcError("admin_access_code_locked", 429, "P0001");
      }
      const pinValid = await verifyPassword(adminPin, storedPin.code_hash);
      if (!pinValid) {
        const nextAttempts = Number(storedPin.failed_attempts ?? 0) + 1;
        const lockUntil =
          nextAttempts >= 5 ? new Date(Date.now() + 15 * 60 * 1000) : null;
        await client.query(
          `UPDATE admin_access_codes
           SET failed_attempts = $2,
               locked_until = $3,
               updated_at = now()
           WHERE user_id = $1`,
          [actor.id, nextAttempts, lockUntil],
        );
        throw new RpcError("invalid_admin_pin", 403, "42501");
      }
      if (Number(storedPin.failed_attempts ?? 0) > 0) {
        await client.query(
          `UPDATE admin_access_codes
           SET failed_attempts = 0, locked_until = NULL, updated_at = now()
           WHERE user_id = $1`,
          [actor.id],
        );
      }

      const targetResult = await client.query<{
        id: string;
        role: string;
        phone: string | null;
        telephone: string | null;
        is_balance_admin: boolean;
      }>(
        `SELECT u.id, u.role, a.phone, u.telephone,
                (b.user_id IS NOT NULL) AS is_balance_admin
         FROM "user" u
         LEFT JOIN auth_accounts a ON a.id = u.id
         LEFT JOIN balance_admins b ON b.user_id = u.id
         WHERE u.id = $1
         FOR UPDATE OF u`,
        [userId],
      );
      const target = targetResult.rows[0];
      if (!target) {
        throw new RpcError("user_not_found", 404, "P0002");
      }
      if (target.role === "admin" || target.is_balance_admin) {
        throw new RpcError("cannot_delete_admin_account", 403, "42501");
      }

      // Suppression complète des historiques et traces liées au compte
      await client.query(
        "DELETE FROM admin_action_log WHERE target_id = $1",
        [userId],
      );
      const phones = [target.phone, target.telephone].filter(
        (p): p is string => Boolean(p && p.trim()),
      );
      if (phones.length > 0) {
        await client.query(
          "DELETE FROM auth_login_attempts WHERE phone = ANY($1::text[])",
          [phones],
        );
      }
      // ON DELETE CASCADE supprime user, sessions, dépôts, retraits, produits,
      // cartes bancaires, bonus, gains_cm, parrainages et messages support.
      await client.query("DELETE FROM auth_accounts WHERE id = $1", [userId]);

      await recordAdminAction(
        client,
        actor.id,
        null,
        "user_deleted_permanently",
        {
          deleted_user_id: userId,
          deleted_phone: target.phone ?? target.telephone ?? null,
        },
      );
      return true;
    }),
  admin_adjust_user_balance: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const userId = stringArg(args, "p_user_id") ?? "";
      const delta = numberArg(args, "p_delta");
      const reason = stringArg(args, "p_reason")?.trim() ?? "";
      if (delta === null || !Number.isFinite(delta) || delta === 0 || Math.abs(delta) > 1_000_000_000 || !reason || reason.length > 300) {
        throw new RpcError("invalid_balance_adjustment", 400, "22023");
      }
      const balance = await applyBalanceDelta(client, userId, delta);
      if (balance === null) {
        const exists = await client.query('SELECT 1 FROM "user" WHERE id = $1', [userId]);
        throw new RpcError(exists.rowCount ? "balance_cannot_be_negative" : "user_not_found", 400, "22023");
      }
      await recordAdminAction(client, actor.id, userId, "balance_adjusted", {
        delta,
        balance_after: balance,
        reason,
      });
      return balance;
    }),
  admin_assign_product: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const userId = stringArg(args, "p_user_id") ?? "";
      const productId = positiveInteger(args, "p_product_id");
      const product = await client.query<{
        id: number; nom_produits: string; image: string | null; montant: number;
        revenus: number; periode: string | null; temps: number; taux: string | null;
      }>(
        `SELECT * FROM "Produits" WHERE id = $1 AND disponibilite IS TRUE
         AND coalesce(montant,0) > 0 AND coalesce(temps,0) > 0 AND revenus IS NOT NULL
         FOR SHARE`,
        [productId],
      );
      const row = product.rows[0];
      if (!row) throw new RpcError("product_unavailable", 404, "P0002");
      const inserted = await client.query<{ num: number }>(
        `INSERT INTO produit_user
          (id, produit_id, nom, image, montant, revenu, periode, temps, taux,
           collecte, expires_at, request_id, request_version)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,false,now() + interval '24 hours',$10,2)
         RETURNING num`,
        [userId, row.id, row.nom_produits, row.image, row.montant, row.revenus,
          row.periode, row.temps, row.taux, randomUUID()],
      );
      await client.query(
        'UPDATE "user" SET tt_machine = coalesce(tt_machine,0) + $2 WHERE id = $1',
        [userId, row.montant],
      );
      await recordAdminAction(client, actor.id, userId, "product_assigned", {
        product_id: row.id,
        product_name: row.nom_produits,
        position_num: inserted.rows[0].num,
      });
      return inserted.rows[0].num;
    }),
  admin_list_user_products: async (args, user) =>
    inTransaction(async (client) => {
      await requireAdmin(client, user, true);
      const userId = stringArg(args, "p_user_id") ?? "";
      const result = await client.query(
        `SELECT num, id, produit_id, nom, image, montant, revenu, periode, temps,
          taux, collecte, created_at, expires_at
         FROM produit_user WHERE id = $1 ORDER BY created_at DESC, num DESC`,
        [userId],
      );
      return result.rows;
    }),
  admin_remove_user_product: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const userId = stringArg(args, "p_user_id") ?? "";
      const num =
        args.p_position_num !== undefined
          ? positiveInteger(args, "p_position_num")
          : positiveInteger(args, "p_num");
      const result = await client.query(
        "DELETE FROM produit_user WHERE num = $1 AND id = $2 RETURNING montant, nom",
        [num, userId],
      );
      if (!result.rowCount) throw new RpcError("product_position_not_found", 404, "P0002");
      await recordAdminAction(client, actor.id, userId, "product_removed", {
        position_num: num,
        amount: result.rows[0].montant,
      });
      return true;
    }),
  admin_set_withdrawal_blocked: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const userId = stringArg(args, "p_user_id") ?? "";
      const blocked = booleanArg(args, "p_blocked");
      const result = await client.query(
        'UPDATE "user" SET withdrawal_blocked = $2 WHERE id = $1 RETURNING id',
        [userId, blocked],
      );
      if (!result.rowCount) throw new RpcError("user_not_found", 404, "P0002");
      await recordAdminAction(
        client,
        actor.id,
        userId,
        blocked ? "user_withdrawal_blocked" : "user_withdrawal_unblocked",
      );
      return true;
    }),
  admin_set_require_referral: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const userId = stringArg(args, "p_user_id") ?? "";
      const required = booleanArg(args, "p_required");
      const result = await client.query(
        'UPDATE "user" SET require_referral_for_withdrawal = $2 WHERE id = $1 RETURNING id',
        [userId, required],
      );
      if (!result.rowCount) throw new RpcError("user_not_found", 404, "P0002");
      await recordAdminAction(
        client,
        actor.id,
        userId,
        required ? "user_require_referral_enabled" : "user_require_referral_disabled",
      );
      return true;
    }),
  admin_change_own_password: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const currentPassword = stringArg(args, "p_current_password") ?? "";
      const newPassword = stringArg(args, "p_new_password") ?? "";
      if (newPassword.length < 8 || newPassword.length > 128) {
        throw new RpcError("invalid_password", 400, "22023");
      }
      const stored = await client.query<{ password_hash: string }>(
        "SELECT password_hash FROM auth_accounts WHERE id = $1 FOR UPDATE",
        [actor.id],
      );
      if (
        !stored.rows[0] ||
        !(await verifyPassword(currentPassword, stored.rows[0].password_hash))
      ) {
        throw new RpcError("invalid_current_password", 403, "42501");
      }
      await client.query(
        "UPDATE auth_accounts SET password_hash = $2, updated_at = now() WHERE id = $1",
        [actor.id, await hashPassword(newPassword)],
      );
      await client.query(
        `UPDATE auth_sessions SET revoked_at = now()
         WHERE account_id = $1 AND id <> $2 AND revoked_at IS NULL`,
        [actor.id, actor.sessionId],
      );
      await recordAdminAction(client, actor.id, actor.id, "admin_own_password_changed");
      return true;
    }),
  admin_promoter_team: async (args, user) =>
    inTransaction(async (client) => {
      await requireAdmin(client, user, true);
      const promoterId = stringArg(args, "p_promoter_id") ?? "";
      const search = stringArg(args, "p_search", false)?.trim() || null;
      const promoter = await client.query<{
        id: string;
        role: string;
        account_phone: string | null;
        code_invitation: string | null;
        benef_lv1: number;
        benef_lv2: number;
        benef_lv3: number;
        total_commissions: number;
      }>(
        `SELECT u.id, u.role, a.phone AS account_phone, u.code_invitation,
          coalesce(u.benef_lv1, 0)::double precision AS benef_lv1,
          coalesce(u.benef_lv2, 0)::double precision AS benef_lv2,
          coalesce(u.benef_lv3, 0)::double precision AS benef_lv3,
          coalesce(u."TT_benefice", 0)::double precision AS total_commissions
         FROM "user" u
         LEFT JOIN auth_accounts a ON a.id = u.id
         WHERE u.id = $1`,
        [promoterId],
      );
      if (!promoter.rows[0]) throw new RpcError("user_not_found", 404, "P0002");

      const members = await client.query(
        `SELECT p.niveau, u.id, a.phone AS account_phone, u.pays,
          coalesce(nullif(u.telephone, ''), nullif(u.whatsapp, ''), a.phone) AS telephone,
          u.code_invitation, u.code_parrain, u.role, u.has_purchased_product,
          coalesce(u.solde, 0)::double precision AS solde,
          coalesce(u.tt_recharge, 0)::double precision AS tt_recharge,
          coalesce(u.valeur_produits, 0)::double precision AS valeur_produits,
          coalesce(u.tt_machine, 0)::double precision AS tt_machine,
          (SELECT count(*)::int FROM produit_user pu WHERE pu.id = u.id) AS products_count,
          coalesce(
            (SELECT json_agg(
              json_build_object(
                'nom', pu.nom,
                'montant', pu.montant,
                'revenu', pu.revenu,
                'temps', pu.temps
              ) ORDER BY pu.created_at DESC
            ) FROM produit_user pu WHERE pu.id = u.id),
            '[]'::json
          ) AS active_products,
          u.created_at
         FROM parrainage p
         JOIN "user" u ON u.id = p.filleul_id
         LEFT JOIN auth_accounts a ON a.id = u.id
         WHERE p.parrain_id = $1
           AND p.niveau IN (1, 2, 3)
           AND ($2::text IS NULL
             OR u.id::text ILIKE '%' || $2 || '%'
             OR coalesce(a.phone, '') ILIKE '%' || $2 || '%'
             OR coalesce(u.telephone, '') ILIKE '%' || $2 || '%'
             OR coalesce(u.code_invitation, '') ILIKE '%' || $2 || '%')
         ORDER BY p.niveau ASC, u.created_at DESC
         LIMIT 500`,
        [promoterId, search],
      );

      const summary = await client.query(
        `SELECT
          (count(*) FILTER (WHERE p.niveau = 1))::int AS team_lv1_count,
          (count(*) FILTER (WHERE p.niveau = 2))::int AS team_lv2_count,
          (count(*) FILTER (WHERE p.niveau = 3))::int AS team_lv3_count,
          (count(*) FILTER (WHERE u.has_purchased_product IS TRUE OR coalesce(u.valeur_produits, 0) > 0))::int AS investors_count,
          coalesce(sum(u.tt_recharge), 0)::double precision AS team_total_deposits,
          coalesce(sum(u.valeur_produits), 0)::double precision AS team_total_investment,
          coalesce(sum(u.valeur_produits) FILTER (WHERE p.niveau = 1), 0)::double precision AS team_lv1_investment,
          coalesce(sum(u.valeur_produits) FILTER (WHERE p.niveau = 2), 0)::double precision AS team_lv2_investment,
          coalesce(sum(u.valeur_produits) FILTER (WHERE p.niveau = 3), 0)::double precision AS team_lv3_investment
         FROM parrainage p
         JOIN "user" u ON u.id = p.filleul_id
         WHERE p.parrain_id = $1 AND p.niveau IN (1, 2, 3)`,
        [promoterId],
      );

      return {
        promoter: promoter.rows[0],
        summary: summary.rows[0] ?? {
          team_lv1_count: 0,
          team_lv2_count: 0,
          team_lv3_count: 0,
          investors_count: 0,
          team_total_deposits: 0,
          team_total_investment: 0,
          team_lv1_investment: 0,
          team_lv2_investment: 0,
          team_lv3_investment: 0,
        },
        members: members.rows,
      };
    }),
  admin_bulk_credit_accounts: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const rawPhones = args.p_phones;
      if (!Array.isArray(rawPhones) || rawPhones.length === 0 || rawPhones.length > 200) {
        throw new RpcError("invalid_phone_list", 400, "22023");
      }
      const phones = Array.from(
        new Set(
          rawPhones
            .map((entry) => String(entry ?? "").replace(/\D/g, "").trim())
            .filter((entry) => entry.length >= 6 && entry.length <= 15),
        ),
      );
      if (!phones.length) {
        throw new RpcError("invalid_phone_list", 400, "22023");
      }
      const creditAmount = numberArg(args, "p_amount", false) ?? 0;
      if (
        !Number.isFinite(creditAmount) ||
        creditAmount < 0 ||
        creditAmount > 1_000_000_000
      ) {
        throw new RpcError("invalid_bulk_amount", 400, "22023");
      }
      const reason = stringArg(args, "p_reason")?.trim() ?? "";
      if (!reason || reason.length > 300) {
        throw new RpcError("invalid_reason", 400, "22023");
      }
      const roleChoice = stringArg(args, "p_role", false)?.trim() || "keep";
      if (!["keep", "user", "promoter"].includes(roleChoice)) {
        throw new RpcError("invalid_bulk_role", 400, "22023");
      }
      const productIdValue = numberArg(args, "p_product_id", false);
      const productId =
        productIdValue === null ? null : positiveInteger(args, "p_product_id");

      let productRow: {
        id: number;
        nom_produits: string;
        image: string | null;
        montant: number;
        revenus: number;
        periode: string | null;
        temps: number;
        taux: string | null;
      } | null = null;
      if (productId !== null) {
        const product = await client.query<{
          id: number;
          nom_produits: string;
          image: string | null;
          montant: number;
          revenus: number;
          periode: string | null;
          temps: number;
          taux: string | null;
        }>(
          `SELECT * FROM "Produits" WHERE id = $1 AND disponibilite IS TRUE
           AND coalesce(montant,0) > 0 AND coalesce(temps,0) > 0 AND revenus IS NOT NULL
           FOR SHARE`,
          [productId],
        );
        if (!product.rows[0]) {
          throw new RpcError("product_unavailable", 404, "P0002");
        }
        productRow = product.rows[0];
      }

      if (creditAmount === 0 && roleChoice === "keep" && !productRow) {
        throw new RpcError("no_bulk_action_selected", 400, "22023");
      }

      const matched = await client.query<{
        id: string;
        phone: string;
        role: string;
        solde: number;
      }>(
        `SELECT a.id, a.phone, u.role, coalesce(u.solde, 0)::double precision AS solde
         FROM auth_accounts a
         JOIN "user" u ON u.id = a.id
         WHERE a.phone = ANY($1::text[])
         FOR UPDATE OF u`,
        [phones],
      );
      const byPhone = new Map(matched.rows.map((r) => [r.phone, r]));
      const missing = phones.filter((phone) => !byPhone.has(phone));
      if (missing.length > 0) {
        throw new RpcError(`users_not_found:${missing.join(",")}`, 404, "P0002");
      }

      let signupBonusReclaimedCount = 0;
      let signupBonusReclaimedTotal = 0;

      for (const account of matched.rows) {
        const effectiveRole =
          roleChoice !== "keep" && account.role !== "admin"
            ? roleChoice
            : account.role;

        let reclaimedBonus = 0;
        if (effectiveRole === "promoter") {
          const bonusCheck = await client.query<{
            received: number;
            already_reclaimed: boolean;
          }>(
            `SELECT
               coalesce(sum(montant) FILTER (WHERE type_bonus = 'signup_bonus'), 0)::double precision AS received,
               bool_or(type_bonus = 'signup_bonus_reclaimed') AS already_reclaimed
             FROM bonus_user
             WHERE id = $1`,
            [account.id],
          );
          const received = Number(bonusCheck.rows[0]?.received ?? 0);
          const alreadyReclaimed = bonusCheck.rows[0]?.already_reclaimed === true;
          if (received > 0 && !alreadyReclaimed) {
            const currentSolde = Math.max(0, Number(account.solde ?? 0));
            const deduct = Math.min(currentSolde, received);
            if (deduct > 0) {
              const afterDeduct = await applyBalanceDelta(
                client,
                account.id,
                -deduct,
              );
              if (afterDeduct === null) {
                throw new RpcError("balance_update_failed", 400, "22023");
              }
              reclaimedBonus = deduct;
              signupBonusReclaimedCount += 1;
              signupBonusReclaimedTotal += deduct;
            }
            await client.query(
              `INSERT INTO bonus_user (id, type_bonus, montant)
               VALUES ($1, 'signup_bonus_reclaimed', $2)`,
              [account.id, deduct],
            );
          }
        }

        if (creditAmount > 0) {
          const nextBalance = await applyBalanceDelta(
            client,
            account.id,
            creditAmount,
          );
          if (nextBalance === null) {
            throw new RpcError("balance_update_failed", 400, "22023");
          }
        }
        if (roleChoice !== "keep" && account.role !== "admin") {
          await client.query('UPDATE "user" SET role = $2 WHERE id = $1', [
            account.id,
            roleChoice,
          ]);
        }
        if (productRow) {
          await client.query(
            `INSERT INTO produit_user
              (id, produit_id, nom, image, montant, revenu, periode, temps, taux,
               collecte, expires_at, request_id, request_version)
             VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,false,now() + interval '24 hours',$10,2)`,
            [
              account.id,
              productRow.id,
              productRow.nom_produits,
              productRow.image,
              productRow.montant,
              productRow.revenus,
              productRow.periode,
              productRow.temps,
              productRow.taux,
              randomUUID(),
            ],
          );
          await client.query(
            'UPDATE "user" SET tt_machine = coalesce(tt_machine,0) + $2 WHERE id = $1',
            [account.id, productRow.montant],
          );
        }
        await recordAdminAction(client, actor.id, account.id, "bulk_account_credit", {
          amount: creditAmount,
          reason,
          role: roleChoice,
          product_id: productRow?.id ?? null,
          signup_bonus_reclaimed: reclaimedBonus,
        });
      }

      return {
        processed_count: matched.rows.length,
        total_credited: creditAmount * matched.rows.length,
        signup_bonus_reclaimed_count: signupBonusReclaimedCount,
        signup_bonus_reclaimed_total: signupBonusReclaimedTotal,
      };
    }),
  admin_set_user_banned: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const userId = stringArg(args, "p_user_id") ?? "";
      const banned = booleanArg(args, "p_banned");
      if (banned && userId === actor.id) {
        throw new RpcError("cannot_ban_own_account", 403, "42501");
      }
      const result = await client.query(
        'UPDATE "user" SET is_banned = $2 WHERE id = $1 RETURNING id',
        [userId, banned],
      );
      if (!result.rowCount) throw new RpcError("user_not_found", 404, "P0002");
      let blockedIpCount = 0;
      if (banned) {
        const blocked = await client.query(
          `INSERT INTO auth_ip_blocks (user_id, ip_address)
           SELECT user_id, ip_address FROM auth_account_ips
           WHERE user_id = $1
           ON CONFLICT (user_id, ip_address) DO NOTHING`,
          [userId],
        );
        blockedIpCount = blocked.rowCount ?? 0;
        await client.query(
          `UPDATE auth_sessions SET revoked_at = now()
           WHERE account_id = $1 AND revoked_at IS NULL`,
          [userId],
        );
      } else {
        await client.query("DELETE FROM auth_ip_blocks WHERE user_id = $1", [userId]);
      }
      await recordAdminAction(
        client,
        actor.id,
        userId,
        banned ? "user_banned" : "user_unbanned",
        { blocked_ip_count: blockedIpCount },
      );
      return true;
    }),
  admin_set_user_password: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const userId = stringArg(args, "p_user_id") ?? "";
      const password = stringArg(args, "p_password") ?? "";
      if (password.length < 8 || password.length > 128) {
        throw new RpcError("invalid_password", 400, "22023");
      }
      const result = await client.query(
        `UPDATE auth_accounts SET password_hash = $2, updated_at = now()
         WHERE id = $1 RETURNING id`,
        [userId, await hashPassword(password)],
      );
      if (!result.rowCount) throw new RpcError("user_not_found", 404, "P0002");
      await client.query("DELETE FROM auth_sessions WHERE account_id = $1", [userId]);
      await recordAdminAction(client, actor.id, userId, "password_changed_by_admin");
      return true;
    }),
  admin_set_withdrawals_enabled: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const enabled = booleanArg(args, "p_enabled");
      await client.query(
        `INSERT INTO withdrawal_settings (id, enabled, updated_by, updated_at)
         VALUES (true, $1, $2, now())
         ON CONFLICT (id) DO UPDATE
         SET enabled = EXCLUDED.enabled, updated_by = EXCLUDED.updated_by, updated_at = now()`,
        [enabled, actor.id],
      );
      await recordAdminAction(client, actor.id, null, "withdrawals_setting_changed", {
        enabled,
      });
      return true;
    }),
  admin_update_platform_financial_settings: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const minDeposit = integerBetween(args, "p_min_deposit_amount", 1, 1_000_000_000);
      const minWithdrawal = integerBetween(
        args,
        "p_min_withdrawal_amount",
        1,
        1_000_000_000,
      );
      const withdrawalFee = integerBetween(
        args,
        "p_withdrawal_fee_percent",
        0,
        100,
      );
      const referralLevel1 = integerBetween(
        args,
        "p_referral_level_1_percent",
        0,
        100,
      );
      const referralLevel2 = integerBetween(
        args,
        "p_referral_level_2_percent",
        0,
        100,
      );
      const referralLevel3 = integerBetween(
        args,
        "p_referral_level_3_percent",
        0,
        100,
      );
      const maxWithdrawals = integerBetween(
        args,
        "p_max_withdrawals_per_day",
        1,
        100,
      );
      const daysMask = integerBetween(args, "p_withdrawal_days_mask", 1, 127);
      const startTime = stringArg(args, "p_withdrawal_start_time") ?? "";
      const endTime = stringArg(args, "p_withdrawal_end_time") ?? "";
      const timezone = stringArg(args, "p_withdrawal_timezone") ?? "";
      const processingHours = integerBetween(
        args,
        "p_withdrawal_processing_hours",
        1,
        720,
      );
      if (
        !validTime(startTime) ||
        !validTime(endTime) ||
        startTime >= endTime
      ) {
        throw new RpcError("invalid_withdrawal_hours", 400, "22023");
      }
      if (!validTimeZone(timezone)) {
        throw new RpcError("invalid_withdrawal_timezone", 400, "22023");
      }
      const signupBonus =
        args.p_signup_bonus_amount !== undefined &&
        args.p_signup_bonus_amount !== null
          ? integerBetween(args, "p_signup_bonus_amount", 0, 1_000_000_000)
          : 800;

      await client.query(
        `INSERT INTO platform_settings (
           id, min_deposit_amount, min_withdrawal_amount,
           withdrawal_fee_percent, signup_bonus_amount,
           referral_level_1_percent,
           referral_level_2_percent, referral_level_3_percent,
           max_withdrawals_per_day, withdrawal_days_mask,
           withdrawal_start_time, withdrawal_end_time, withdrawal_timezone,
           withdrawal_processing_hours, updated_by, updated_at
         ) VALUES (
           true, $1, $2, $3, $14, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, now()
         )
         ON CONFLICT (id) DO UPDATE SET
           min_deposit_amount = EXCLUDED.min_deposit_amount,
           min_withdrawal_amount = EXCLUDED.min_withdrawal_amount,
           withdrawal_fee_percent = EXCLUDED.withdrawal_fee_percent,
           signup_bonus_amount = EXCLUDED.signup_bonus_amount,
           referral_level_1_percent = EXCLUDED.referral_level_1_percent,
           referral_level_2_percent = EXCLUDED.referral_level_2_percent,
           referral_level_3_percent = EXCLUDED.referral_level_3_percent,
           max_withdrawals_per_day = EXCLUDED.max_withdrawals_per_day,
           withdrawal_days_mask = EXCLUDED.withdrawal_days_mask,
           withdrawal_start_time = EXCLUDED.withdrawal_start_time,
           withdrawal_end_time = EXCLUDED.withdrawal_end_time,
           withdrawal_timezone = EXCLUDED.withdrawal_timezone,
           withdrawal_processing_hours = EXCLUDED.withdrawal_processing_hours,
           updated_by = EXCLUDED.updated_by,
           updated_at = now()`,
        [
          minDeposit,
          minWithdrawal,
          withdrawalFee,
          referralLevel1,
          referralLevel2,
          referralLevel3,
          maxWithdrawals,
          daysMask,
          startTime,
          endTime,
          timezone,
          processingHours,
          actor.id,
          signupBonus,
        ],
      );
      await recordAdminAction(
        client,
        actor.id,
        null,
        "platform_financial_settings_changed",
        {
          min_deposit_amount: minDeposit,
          min_withdrawal_amount: minWithdrawal,
          withdrawal_fee_percent: withdrawalFee,
          signup_bonus_amount: signupBonus,
          referral_level_1_percent: referralLevel1,
          referral_level_2_percent: referralLevel2,
          referral_level_3_percent: referralLevel3,
          max_withdrawals_per_day: maxWithdrawals,
          withdrawal_days_mask: daysMask,
          withdrawal_start_time: startTime,
          withdrawal_end_time: endTime,
          withdrawal_timezone: timezone,
          withdrawal_processing_hours: processingHours,
        },
      );
      return getPlatformSettings(client);
    }),
  admin_search_recharges: async (args, user) =>
    inTransaction(async (client) => {
      await requireAdmin(client, user, true);
      const status = stringArg(args, "p_status") ?? "";
      const search = stringArg(args, "p_search", false)?.trim() || null;
      const result = await client.query(
        `SELECT r.num,
          coalesce(r.site_reference, 'DEP-' || lpad(r.num::text, 6, '0')) AS site_reference,
          r.created_at, r.id, u.email, u.pays, u.role AS user_role,
          a.phone AS account_phone,
          coalesce(nullif(u.telephone, ''), nullif(u.whatsapp, ''), a.phone) AS user_telephone,
          u.code_invitation, u.code_parrain,
          r.montant, r.numero_compte, r.reseau, r.traitement, r.termine, r.rejete,
          r.ppay_country_iso, r.ppay_merchant_order_no, r.ppay_provider_order_id,
          r.ppay_state, r.ppay_pay_data_type, r.ppay_pay_data,
          r.ppay_channel_order_no, r.ppay_error_message, r.ppay_submitted_at,
          r.ppay_checked_at
         FROM recharge r
         LEFT JOIN "user" u ON u.id = r.id
         LEFT JOIN auth_accounts a ON a.id = r.id
         WHERE CASE $1
           WHEN 'pending' THEN r.termine IS NOT TRUE AND r.rejete IS NOT TRUE
           WHEN 'approved' THEN r.termine IS TRUE
           WHEN 'rejected' THEN r.rejete IS TRUE
           WHEN 'all' THEN true
           ELSE false END
         AND ($2::text IS NULL OR r.id::text ILIKE '%' || $2 || '%'
           OR coalesce(a.phone, '') ILIKE '%' || $2 || '%'
           OR coalesce(u.telephone, '') ILIKE '%' || $2 || '%'
           OR coalesce(u.whatsapp, '') ILIKE '%' || $2 || '%'
           OR coalesce(u.email, '') ILIKE '%' || $2 || '%'
           OR coalesce(u.code_invitation, '') ILIKE '%' || $2 || '%'
           OR coalesce(u.code_parrain, '') ILIKE '%' || $2 || '%'
           OR coalesce(r.numero_compte, '') ILIKE '%' || $2 || '%'
           OR coalesce(r.ppay_merchant_order_no, '') ILIKE '%' || $2 || '%'
           OR coalesce(r.ppay_provider_order_id, '') ILIKE '%' || $2 || '%'
           OR coalesce(r.site_reference, 'DEP-' || lpad(r.num::text, 6, '0')) ILIKE '%' || $2 || '%')
         ORDER BY r.created_at DESC, r.num DESC LIMIT 250`,
        [status, search],
      );
      return result.rows;
    }),
  admin_decide_recharge: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const num = positiveInteger(args, "p_num");
      const approve = booleanArg(args, "p_approve");
      const request = await client.query<{
        id: string; montant: number; termine: boolean; rejete: boolean;
        ppay_merchant_order_no: string | null; ppay_state: number | null;
      }>(
        `SELECT id, montant, termine, rejete, ppay_merchant_order_no, ppay_state
         FROM recharge WHERE num = $1 FOR UPDATE`,
        [num],
      );
      const row = request.rows[0];
      if (!row) throw new RpcError("recharge_not_found", 404, "P0002");
      if (row.termine || row.rejete) throw new RpcError("recharge_already_reviewed", 409, "P0001");
      await client.query(
        `UPDATE recharge SET traitement = false, termine = $2, rejete = $3,
         admin_reviewed_by = $4, admin_reviewed_at = now() WHERE num = $1`,
        [num, approve, !approve, actor.id],
      );
      if (approve) {
        await applyBalanceDelta(client, row.id, Number(row.montant));
        await client.query(
          `UPDATE "user" SET tt_recharge = coalesce(tt_recharge,0) + $1
           WHERE id = $2`,
          [row.montant, row.id],
        );
      }
      await recordAdminAction(client, actor.id, row.id, approve ? "recharge_approved" : "recharge_rejected", { num });
      return true;
    }),
  admin_set_provider_reference: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const kind = (stringArg(args, "p_kind") ?? "").trim().toLowerCase();
      if (kind !== "deposit" && kind !== "withdrawal") {
        throw new RpcError("invalid_transaction_kind", 400, "22023");
      }
      const num = positiveInteger(args, "p_num");
      const rawRef = (stringArg(args, "p_provider_reference", false) ?? "").trim();
      if (rawRef.length > 120) {
        throw new RpcError("provider_reference_too_long", 400, "22023");
      }
      const providerRef = rawRef.length > 0 ? rawRef : null;
      const table = kind === "deposit" ? "recharge" : "retrait";
      const updated = await client.query<{ id: string }>(
        `UPDATE ${table}
         SET ppay_provider_order_id = $2
         WHERE num = $1
         RETURNING id`,
        [num, providerRef],
      );
      const row = updated.rows[0];
      if (!row) {
        throw new RpcError(
          kind === "deposit" ? "recharge_not_found" : "withdrawal_not_found",
          404,
          "P0002",
        );
      }
      await recordAdminAction(
        client,
        actor.id,
        row.id,
        kind === "deposit"
          ? "recharge_provider_ref_updated"
          : "withdrawal_provider_ref_updated",
        { num, provider_reference: providerRef },
      );
      return { num, provider_reference: providerRef };
    }),
  admin_search_withdrawals: async (args, user) =>
    inTransaction(async (client) => {
      await requireAdmin(client, user, true);
      const status = stringArg(args, "p_status") ?? "";
      const search = stringArg(args, "p_search", false)?.trim() || null;
      const result = await client.query(
        `SELECT r.num,
          coalesce(r.site_reference, 'RET-' || lpad(r.num::text, 6, '0')) AS site_reference,
          r.created_at, r.id, u.email, u.pays, u.role AS user_role,
          a.phone AS account_phone,
          coalesce(nullif(u.telephone, ''), nullif(u.whatsapp, ''), a.phone) AS user_telephone,
          u.code_invitation, u.code_parrain,
          r.montant, r.methode, r.adresse, r.traitement, r.termine, r.rejete,
          r.frais, r.montant_net, r.solde_reserve, r.ppay_country_iso, r.ppay_merchant_order_no,
          r.ppay_provider_order_id, r.ppay_state, r.ppay_channel_order_no,
          r.ppay_voucher, r.ppay_error_message, r.ppay_submitted_at,
          r.ppay_checked_at
         FROM retrait r
         LEFT JOIN "user" u ON u.id = r.id
         LEFT JOIN auth_accounts a ON a.id = r.id
         WHERE CASE $1
           WHEN 'pending' THEN r.termine IS NOT TRUE AND r.rejete IS NOT TRUE
           WHEN 'approved' THEN r.termine IS TRUE
           WHEN 'rejected' THEN r.rejete IS TRUE
           WHEN 'all' THEN true
           ELSE false END
         AND ($2::text IS NULL OR r.id::text ILIKE '%' || $2 || '%'
           OR coalesce(a.phone, '') ILIKE '%' || $2 || '%'
           OR coalesce(u.telephone, '') ILIKE '%' || $2 || '%'
           OR coalesce(u.whatsapp, '') ILIKE '%' || $2 || '%'
           OR coalesce(u.email, '') ILIKE '%' || $2 || '%'
           OR coalesce(u.code_invitation, '') ILIKE '%' || $2 || '%'
           OR coalesce(u.code_parrain, '') ILIKE '%' || $2 || '%'
           OR coalesce(r.adresse, '') ILIKE '%' || $2 || '%'
           OR coalesce(r.ppay_merchant_order_no, '') ILIKE '%' || $2 || '%'
           OR coalesce(r.ppay_provider_order_id, '') ILIKE '%' || $2 || '%'
           OR coalesce(r.site_reference, 'RET-' || lpad(r.num::text, 6, '0')) ILIKE '%' || $2 || '%')
         ORDER BY r.created_at DESC, r.num DESC LIMIT 250`,
        [status, search],
      );
      return result.rows;
    }),
  admin_decide_withdrawal: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const num = positiveInteger(args, "p_num");
      const action = stringArg(args, "p_action") ?? "";
      if (!["paid", "reject"].includes(action)) {
        throw new RpcError("invalid_withdrawal_action", 400, "22023");
      }
      const request = await client.query<{
        id: string; montant: number; termine: boolean; rejete: boolean;
        solde_reserve: boolean;
        ppay_merchant_order_no: string | null; ppay_state: number | null;
      }>(
        `SELECT id, montant, termine, rejete, solde_reserve,
           ppay_merchant_order_no, ppay_state
         FROM retrait WHERE num = $1 FOR UPDATE`,
        [num],
      );
      const row = request.rows[0];
      if (!row) throw new RpcError("withdrawal_not_found", 404, "P0002");
      if (row.termine || row.rejete) throw new RpcError("withdrawal_already_reviewed", 409, "P0001");
      if (row.ppay_merchant_order_no && action === "paid" && row.ppay_state !== 2) {
        throw new RpcError("ppay_payout_not_confirmed", 409, "P0001");
      }
      if (
        row.ppay_merchant_order_no &&
        action === "reject" &&
        (row.ppay_state === null ||
          row.ppay_state === 0 ||
          row.ppay_state === 1 ||
          row.ppay_state === 2 ||
          row.ppay_state === 7)
      ) {
        throw new RpcError("ppay_payout_still_pending", 409, "P0001");
      }
      await client.query(
        `UPDATE retrait SET traitement = false, termine = $2, rejete = $3,
         solde_reserve = false, admin_reviewed_by = $4, admin_reviewed_at = now()
         WHERE num = $1`,
        [num, action === "paid", action === "reject", actor.id],
      );
      if (action === "reject" && row.solde_reserve) {
        await applyBalanceDelta(client, row.id, Number(row.montant));
      }
      if (action === "paid") {
        await client.query(
          'UPDATE "user" SET tt_retrait = coalesce(tt_retrait,0) + $2 WHERE id = $1',
          [row.id, row.montant],
        );
      }
      await recordAdminAction(client, actor.id, row.id, action === "paid" ? "withdrawal_paid" : "withdrawal_rejected", { num });
      return true;
    }),
  admin_list_countries: async (_args, user) =>
    inTransaction(async (client) => {
      await requireAdmin(client, user, true);
      const result = await client.query(
        `SELECT country.id, country.nom, country.indicatif, country.code_iso,
           country.devise, country.symbole_devise, country.disponibilite,
           count(method.id)::integer AS operator_count,
           count(method.id) FILTER (WHERE method.diponibilite IS TRUE)::integer
             AS active_operator_count
         FROM pays AS country
         LEFT JOIN methode_retrait AS method ON method.pays_id = country.id
         GROUP BY country.id
         ORDER BY country.nom`,
      );
      return result.rows;
    }),
  admin_list_country_operators: async (args, user) =>
    inTransaction(async (client) => {
      await requireAdmin(client, user, true);
      const countryId = positiveInteger(args, "p_country_id");
      const result = await client.query(
        `SELECT id, pays_id, reseau, logo, lien_paiement, numero_depot,
           diponibilite, created_at
         FROM methode_retrait WHERE pays_id = $1
         ORDER BY reseau`,
        [countryId],
      );
      return result.rows;
    }),
  admin_save_country: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const countryId = numberArg(args, "p_country_id", false);
      if (
        countryId !== null &&
        (!Number.isInteger(countryId) || countryId <= 0)
      ) {
        throw new RpcError("invalid_country_id", 400, "22023");
      }
      const name = stringArg(args, "p_name")?.trim() ?? "";
      const callingCode = stringArg(args, "p_calling_code")?.trim() ?? "";
      const isoCode = stringArg(args, "p_iso_code")?.trim().toUpperCase() ?? "";
      const currencyCode =
        stringArg(args, "p_currency_code")?.trim().toUpperCase() ?? "";
      const currencySymbol =
        stringArg(args, "p_currency_symbol")?.trim() ?? "";
      const enabled = booleanArg(args, "p_enabled", false) ?? true;
      if (
        !name ||
        name.length > 100 ||
        !/^\+?[0-9]{1,4}$/.test(callingCode) ||
        !/^[A-Z]{2}$/.test(isoCode) ||
        !/^[A-Z]{3}$/.test(currencyCode) ||
        !currencySymbol ||
        currencySymbol.length > 16
      ) {
        throw new RpcError("invalid_country_settings", 400, "22023");
      }
      const normalizedCallingCode = callingCode.startsWith("+")
        ? callingCode
        : `+${callingCode}`;
      const duplicate = await client.query(
        `SELECT 1 FROM pays WHERE upper(code_iso) = $1
         AND ($2::integer IS NULL OR id <> $2) LIMIT 1`,
        [isoCode, countryId],
      );
      if (duplicate.rowCount) {
        throw new RpcError("country_iso_code_already_exists", 409, "23505");
      }
      if (countryId !== null && !enabled) {
        const current = await client.query<{ disponibilite: boolean }>(
          "SELECT disponibilite FROM pays WHERE id = $1 FOR UPDATE",
          [countryId],
        );
        if (!current.rowCount) {
          throw new RpcError("country_not_found", 404, "P0002");
        }
        if (current.rows[0].disponibilite) {
          const active = await client.query<{ count: string }>(
            "SELECT count(*)::text AS count FROM pays WHERE disponibilite IS TRUE",
          );
          if (Number(active.rows[0]?.count ?? 0) <= 1) {
            throw new RpcError("last_active_country_required", 400, "P0001");
          }
        }
      }
      let saved: { id: number } | undefined;
      if (countryId !== null) {
        const result = await client.query<{ id: number }>(
          `UPDATE pays SET nom = $2, indicatif = $3, code_iso = $4,
             devise = $5, symbole_devise = $6, disponibilite = $7
           WHERE id = $1 RETURNING id`,
          [
            countryId,
            name,
            normalizedCallingCode,
            isoCode,
            currencyCode,
            currencySymbol,
            enabled,
          ],
        );
        saved = result.rows[0];
      } else {
        const result = await client.query<{ id: number }>(
          `INSERT INTO pays
             (nom, indicatif, code_iso, devise, symbole_devise, disponibilite)
           VALUES ($1,$2,$3,$4,$5,$6) RETURNING id`,
          [
            name,
            normalizedCallingCode,
            isoCode,
            currencyCode,
            currencySymbol,
            enabled,
          ],
        );
        saved = result.rows[0];
      }
      if (!saved) throw new RpcError("country_not_found", 404, "P0002");
      await recordAdminAction(client, actor.id, null, "country_saved", {
        country_id: saved.id,
        name,
        iso_code: isoCode,
        enabled,
      });
      return saved.id;
    }),
  admin_set_country_enabled: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const countryId = positiveInteger(args, "p_country_id");
      const enabled = booleanArg(args, "p_enabled");
      if (!enabled) {
        const active = await client.query<{ count: string }>(
          "SELECT count(*)::text AS count FROM pays WHERE disponibilite IS TRUE",
        );
        if (Number(active.rows[0]?.count ?? 0) <= 1) {
          throw new RpcError("last_active_country_required", 400, "P0001");
        }
      }
      const result = await client.query(
        "UPDATE pays SET disponibilite = $2 WHERE id = $1 RETURNING id",
        [countryId, enabled],
      );
      if (!result.rowCount) throw new RpcError("country_not_found", 404, "P0002");
      await recordAdminAction(client, actor.id, null, "country_availability_changed", {
        country_id: countryId,
        enabled,
      });
      return true;
    }),
  admin_save_country_operator: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const operatorId = numberArg(args, "p_operator_id", false);
      if (
        operatorId !== null &&
        (!Number.isInteger(operatorId) || operatorId <= 0)
      ) {
        throw new RpcError("invalid_operator_id", 400, "22023");
      }
      const countryId = positiveInteger(args, "p_country_id");
      const name = stringArg(args, "p_name")?.trim() ?? "";
      const logo = stringArg(args, "p_logo", false)?.trim() || null;
      const paymentLink =
        stringArg(args, "p_payment_link", false)?.trim() || null;
      const depositNumber =
        stringArg(args, "p_deposit_number", false)?.trim() || null;
      const enabled = booleanArg(args, "p_enabled", false) ?? true;
      const country = await client.query(
        "SELECT 1 FROM pays WHERE id = $1",
        [countryId],
      );
      if (!country.rowCount) throw new RpcError("country_not_found", 404, "P0002");
      if (
        name.length < 2 ||
        name.length > 80 ||
        (logo !== null && (!validHttpUrl(logo) || logo.length > 500)) ||
        (paymentLink !== null &&
          (!validHttpUrl(paymentLink) || paymentLink.length > 500)) ||
        (depositNumber !== null && depositNumber.length > 80)
      ) {
        throw new RpcError("invalid_operator_settings", 400, "22023");
      }
      const duplicate = await client.query(
        `SELECT 1 FROM methode_retrait
         WHERE pays_id = $1 AND lower(reseau) = lower($2)
           AND ($3::integer IS NULL OR id <> $3)
         LIMIT 1`,
        [countryId, name, operatorId],
      );
      if (duplicate.rowCount) {
        throw new RpcError("operator_already_exists_for_country", 409, "23505");
      }
      let saved: { id: number } | undefined;
      if (operatorId !== null) {
        const result = await client.query<{ id: number }>(
          `UPDATE methode_retrait SET pays_id = $2, reseau = $3, logo = $4,
             lien_paiement = $5, numero_depot = $6, diponibilite = $7
           WHERE id = $1 RETURNING id`,
          [
            operatorId,
            countryId,
            name,
            logo,
            paymentLink,
            depositNumber,
            enabled,
          ],
        );
        saved = result.rows[0];
      } else {
        const result = await client.query<{ id: number }>(
          `INSERT INTO methode_retrait
             (pays_id, reseau, logo, lien_paiement, numero_depot, diponibilite)
           VALUES ($1,$2,$3,$4,$5,$6) RETURNING id`,
          [countryId, name, logo, paymentLink, depositNumber, enabled],
        );
        saved = result.rows[0];
      }
      if (!saved) throw new RpcError("operator_not_found", 404, "P0002");
      await recordAdminAction(client, actor.id, null, "country_operator_saved", {
        operator_id: saved.id,
        country_id: countryId,
        name,
        enabled,
      });
      return saved.id;
    }),
  admin_set_country_operator_enabled: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const operatorId = positiveInteger(args, "p_operator_id");
      const enabled = booleanArg(args, "p_enabled");
      const result = await client.query(
        "UPDATE methode_retrait SET diponibilite = $2 WHERE id = $1 RETURNING pays_id",
        [operatorId, enabled],
      );
      if (!result.rowCount) throw new RpcError("operator_not_found", 404, "P0002");
      await recordAdminAction(
        client,
        actor.id,
        null,
        "country_operator_availability_changed",
        { operator_id: operatorId, country_id: result.rows[0].pays_id, enabled },
      );
      return true;
    }),
  admin_get_support_contact_settings: async (_args, user) => {
    await requireAdmin(pool, user, true);
    const result = await pool.query<{
      enabled: boolean;
      platform: string;
      url: string | null;
      group_enabled: boolean;
      group_platform: string;
      group_url: string | null;
    }>(
      `SELECT support_enabled AS enabled, support_platform AS platform,
              support_url AS url,
              group_enabled, group_platform, group_url
       FROM service ORDER BY id LIMIT 1`,
    );
    return (
      result.rows[0] ?? {
        enabled: false,
        platform: "telegram",
        url: null,
        group_enabled: false,
        group_platform: "telegram",
        group_url: null,
      }
    );
  },
  admin_update_support_contact: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const enabled = booleanArg(args, "p_enabled") ?? false;
      const platform =
        stringArg(args, "p_platform")?.trim().toLowerCase() ?? "";
      const url = stringArg(args, "p_url", false)?.trim() || null;
      const groupEnabled =
        args.p_group_enabled !== undefined
          ? booleanArg(args, "p_group_enabled")
          : false;
      const groupPlatform =
        stringArg(args, "p_group_platform", false)?.trim().toLowerCase() ||
        "telegram";
      const groupUrl = stringArg(args, "p_group_url", false)?.trim() || null;

      if (platform !== "telegram" && platform !== "whatsapp") {
        throw new RpcError("invalid_support_platform", 400, "22023");
      }
      if (groupPlatform !== "telegram" && groupPlatform !== "whatsapp") {
        throw new RpcError("invalid_group_platform", 400, "22023");
      }
      if (enabled && !url) {
        throw new RpcError("support_link_required", 400, "22023");
      }
      if (enabled && url && !isValidSupportContactUrl(platform, url)) {
        throw new RpcError("invalid_support_url", 400, "22023");
      }
      if (groupEnabled && !groupUrl) {
        throw new RpcError("group_link_required", 400, "22023");
      }
      if (
        groupEnabled &&
        groupUrl &&
        !isValidSupportContactUrl(groupPlatform, groupUrl)
      ) {
        throw new RpcError("invalid_group_url", 400, "22023");
      }

      await client.query(
        `SELECT pg_advisory_xact_lock(
           hashtext('coremine_support_contact_settings')::bigint
         )`,
      );
      const current = await client.query<{ id: number }>(
        "SELECT id FROM service ORDER BY id LIMIT 1 FOR UPDATE",
      );
      if (current.rows[0]) {
        await client.query(
          `UPDATE service
           SET support_enabled = $2, support_platform = $3, support_url = $4,
               group_enabled = $5, group_platform = $6, group_url = $7
           WHERE id = $1`,
          [
            current.rows[0].id,
            enabled,
            platform,
            url,
            groupEnabled,
            groupPlatform,
            groupUrl,
          ],
        );
      } else {
        await client.query(
          `INSERT INTO service
             (support_enabled, support_platform, support_url,
              group_enabled, group_platform, group_url)
           VALUES ($1, $2, $3, $4, $5, $6)`,
          [enabled, platform, url, groupEnabled, groupPlatform, groupUrl],
        );
      }

      await recordAdminAction(
        client,
        actor.id,
        null,
        "support_contact_settings_updated",
        {
          enabled,
          platform,
          group_enabled: groupEnabled,
          group_platform: groupPlatform,
        },
      );
      return {
        enabled,
        platform,
        url,
        group_enabled: groupEnabled,
        group_platform: groupPlatform,
        group_url: groupUrl,
      };
    }),
};
