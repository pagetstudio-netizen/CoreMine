import { pool } from "@workspace/db";
import type { AuthenticatedUser } from "../middlewares/auth";
import {
  applyBalanceDelta,
  inTransaction,
  numberArg,
  type QueryRunner,
  recordAdminAction,
  requireAdmin,
  requireUser,
  RpcError,
  stringArg,
} from "./rpc-utils";

const CM_CASH_TIERS = [
  { fromLevel: 0, toLevel: 1, requiredReferrals: 3, rewardAmount: 500 },
  { fromLevel: 1, toLevel: 2, requiredReferrals: 10, rewardAmount: 4500 },
  { fromLevel: 2, toLevel: 3, requiredReferrals: 20, rewardAmount: 10000 },
  { fromLevel: 3, toLevel: 4, requiredReferrals: 40, rewardAmount: 25000 },
] as const;

async function countQualifiedCmReferrals(
  client: QueryRunner,
  userId: string,
): Promise<number> {
  const result = await client.query<{ count: number }>(
    `SELECT count(DISTINCT p.filleul_id)::int AS count
     FROM parrainage p
     JOIN "user" invitee ON invitee.id = p.filleul_id
     WHERE p.parrain_id = $1
       AND p.niveau = 1
       AND invitee.has_purchased_product IS TRUE
       AND EXISTS (
         SELECT 1 FROM recharge r
         WHERE r.id = invitee.id AND r.termine IS TRUE
       )`,
    [userId],
  );
  return Number(result.rows[0]?.count ?? 0);
}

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
  get_cm_level_progress: async (_args, user) =>
    inTransaction(async (client) => {
      const actor = requireUser(user);
      const profile = await client.query<{ niveau_cm: number | null }>(
        'SELECT niveau_cm FROM "user" WHERE id = $1',
        [actor.id],
      );
      if (!profile.rows[0]) throw new RpcError("profile_not_found", 404, "P0002");
      const currentLevel = Number(profile.rows[0].niveau_cm ?? 0);
      const qualifiedCount = await countQualifiedCmReferrals(client, actor.id);
      const claimedRows = await client.query<{ type_bonus: string }>(
        `SELECT type_bonus FROM bonus_user
         WHERE id = $1 AND type_bonus LIKE 'cm_level_%'`,
        [actor.id],
      );
      const claimedSet = new Set(claimedRows.rows.map((r) => r.type_bonus));
      return {
        current_level: currentLevel,
        qualified_referrals: qualifiedCount,
        tiers: CM_CASH_TIERS.map((tier) => ({
          from_level: tier.fromLevel,
          to_level: tier.toLevel,
          required_referrals: tier.requiredReferrals,
          reward_amount: tier.rewardAmount,
          claimed:
            currentLevel >= tier.toLevel ||
            claimedSet.has(`cm_level_${tier.toLevel}`),
        })),
      };
    }),
  claim_cm_level_reward: async (args, user) =>
    inTransaction(async (client) => {
      const actor = requireUser(user);
      const targetLevel = positiveInteger(args, "p_target_level");
      const tier = CM_CASH_TIERS.find((entry) => entry.toLevel === targetLevel);
      if (!tier) {
        throw new RpcError("invalid_cm_level", 400, "22023");
      }
      const profile = await client.query<{ niveau_cm: number | null }>(
        'SELECT niveau_cm FROM "user" WHERE id = $1 FOR UPDATE',
        [actor.id],
      );
      if (!profile.rows[0]) throw new RpcError("profile_not_found", 404, "P0002");
      const currentLevel = Number(profile.rows[0].niveau_cm ?? 0);
      if (currentLevel >= tier.toLevel) {
        throw new RpcError("cm_level_already_claimed", 409, "P0001");
      }
      if (currentLevel !== tier.fromLevel) {
        throw new RpcError("cm_previous_level_required", 400, "P0001");
      }
      const alreadyClaimed = await client.query(
        `SELECT 1 FROM bonus_user
         WHERE id = $1 AND type_bonus = $2 LIMIT 1`,
        [actor.id, `cm_level_${tier.toLevel}`],
      );
      if (alreadyClaimed.rowCount) {
        throw new RpcError("cm_level_already_claimed", 409, "P0001");
      }
      const qualifiedCount = await countQualifiedCmReferrals(client, actor.id);
      if (qualifiedCount < tier.requiredReferrals) {
        throw new RpcError("cm_referral_threshold_not_met", 400, "P0001");
      }
      const newBalance = await applyBalanceDelta(
        client,
        actor.id,
        tier.rewardAmount,
      );
      if (newBalance === null) {
        throw new RpcError("profile_not_found", 404, "P0002");
      }
      await client.query(
        `INSERT INTO bonus_user (id, type_bonus, montant)
         VALUES ($1, $2, $3)`,
        [actor.id, `cm_level_${tier.toLevel}`, tier.rewardAmount],
      );
      await client.query('UPDATE "user" SET niveau_cm = $2 WHERE id = $1', [
        actor.id,
        tier.toLevel,
      ]);
      await client.query(
        `DELETE FROM gains_cm WHERE id = $1 AND "niv_cmF" = $2`,
        [actor.id, tier.toLevel],
      );
      return {
        niveau_cm: tier.toLevel,
        reward_amount: tier.rewardAmount,
        solde: newBalance,
      };
    }),
  activate_cm_reward: async (args, user) =>
    inTransaction(async (client) => {
      const actor = requireUser(user);
      const num = positiveInteger(args, "p_num");
      const rewardResult = await client.query<{ num: number; niv_cmF: number }>(
        `SELECT num, "niv_cmF" FROM gains_cm
         WHERE num = $1 AND id = $2 FOR UPDATE`,
        [num, actor.id],
      );
      const reward = rewardResult.rows[0];
      if (!reward) throw new RpcError("cm_reward_not_found", 404, "P0002");
      const tier = CM_CASH_TIERS.find(
        (entry) => entry.toLevel === Number(reward.niv_cmF),
      );
      if (!tier) throw new RpcError("invalid_cm_reward", 400, "22023");
      const profile = await client.query<{ niveau_cm: number | null }>(
        'SELECT niveau_cm FROM "user" WHERE id = $1 FOR UPDATE',
        [actor.id],
      );
      if (!profile.rows[0]) throw new RpcError("profile_not_found", 404, "P0002");
      const currentLevel = Number(profile.rows[0].niveau_cm ?? 0);
      if (currentLevel >= tier.toLevel) {
        throw new RpcError("cm_level_already_claimed", 409, "P0001");
      }
      if (currentLevel !== tier.fromLevel) {
        throw new RpcError("cm_previous_level_required", 400, "P0001");
      }
      const qualifiedCount = await countQualifiedCmReferrals(client, actor.id);
      if (qualifiedCount < tier.requiredReferrals) {
        throw new RpcError("cm_referral_threshold_not_met", 400, "P0001");
      }
      const newBalance = await applyBalanceDelta(
        client,
        actor.id,
        tier.rewardAmount,
      );
      if (newBalance === null) {
        throw new RpcError("profile_not_found", 404, "P0002");
      }
      await client.query(
        `INSERT INTO bonus_user (id, type_bonus, montant)
         VALUES ($1, $2, $3)`,
        [actor.id, `cm_level_${tier.toLevel}`, tier.rewardAmount],
      );
      await client.query('UPDATE "user" SET niveau_cm = $2 WHERE id = $1', [
        actor.id,
        tier.toLevel,
      ]);
      await client.query("DELETE FROM gains_cm WHERE num = $1", [num]);
      return true;
    }),
};

