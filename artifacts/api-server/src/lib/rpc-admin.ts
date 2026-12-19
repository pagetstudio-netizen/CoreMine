import { randomUUID } from "node:crypto";
import { pool } from "@workspace/db";
import type { AuthenticatedUser } from "../middlewares/auth";
import {
  applyBalanceDelta,
  booleanArg,
  inTransaction,
  numberArg,
  recordAdminAction,
  requireAdmin,
  requireUser,
  RpcError,
  stringArg,
  verifyAdminCode,
} from "./rpc-utils";
import { hashPassword, verifyPassword } from "./security";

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
      if (userId === actor.id && role !== "admin") {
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
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,false,now() + interval '1 day',$10,2)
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
      const result = await client.query(
        'UPDATE "user" SET is_banned = $2 WHERE id = $1 RETURNING id',
        [userId, banned],
      );
      if (!result.rowCount) throw new RpcError("user_not_found", 404, "P0002");
      await recordAdminAction(client, actor.id, userId, banned ? "user_banned" : "user_unbanned");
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
      await client.query("DELETE FROM auth_sessions WHERE user_id = $1", [userId]);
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
  admin_search_recharges: async (args, user) =>
    inTransaction(async (client) => {
      await requireAdmin(client, user, true);
      const status = stringArg(args, "p_status") ?? "";
      const search = stringArg(args, "p_search", false)?.trim() || null;
      const result = await client.query(
        `SELECT r.num, r.created_at, r.id, u.email, r.montant, r.numero_compte,
          r.reseau, r.traitement, r.termine, r.rejete
         FROM recharge r LEFT JOIN "user" u ON u.id = r.id
         WHERE CASE $1
           WHEN 'pending' THEN r.termine IS NOT TRUE AND r.rejete IS NOT TRUE
           WHEN 'approved' THEN r.termine IS TRUE
           WHEN 'rejected' THEN r.rejete IS TRUE
           WHEN 'all' THEN true
           ELSE false END
         AND ($2::text IS NULL OR r.id::text ILIKE '%' || $2 || '%'
           OR coalesce(u.email,'') ILIKE '%' || $2 || '%'
           OR r.numero_compte ILIKE '%' || $2 || '%')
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
      const request = await client.query<{ id: string; montant: number; termine: boolean; rejete: boolean }>(
        "SELECT id, montant, termine, rejete FROM recharge WHERE num = $1 FOR UPDATE",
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
        `SELECT r.num, r.created_at, r.id, u.email, r.montant, r.methode,
          r.adresse, r.traitement, r.termine, r.rejete, r.frais, r.montant_net
         FROM retrait r LEFT JOIN "user" u ON u.id = r.id
         WHERE CASE $1
           WHEN 'pending' THEN r.termine IS NOT TRUE AND r.rejete IS NOT TRUE
           WHEN 'approved' THEN r.termine IS TRUE
           WHEN 'rejected' THEN r.rejete IS TRUE
           WHEN 'all' THEN true
           ELSE false END
         AND ($2::text IS NULL OR r.id::text ILIKE '%' || $2 || '%'
           OR coalesce(u.email,'') ILIKE '%' || $2 || '%'
           OR r.adresse ILIKE '%' || $2 || '%')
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
      }>(
        "SELECT id, montant, termine, rejete, solde_reserve FROM retrait WHERE num = $1 FOR UPDATE",
        [num],
      );
      const row = request.rows[0];
      if (!row) throw new RpcError("withdrawal_not_found", 404, "P0002");
      if (row.termine || row.rejete) throw new RpcError("withdrawal_already_reviewed", 409, "P0001");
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
};
