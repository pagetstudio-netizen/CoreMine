import { randomBytes } from "node:crypto";
import { pool } from "@workspace/db";
import type { AuthenticatedUser } from "../middlewares/auth";
import {
  applyBalanceDelta,
  inTransaction,
  numberArg,
  recordAdminAction,
  requireAdmin,
  requireUser,
  RpcError,
  stringArg,
} from "./rpc-utils";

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

export const communityRpcHandlers: Record<string, RpcHandler> = {
  support_chat_unread_count: async (_args, user) => {
    const actor = requireUser(user);
    const result = await pool.query<{ count: string }>(
      `SELECT count(*)::text AS count FROM support_chat_messages
       WHERE user_id = $1 AND sender_role = 'admin' AND is_read IS FALSE`,
      [actor.id],
    );
    return Number(result.rows[0]?.count ?? 0);
  },
  support_chat_get_messages: async (args, user) =>
    inTransaction(async (client) => {
      const actor = requireUser(user);
      const target = stringArg(args, "p_user_id", false);
      const targetId = target || actor.id;
      const isAdminView = Boolean(target);
      if (isAdminView) await requireAdmin(client, actor, true);
      const markedRole = isAdminView ? "admin" : "user";
      await client.query(
        `UPDATE support_chat_messages SET is_read = true
         WHERE user_id = $1 AND sender_role <> $2 AND is_read IS FALSE`,
        [targetId, markedRole],
      );
      const result = await client.query(
        `SELECT id, user_id, sender_id, sender_role, message, created_at, is_read
         FROM support_chat_messages WHERE user_id = $1
         ORDER BY created_at, id`,
        [targetId],
      );
      return result.rows;
    }),
  support_chat_send_message: async (args, user) =>
    inTransaction(async (client) => {
      const actor = requireUser(user);
      const target = stringArg(args, "p_user_id", false);
      const targetId = target || actor.id;
      const content = stringArg(args, "p_message")?.trim() ?? "";
      if (!content || content.length > 2000) {
        throw new RpcError("invalid_message_length", 400, "22023");
      }
      const senderRole = target ? "admin" : "user";
      if (target) await requireAdmin(client, actor, true);
      const result = await client.query<{ id: number }>(
        `INSERT INTO support_chat_messages (user_id, sender_id, sender_role, message)
         VALUES ($1, $2, $3, $4) RETURNING id`,
        [targetId, actor.id, senderRole, content],
      );
      return result.rows[0].id;
    }),
  support_chat_admin_list_conversations: async (_args, user) =>
    inTransaction(async (client) => {
      await requireAdmin(client, user, true);
      const result = await client.query(
        `SELECT message.user_id,
          coalesce(nullif(profile.whatsapp,''),nullif(profile.telephone,''),account.email,'Utilisateur') AS contact,
          latest.message AS last_message, latest.created_at AS last_message_at,
          count(*) FILTER (WHERE message.sender_role = 'user' AND message.is_read IS FALSE)::bigint AS unread_count
         FROM support_chat_messages message
         JOIN LATERAL (
           SELECT newest.message, newest.created_at FROM support_chat_messages newest
           WHERE newest.user_id = message.user_id
           ORDER BY newest.created_at DESC, newest.id DESC LIMIT 1
         ) latest ON true
         LEFT JOIN "user" profile ON profile.id = message.user_id
         LEFT JOIN auth_accounts account ON account.id = message.user_id
         GROUP BY message.user_id, profile.whatsapp, profile.telephone,
           account.email, latest.message, latest.created_at
         ORDER BY latest.created_at DESC`,
      );
      return result.rows;
    }),
  admin_list_bonus_codes: async (_args, user) =>
    inTransaction(async (client) => {
      await requireAdmin(client, user, true);
      const result = await client.query(
        `SELECT id, code, amount, max_activations, activation_count, active,
          created_at, deleted_at FROM bonus_codes WHERE active
         ORDER BY created_at DESC, id`,
      );
      return result.rows;
    }),
  admin_create_bonus_code: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const amount = positiveInteger(args, "p_amount");
      const maxActivations = positiveInteger(args, "p_max_activations");
      if (amount > 1_000_000_000 || maxActivations > 1_000_000) {
        throw new RpcError("invalid_bonus_configuration", 400, "22023");
      }
      const entered = stringArg(args, "p_code", false)?.trim().toUpperCase() || null;
      const code = entered ?? randomBytes(8).toString("hex").toUpperCase();
      if (!/^[A-Z0-9-]{8,32}$/.test(code)) {
        throw new RpcError("invalid_bonus_code_format", 400, "22023");
      }
      const result = await client.query(
        `INSERT INTO bonus_codes (code, amount, max_activations, created_by)
         VALUES ($1,$2,$3,$4)
         ON CONFLICT (code) DO NOTHING
         RETURNING id, code, amount, max_activations, activation_count, active, created_at, deleted_at`,
        [code, amount, maxActivations, actor.id],
      );
      if (!result.rowCount) throw new RpcError("bonus_code_exists", 409, "23505");
      await recordAdminAction(client, actor.id, null, "bonus_code_created", {
        code_id: result.rows[0].id,
        amount,
        max_activations: maxActivations,
      });
      return result.rows[0];
    }),
  admin_delete_bonus_code: async (args, user) =>
    inTransaction(async (client) => {
      const actor = await requireAdmin(client, user, true);
      const codeId = stringArg(args, "p_code_id") ?? "";
      const result = await client.query(
        `UPDATE bonus_codes SET active = false, deleted_at = now()
         WHERE id = $1 AND active RETURNING id`,
        [codeId],
      );
      if (!result.rowCount) return false;
      await recordAdminAction(client, actor.id, null, "bonus_code_deleted", {
        code_id: codeId,
      });
      return true;
    }),
  redeem_bonus_code: async (args, user) =>
    inTransaction(async (client) => {
      const actor = requireUser(user);
      const now = new Date();
      const attempt = await client.query<{
        window_started: Date;
        attempts: number;
      }>(
        `INSERT INTO bonus_redemption_attempts (user_id, window_started, attempts)
         VALUES ($1,$2,1)
         ON CONFLICT (user_id) DO UPDATE SET
           window_started = CASE
             WHEN bonus_redemption_attempts.window_started <= $2 - interval '1 minute'
             THEN $2 ELSE bonus_redemption_attempts.window_started END,
           attempts = CASE
             WHEN bonus_redemption_attempts.window_started <= $2 - interval '1 minute'
             THEN 1 ELSE least(bonus_redemption_attempts.attempts + 1, 11) END
         RETURNING window_started, attempts`,
        [actor.id, now],
      );
      if (attempt.rows[0].attempts > 10) {
        return { code: "too_many_bonus_attempts", message: "too_many_bonus_attempts" };
      }
      const code = stringArg(args, "p_code", false)?.trim().toUpperCase() ?? "";
      if (!/^[A-Z0-9-]{8,32}$/.test(code)) {
        return { code: "bonus_code_invalid", message: "bonus_code_invalid" };
      }
      const found = await client.query<{
        id: string; amount: number; max_activations: number; activation_count: number;
      }>(
        "SELECT id, amount, max_activations, activation_count FROM bonus_codes WHERE code = $1 AND active FOR UPDATE",
        [code],
      );
      const bonus = found.rows[0];
      if (!bonus) return { code: "bonus_code_invalid", message: "bonus_code_invalid" };
      const already = await client.query(
        "SELECT 1 FROM bonus_code_redemptions WHERE code_id = $1 AND user_id = $2",
        [bonus.id, actor.id],
      );
      if (already.rowCount) {
        return { code: "bonus_code_already_used", message: "bonus_code_already_used" };
      }
      if (bonus.activation_count >= bonus.max_activations) {
        return { code: "bonus_code_exhausted", message: "bonus_code_exhausted" };
      }
      const profile = await client.query<{ solde: number | null }>(
        'SELECT solde FROM "user" WHERE id = $1 FOR UPDATE',
        [actor.id],
      );
      if (!profile.rows[0]) {
        return { code: "profile_not_found", message: "profile_not_found" };
      }
      const balance = Number(profile.rows[0].solde ?? 0) + Number(bonus.amount);
      if (!Number.isFinite(balance)) {
        return { code: "balance_precision_limit", message: "balance_precision_limit" };
      }
      await client.query(
        `INSERT INTO bonus_code_redemptions (code_id, user_id, amount)
         VALUES ($1,$2,$3)`,
        [bonus.id, actor.id, bonus.amount],
      );
      const updatedBalance = await applyBalanceDelta(
        client,
        actor.id,
        Number(bonus.amount),
      );
      await client.query(
        "UPDATE bonus_codes SET activation_count = activation_count + 1 WHERE id = $1",
        [bonus.id],
      );
      return { amount: Number(bonus.amount), balance: updatedBalance ?? balance };
    }),
  activate_cm_reward: async (args, user) =>
    inTransaction(async (client) => {
      const actor = requireUser(user);
      const num = positiveInteger(args, "p_num");
      const rewardResult = await client.query<{
        num: number; niv_cmF: number; qts_F: number; taux: number | null;
      }>(
        `SELECT num, "niv_cmF", "qts_F", taux FROM gains_cm
         WHERE num = $1 AND id = $2 FOR UPDATE`,
        [num, actor.id],
      );
      const reward = rewardResult.rows[0];
      if (!reward) throw new RpcError("cm_reward_not_found", 404, "P0002");
      const profile = await client.query<{ code_invitation: string; niveau_cm: number | null }>(
        'SELECT code_invitation, niveau_cm FROM "user" WHERE id = $1 FOR UPDATE',
        [actor.id],
      );
      if (!profile.rows[0]) throw new RpcError("profile_not_found", 404, "P0002");
      const expectedRate = [0, 0.05, 0.1, 0.2, 0.5, 1][Number(reward.niv_cmF)];
      if (expectedRate === undefined || Number(reward.taux) !== expectedRate) {
        throw new RpcError("invalid_cm_reward", 400, "22023");
      }
      const count = await client.query<{ count: string }>(
        'SELECT count(*)::text AS count FROM "user" WHERE code_parrain = $1',
        [profile.rows[0].code_invitation],
      );
      if (Number(count.rows[0].count) < reward.qts_F) {
        throw new RpcError("cm_referral_threshold_not_met", 400, "P0001");
      }
      await client.query(
        `UPDATE produit_user SET revenu = revenu * (1 + $2)
         WHERE id = $1 AND revenu IS NOT NULL`,
        [actor.id, expectedRate],
      );
      await client.query('UPDATE "user" SET niveau_cm = $2 WHERE id = $1', [
        actor.id,
        reward.niv_cmF,
      ]);
      await client.query("DELETE FROM gains_cm WHERE num = $1", [num]);
      return true;
    }),
};

