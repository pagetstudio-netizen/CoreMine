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

export const adminRpcHandlers: Record<string, RpcHandler> = {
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
  admin_dashboard_stats: async (_args, user) =>
    inTransaction(async (client) => {
      await requireAdmin(client, user, true);
      const result = await client.query(
        `SELECT
          count(*) AS users_total,
          count(*) FILTER (WHERE role = 'user') AS users_regular,
          count(*) FILTER (WHERE role = 'promoter') AS users_promoter,
          count(*) FILTER (WHERE role = 'admin') AS users_admin,
          count(*) FILTER (WHERE is_banned IS TRUE) AS users_banned,
          coalesce(sum(solde),0) AS wallet_total,
          coalesce(sum(solde_bonus),0) AS wallet_bonus_total,
          coalesce(sum(CASE WHEN revenu_auj_jour = (now() AT TIME ZONE 'Africa/Lagos')::date
            THEN revenu_auj ELSE 0 END),0) AS revenue_today,
          coalesce(sum(tt_revenu),0) AS revenue_all_time,
          coalesce(sum(valeur_produits),0) AS product_value_total,
          (SELECT count(*) FROM recharge WHERE termine IS NOT TRUE AND rejete IS NOT TRUE) AS deposits_pending_count,
          (SELECT coalesce(sum(montant),0) FROM recharge WHERE termine IS NOT TRUE AND rejete IS NOT TRUE) AS deposits_pending_amount,
          (SELECT count(*) FROM recharge WHERE termine IS TRUE) AS deposits_approved_count,
          (SELECT coalesce(sum(montant),0) FROM recharge WHERE termine IS TRUE) AS deposits_approved_amount,
          (SELECT count(*) FROM recharge WHERE rejete IS TRUE) AS deposits_rejected_count,
          (SELECT count(*) FROM retrait WHERE termine IS NOT TRUE AND rejete IS NOT TRUE) AS withdrawals_pending_count,
          (SELECT coalesce(sum(montant),0) FROM retrait WHERE termine IS NOT TRUE AND rejete IS NOT TRUE) AS withdrawals_pending_amount,
          (SELECT count(*) FROM retrait WHERE termine IS TRUE) AS withdrawals_approved_count,
          (SELECT coalesce(sum(montant),0) FROM retrait WHERE termine IS TRUE) AS withdrawals_approved_amount,
          (SELECT count(*) FROM retrait WHERE rejete IS TRUE) AS withdrawals_rejected_count,
          (SELECT count(*) FROM produit_user) AS products_owned_count,
          (SELECT coalesce(sum(montant),0) FROM produit_user) AS products_owned_value,
          (SELECT count(*) FROM "user" WHERE bonus_claimed_on = (now() AT TIME ZONE 'Africa/Lagos')::date) AS daily_bonus_claims,
          (SELECT coalesce(sum(CASE greatest(1,least(7,profile.bonus_streak_day))
            WHEN 1 THEN 10 WHEN 2 THEN 20 WHEN 3 THEN 50 WHEN 4 THEN 80
            WHEN 5 THEN 150 WHEN 6 THEN 200 ELSE 500 END),0)
           FROM "user" profile
           WHERE profile.bonus_claimed_on = (now() AT TIME ZONE 'Africa/Lagos')::date) AS daily_bonus_paid
        FROM "user"`,
      );
      return result.rows[0];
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
        `SELECT id, email, role, is_banned, solde, revenu_auj, revenu_auj_jour,
          tt_recharge, tt_retrait, tt_revenu, valeur_produits, created_at
         FROM "user"
         WHERE ($1 = 'all' OR role = $1)
           AND ($2::text IS NULL OR email ILIKE '%' || $2 || '%' OR id::text ILIKE '%' || $2 || '%')
         ORDER BY created_at DESC NULLS LAST, id LIMIT 250`,
        [role, search],
      );
      return result.rows;
    }),
  admin_get_user_profile: async (args, user) =>
    inTransaction(async (client) => {
      await requireAdmin(client, user, true);
      const userId = stringArg(args, "p_user_id") ?? "";
      const result = await client.query(
        `SELECT id, email, role, is_banned, solde, solde_bonus, tt_recharge,
          tt_retrait, tt_revenu, tt_revenucumule, revenu_auj, revenu_auj_jour,
          revenu_hash, tt_machine, valeur_produits, revenu_minage, valeur_minage,
          code_invitation, code_parrain, parrain_id, pays, whatsapp, telephone,
          niveau_cm, created_at
         FROM "user" WHERE id = $1`,
        [userId],
      );
      if (!result.rows[0]) throw new RpcError("user_not_found", 404, "P0002");
      return result.rows[0];
    }),
  admin_change_user_role: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const userId = stringArg(args, "p_user_id") ?? "";
      const role = stringArg(args, "p_role") ?? "";
      if (!["user", "promoter", "admin"].includes(role)) {
        throw new RpcError("invalid_role_change", 400, "22023");
      }
      if (userId === actor.id && role !== actor.role) {
        throw new RpcError("cannot_change_own_admin_role", 403, "42501");
      }
      await client.query("SELECT id FROM \"user\" WHERE id = $1 FOR UPDATE", [userId]);
      const exists = await client.query('SELECT 1 FROM "user" WHERE id = $1', [userId]);
      if (!exists.rowCount) throw new RpcError("user_not_found", 404, "P0002");
      const adminCount = await client.query<{ count: string }>(
        "SELECT count(*)::text AS count FROM balance_admins",
      );
      const member = await client.query(
        "SELECT 1 FROM balance_admins WHERE user_id = $1",
        [userId],
      );
      if (role !== "admin" && member.rowCount && Number(adminCount.rows[0].count) <= 1) {
        throw new RpcError("cannot_remove_last_admin", 400, "P0001");
      }
      await client.query('UPDATE "user" SET role = $2 WHERE id = $1', [userId, role]);
      if (role === "admin") {
        await client.query(
          "INSERT INTO balance_admins (user_id) VALUES ($1) ON CONFLICT DO NOTHING",
          [userId],
        );
      } else {
        await client.query("DELETE FROM balance_admins WHERE user_id = $1", [userId]);
      }
      await recordAdminAction(client, actor.id, userId, "role_changed", { role });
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
      const num = positiveInteger(args, "p_num");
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

      await client.query(
        `INSERT INTO platform_settings (
           id, min_deposit_amount, min_withdrawal_amount,
           withdrawal_fee_percent, referral_level_1_percent,
           referral_level_2_percent, referral_level_3_percent,
           max_withdrawals_per_day, withdrawal_days_mask,
           withdrawal_start_time, withdrawal_end_time, withdrawal_timezone,
           withdrawal_processing_hours, updated_by, updated_at
         ) VALUES (
           true, $1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, now()
         )
         ON CONFLICT (id) DO UPDATE SET
           min_deposit_amount = EXCLUDED.min_deposit_amount,
           min_withdrawal_amount = EXCLUDED.min_withdrawal_amount,
           withdrawal_fee_percent = EXCLUDED.withdrawal_fee_percent,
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
        `SELECT r.num, 'DEP-' || lpad(r.num::text, 6, '0') AS site_reference,
          r.created_at, r.id, u.email, u.pays,
          r.montant, r.numero_compte, r.reseau, r.traitement, r.termine, r.rejete,
          r.ppay_country_iso, r.ppay_merchant_order_no, r.ppay_provider_order_id,
          r.ppay_state, r.ppay_pay_data_type, r.ppay_pay_data,
          r.ppay_channel_order_no, r.ppay_error_message, r.ppay_submitted_at,
          r.ppay_checked_at
         FROM recharge r LEFT JOIN "user" u ON u.id = r.id
         WHERE CASE $1
           WHEN 'pending' THEN r.termine IS NOT TRUE AND r.rejete IS NOT TRUE
           WHEN 'approved' THEN r.termine IS TRUE
           WHEN 'rejected' THEN r.rejete IS TRUE
           WHEN 'all' THEN true
           ELSE false END
         AND ($2::text IS NULL OR r.id::text ILIKE '%' || $2 || '%'
           OR coalesce(u.email,'') ILIKE '%' || $2 || '%'
            OR r.numero_compte ILIKE '%' || $2 || '%'
            OR ('DEP-' || lpad(r.num::text, 6, '0')) ILIKE '%' || $2 || '%')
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
  admin_search_withdrawals: async (args, user) =>
    inTransaction(async (client) => {
      await requireAdmin(client, user, true);
      const status = stringArg(args, "p_status") ?? "";
      const search = stringArg(args, "p_search", false)?.trim() || null;
      const result = await client.query(
        `SELECT r.num, 'RET-' || lpad(r.num::text, 6, '0') AS site_reference,
          r.created_at, r.id, u.email, u.pays,
          r.montant, r.methode, r.adresse, r.traitement, r.termine, r.rejete,
          r.frais, r.montant_net, r.ppay_country_iso, r.ppay_merchant_order_no,
          r.ppay_provider_order_id, r.ppay_state, r.ppay_channel_order_no,
          r.ppay_voucher, r.ppay_error_message, r.ppay_submitted_at,
          r.ppay_checked_at
         FROM retrait r LEFT JOIN "user" u ON u.id = r.id
         WHERE CASE $1
           WHEN 'pending' THEN r.termine IS NOT TRUE AND r.rejete IS NOT TRUE
           WHEN 'approved' THEN r.termine IS TRUE
           WHEN 'rejected' THEN r.rejete IS TRUE
           WHEN 'all' THEN true
           ELSE false END
         AND ($2::text IS NULL OR r.id::text ILIKE '%' || $2 || '%'
           OR coalesce(u.email,'') ILIKE '%' || $2 || '%'
            OR r.adresse ILIKE '%' || $2 || '%'
            OR ('RET-' || lpad(r.num::text, 6, '0')) ILIKE '%' || $2 || '%')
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
    }>(
      `SELECT support_enabled AS enabled, support_platform AS platform,
              support_url AS url
       FROM service ORDER BY id LIMIT 1`,
    );
    return (
      result.rows[0] ?? {
        enabled: false,
        platform: "telegram",
        url: null,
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

      if (platform !== "telegram" && platform !== "whatsapp") {
        throw new RpcError("invalid_support_platform", 400, "22023");
      }
      if (enabled && !url) {
        throw new RpcError("support_link_required", 400, "22023");
      }
      if (enabled && url && !isValidSupportContactUrl(platform, url)) {
        throw new RpcError("invalid_support_url", 400, "22023");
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
           SET support_enabled = $2, support_platform = $3, support_url = $4
           WHERE id = $1`,
          [current.rows[0].id, enabled, platform, url],
        );
      } else {
        await client.query(
          `INSERT INTO service (support_enabled, support_platform, support_url)
           VALUES ($1, $2, $3)`,
          [enabled, platform, url],
        );
      }

      await recordAdminAction(
        client,
        actor.id,
        null,
        "support_contact_settings_updated",
        { enabled, platform },
      );
      return { enabled, platform, url };
    }),
};
