import type { AuthenticatedUser } from "../middlewares/auth";
import {
  applyBalanceDelta,
  inTransaction,
  numberArg,
  type QueryRunner,
  requireUser,
  RpcError,
  stringArg,
} from "./rpc-utils";

type Args = Record<string, unknown>;
type RpcHandler = (
  args: Args,
  user: AuthenticatedUser | undefined,
) => Promise<unknown>;

function amount(value: number | null, message = "invalid_amount"): number {
  if (value === null || !Number.isInteger(value)) {
    throw new RpcError(message, 400, "22023");
  }
  return value;
}

async function profileExists(client: QueryRunner, id: string): Promise<boolean> {
  const result = await client.query('SELECT 1 FROM "user" WHERE id = $1', [id]);
  return Boolean(result.rowCount);
}

async function countrySupportsOperator(
  client: QueryRunner,
  userId: string,
  operator: string,
): Promise<boolean> {
  const result = await client.query(
    `SELECT 1
     FROM "user" AS profile
     JOIN pays AS country ON country.indicatif = profile.pays
     JOIN methode_retrait AS method ON method.pays_id = country.id
     WHERE profile.id = $1 AND country.disponibilite IS TRUE
       AND method.diponibilite IS TRUE
       AND lower(method.reseau) = lower($2)
     LIMIT 1`,
    [userId, operator],
  );
  return Boolean(result.rowCount);
}

async function initializeProfile(args: Args, user: AuthenticatedUser | undefined) {
  const actor = requireUser(user);
  const referralCode = stringArg(args, "p_code_parrain", false)?.trim() || null;
  const country = stringArg(args, "p_pays", false);
  const whatsapp = stringArg(args, "p_whatsapp", false);
  const telephone = stringArg(args, "p_telephone", false);
  if (
    (referralCode?.length ?? 0) > 80 ||
    (country?.length ?? 0) > 100 ||
    (whatsapp?.length ?? 0) > 80 ||
    (telephone?.length ?? 0) > 80
  ) {
    throw new RpcError("profile_input_too_long", 400, "22023");
  }

  return inTransaction(async (client) => {
    if (await profileExists(client, actor.id)) return true;
    if (!country || country.length > 16) {
      throw new RpcError("select_an_available_country", 400, "22023");
    }
    const availableCountry = await client.query(
      "SELECT 1 FROM pays WHERE indicatif = $1 AND disponibilite IS TRUE LIMIT 1",
      [country],
    );
    if (!availableCountry.rowCount) {
      throw new RpcError("country_not_available", 400, "22023");
    }
    let sponsorId: string | null = null;
    if (referralCode) {
      const sponsor = await client.query<{ id: string; code_parrain: string | null }>(
        `SELECT id, code_parrain FROM "user" WHERE code_invitation = $1 LIMIT 1`,
        [referralCode],
      );
      sponsorId = sponsor.rows[0]?.id ?? null;
      if (!sponsorId) {
        throw new RpcError("invalid_invitation_code", 400, "22023");
      }
      let ancestor: string | null = sponsorId;
      for (let level = 1; level <= 3 && ancestor; level++) {
        await client.query(
          `INSERT INTO parrainage (parrain_id, filleul_id, niveau)
           VALUES ($1, $2, $3)
           ON CONFLICT (filleul_id, niveau) DO NOTHING`,
          [ancestor, actor.id, level],
        );
        const parentResult: { rows: { parrain_id: string | null }[] } =
          await client.query<{ parrain_id: string | null }>(
          'SELECT parrain_id FROM "user" WHERE id = $1',
          [ancestor],
        );
        ancestor = parentResult.rows[0]?.parrain_id ?? null;
      }
    }

    const invitationCode = `1${Math.floor(Math.random() * 10_000_000_000)
      .toString()
      .padStart(10, "0")}`;
    const account = await client.query<{ phone: string }>(
      "SELECT phone FROM auth_accounts WHERE id = $1",
      [actor.id],
    );
    if (!account.rows[0]) throw new RpcError("auth_user_not_found", 404, "P0002");

    await client.query(
      `INSERT INTO "user" (
        id, email, code_invitation, code_parrain, parrain_id, pays, whatsapp,
        telephone, role, is_banned, revenu_auj, revenu_auj_jour
      ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, 'user', false, 0,
        (now() AT TIME ZONE 'Africa/Lagos')::date)`,
      [
        actor.id,
        `${account.rows[0].phone}@gmail.com`,
        invitationCode,
        referralCode,
        sponsorId,
        country,
        whatsapp,
        telephone,
      ],
    );

    await client.query(
      `INSERT INTO gains_cm
        (id, "niv_cmD", "niv_cmF", "qts_D", "qts_F", "Info", collecte, taux)
       VALUES
        ($1,0,1,0,20,'Invite 20 amis pour augmenter le revenu d’une machine de 5%',false,0.05),
        ($1,1,2,0,50,'Invite 50 amis pour augmenter le revenu d’une machine de 10%',false,0.10),
        ($1,2,3,0,100,'Invite 100 amis pour augmenter le revenu d’une machine de 20%',false,0.20),
        ($1,3,4,0,200,'Invite 200 amis pour augmenter le revenu d’une machine de 50%',false,0.50),
        ($1,4,5,0,500,'Invite 500 amis pour augmenter le revenu d’une machine de 100%',false,1.00)`,
      [actor.id],
    );

    if (sponsorId) {
      const bonus = await client.query(
        `INSERT INTO bonus_user (id, type_bonus, montant, source_user_id)
         VALUES ($1, 'Récompense d’invitation d’amis', 50, $2)
         ON CONFLICT (source_user_id) DO NOTHING
         RETURNING num`,
        [sponsorId, actor.id],
      );
      if (bonus.rowCount) {
        await client.query(
          'UPDATE "user" SET solde_bonus = coalesce(solde_bonus, 0) + 50 WHERE id = $1',
          [sponsorId],
        );
      }
    }
    return true;
  });
}

async function requestRecharge(args: Args, user: AuthenticatedUser | undefined) {
  const actor = requireUser(user);
  const requestId = stringArg(args, "p_request_id");
  const rechargeAmount = amount(numberArg(args, "p_amount"), "invalid_recharge_amount");
  const network = stringArg(args, "p_reseau");
  let paymentAccount = stringArg(args, "p_numero_compte", false)?.trim() || null;
  if (rechargeAmount < 3000) {
    throw new RpcError("minimum_recharge_is_3000", 400, "22023");
  }
  if (!network || network.length > 80) {
    throw new RpcError("unsupported_recharge_network", 400, "22023");
  }
  if (network === "Online" && (!paymentAccount || paymentAccount.length < 6 || paymentAccount.length > 40)) {
    throw new RpcError("valid_payment_account_required", 400, "22023");
  }
  if (network !== "Online" && network !== "USDT") {
    paymentAccount = paymentAccount?.replace(/[\s().-]/g, "") ?? null;
    if (!paymentAccount || !/^\+?[0-9]{6,15}$/.test(paymentAccount)) {
      throw new RpcError("valid_deposit_number_required", 400, "22023");
    }
  }
  return inTransaction(async (client) => {
    if (
      network !== "Online" &&
      network !== "USDT" &&
      !(await countrySupportsOperator(client, actor.id, network))
    ) {
      throw new RpcError("unsupported_recharge_network", 400, "22023");
    }
    const existing = await client.query<{
      id: string;
      num: number;
      montant: number;
      reseau: string;
      numero_compte: string | null;
    }>(
      `SELECT id, num, montant, reseau, numero_compte FROM recharge
       WHERE request_id = $1`,
      [requestId],
    );
    if (existing.rows[0]) {
      const row = existing.rows[0];
      if (
        row.id !== actor.id ||
        row.montant !== rechargeAmount ||
        row.reseau !== network ||
        row.numero_compte !== paymentAccount
      ) {
        throw new RpcError("request_id_reused_with_different_data", 400, "22023");
      }
      return row.num;
    }
    const inserted = await client.query<{ num: number }>(
      `INSERT INTO recharge
         (id, type, montant, numero_compte, reseau, traitement, termine,
          rejete, request_id, request_version)
       VALUES ($1, 'Recharge', $2, $3, $4, true, false, false, $5, 2)
       RETURNING num`,
      [actor.id, rechargeAmount, paymentAccount, network, requestId],
    );
    return inserted.rows[0].num;
  });
}

async function withdrawalsEnabled(): Promise<boolean> {
  const { pool } = await import("@workspace/db");
  const result = await pool.query<{ enabled: boolean }>(
    "SELECT enabled FROM withdrawal_settings WHERE id = true LIMIT 1",
  );
  return result.rows[0]?.enabled ?? true;
}

async function requestWithdrawal(args: Args, user: AuthenticatedUser | undefined) {
  const actor = requireUser(user);
  const requestId = stringArg(args, "p_request_id");
  const withdrawalAmount = amount(
    numberArg(args, "p_amount"),
    "invalid_withdrawal_amount",
  );
  const method = stringArg(args, "p_methode")?.trim();
  const address = stringArg(args, "p_adresse")?.trim();
  if (withdrawalAmount <= 0) {
    throw new RpcError("invalid_withdrawal_amount", 400, "22023");
  }
  if (!method || method.length > 80 || !address || address.length > 200) {
    throw new RpcError("valid_withdrawal_destination_required", 400, "22023");
  }
  return inTransaction(async (client) => {
    const enabled = await client.query<{ enabled: boolean }>(
      "SELECT enabled FROM withdrawal_settings WHERE id = true FOR SHARE",
    );
    if (enabled.rows[0]?.enabled === false) {
      throw new RpcError("withdrawals_disabled", 400, "P0001");
    }
    if (!(await countrySupportsOperator(client, actor.id, method))) {
      throw new RpcError("unsupported_withdrawal_method", 400, "22023");
    }
    const existing = await client.query<{
      num: number;
      montant: number;
      methode: string;
      adresse: string;
    }>(
      `SELECT num, montant, methode, adresse FROM retrait
       WHERE request_id = $1 AND id = $2`,
      [requestId, actor.id],
    );
    if (existing.rows[0]) {
      const row = existing.rows[0];
      if (
        row.montant !== withdrawalAmount ||
        row.methode !== method ||
        row.adresse !== address
      ) {
        throw new RpcError("request_id_reused_with_different_data", 400, "22023");
      }
      return row.num;
    }
    const profile = await client.query<{ solde: number }>(
      'SELECT solde FROM "user" WHERE id = $1 FOR UPDATE',
      [actor.id],
    );
    if (!profile.rows[0]) throw new RpcError("profile_not_found", 404, "P0002");
    const balance = Number(profile.rows[0].solde ?? 0);
    if (balance < withdrawalAmount) {
      throw new RpcError("solde_insuffisant", 400, "P0001");
    }
    const fee = Math.round(withdrawalAmount * 0.1);
    const net = withdrawalAmount - fee;
    await applyBalanceDelta(client, actor.id, -withdrawalAmount);
    const inserted = await client.query<{ num: number }>(
      `INSERT INTO retrait
         (id, montant, methode, adresse, type, traitement, termine, rejete,
          request_id, request_version, frais, montant_net, solde_reserve)
       VALUES ($1, $2, $3, $4, 'Retrait', true, false, false, $5, 2, $6, $7, true)
       RETURNING num`,
      [actor.id, withdrawalAmount, method, address, requestId, fee, net],
    );
    return inserted.rows[0].num;
  });
}

async function linkBankcard(args: Args, user: AuthenticatedUser | undefined) {
  const actor = requireUser(user);
  const number = stringArg(args, "p_numero")?.trim();
  const name = stringArg(args, "p_nom_client")?.trim();
  const method = stringArg(args, "p_methode")?.trim();
  if (!number || number.length > 80 || !name || name.length > 120 || !method || method.length > 80) {
    throw new RpcError("invalid_payment_account", 400, "22023");
  }
  return inTransaction(async (client) => {
    if (!(await countrySupportsOperator(client, actor.id, method))) {
      throw new RpcError("unsupported_withdrawal_method", 400, "22023");
    }
    const result = await client.query(
      `INSERT INTO bankcard (id, numero, nom_client, methode)
       VALUES ($1, $2, $3, $4)
       ON CONFLICT (id) DO UPDATE
         SET numero = EXCLUDED.numero, nom_client = EXCLUDED.nom_client,
             methode = EXCLUDED.methode
       RETURNING id, numero, nom_client, methode, created_at`,
      [actor.id, number, name, method],
    );
    return result.rows[0];
  });
}

async function purchaseProduct(args: Args, user: AuthenticatedUser | undefined) {
  const actor = requireUser(user);
  const requestId = stringArg(args, "p_request_id");
  const productId = amount(numberArg(args, "p_product_id"), "invalid_product_request");
  return inTransaction(async (client) => {
    const existing = await client.query<{ num: number; produit_id: number }>(
      `SELECT num, produit_id FROM produit_user
       WHERE request_id = $1 AND id = $2`,
      [requestId, actor.id],
    );
    if (existing.rows[0]) {
      if (existing.rows[0].produit_id !== productId) {
        throw new RpcError("request_id_reused_with_different_data", 400, "22023");
      }
      return existing.rows[0].num;
    }
    const productResult = await client.query<{
      id: number;
      nom_produits: string | null;
      image: string | null;
      montant: number | null;
      revenus: number | null;
      periode: string | null;
      temps: number | null;
      taux: string | null;
    }>(
      `SELECT * FROM "Produits" WHERE id = $1 AND disponibilite IS TRUE FOR SHARE`,
      [productId],
    );
    const product = productResult.rows[0];
    if (!product || !product.montant || product.montant <= 0 || !product.temps || !product.revenus) {
      throw new RpcError("product_unavailable", 404, "P0002");
    }
    const profileResult = await client.query<{ solde: number }>(
      'SELECT solde FROM "user" WHERE id = $1 FOR UPDATE',
      [actor.id],
    );
    if (!profileResult.rows[0]) throw new RpcError("profile_not_found", 404, "P0002");
    const balance = Number(profileResult.rows[0].solde ?? 0);
    if (balance < product.montant) {
      throw new RpcError("solde_insuffisant", 400, "P0001");
    }
    await applyBalanceDelta(client, actor.id, -product.montant);
    await client.query(
      `UPDATE "user" SET tt_machine = coalesce(tt_machine, 0) + $1,
       has_purchased_product = true WHERE id = $2`,
      [product.montant, actor.id],
    );
    const inserted = await client.query<{ num: number }>(
      `INSERT INTO produit_user
         (id, produit_id, nom, image, montant, revenu, periode, temps, taux,
          collecte, expires_at, request_id, request_version)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,false,now() + interval '1 day',$10,2)
       RETURNING num`,
      [
        actor.id,
        product.id,
        product.nom_produits,
        product.image,
        product.montant,
        product.revenus,
        product.periode,
        product.temps,
        product.taux,
        requestId,
      ],
    );
    return inserted.rows[0].num;
  });
}

async function claimProductIncome(args: Args, user: AuthenticatedUser | undefined) {
  const actor = requireUser(user);
  const positionNum = amount(numberArg(args, "p_num"), "invalid_position");
  return inTransaction(async (client) => {
    const positionResult = await client.query<{
      num: number;
      revenu: number | null;
      expires_at: Date | null;
      temps: number | null;
      id: string;
    }>(
      `SELECT num, revenu, expires_at, temps, id FROM produit_user
       WHERE num = $1 AND id = $2 FOR UPDATE`,
      [positionNum, actor.id],
    );
    const position = positionResult.rows[0];
    if (!position) throw new RpcError("product_position_not_found", 404, "P0002");
    if (!position.expires_at || position.expires_at > new Date()) {
      throw new RpcError("product_income_not_due", 400, "P0001");
    }
    if (!position.temps || position.temps <= 0 || !position.revenu || position.revenu <= 0) {
      throw new RpcError("invalid_product_income", 400, "22023");
    }
    const reward = Number(position.revenu);
    const profileResult = await client.query<{
      code_parrain: string | null;
    }>(
      'SELECT code_parrain FROM "user" WHERE id = $1 FOR UPDATE',
      [actor.id],
    );
    const profile = profileResult.rows[0];
    if (!profile) throw new RpcError("profile_not_found", 404, "P0002");
    await applyBalanceDelta(client, actor.id, reward);
    await client.query(
      `UPDATE "user" SET tt_revenu = coalesce(tt_revenu,0) + $1,
       revenu_hash = coalesce(revenu_hash,0) + $1,
       tt_revenucumule = coalesce(tt_revenucumule,0) + $1
       WHERE id = $2`,
      [reward, actor.id],
    );
    if (position.temps <= 1) {
      await client.query("DELETE FROM produit_user WHERE num = $1", [positionNum]);
    } else {
      await client.query(
        `UPDATE produit_user SET collecte = false,
         expires_at = expires_at + interval '1 day', temps = temps - 1
         WHERE num = $1`,
        [positionNum],
      );
    }
    let referralCode = profile.code_parrain;
    for (let level = 1; level <= 3 && referralCode; level++) {
      const sponsorResult = await client.query<{ id: string; code_parrain: string | null }>(
        `SELECT id, code_parrain FROM "user"
         WHERE code_invitation = $1 AND id <> $2
         ORDER BY created_at LIMIT 1 FOR UPDATE`,
        [referralCode.trim(), actor.id],
      );
      const sponsor = sponsorResult.rows[0];
      if (!sponsor) break;
      const share = reward * (level === 1 ? 0.2 : level === 2 ? 0.03 : 0.02);
      const benefitColumn = `benef_lv${level}`;
      await applyBalanceDelta(client, sponsor.id, share);
      await client.query(
        `UPDATE "user" SET ${benefitColumn} = coalesce(${benefitColumn},0) + $1,
          "TT_benefice" = coalesce("TT_benefice",0) + $1,
          tt_revenucumule = coalesce(tt_revenucumule,0) + $1
         WHERE id = $2`,
        [share, sponsor.id],
      );
      referralCode = sponsor.code_parrain;
    }
    return reward;
  });
}

async function purchaseAutoInvestment(args: Args, user: AuthenticatedUser | undefined) {
  const actor = requireUser(user);
  const requestId = stringArg(args, "p_request_id");
  const autoId = amount(numberArg(args, "p_auto_id"), "invalid_investment_request");
  const investmentAmount = amount(numberArg(args, "p_amount"), "invalid_investment_request");
  if (investmentAmount <= 0) throw new RpcError("invalid_investment_request", 400, "22023");
  return inTransaction(async (client) => {
    const existing = await client.query<{ num: number; auto_id: number; montant: number }>(
      `SELECT num, auto_id, montant FROM auto_user
       WHERE request_id = $1 AND id = $2`,
      [requestId, actor.id],
    );
    if (existing.rows[0]) {
      if (existing.rows[0].auto_id !== autoId || existing.rows[0].montant !== investmentAmount) {
        throw new RpcError("request_id_reused_with_different_data", 400, "22023");
      }
      return existing.rows[0].num;
    }
    const planResult = await client.query<{
      id: number;
      nom: string | null;
      rendement: number | null;
      jours: number | null;
    }>(
      'SELECT id, nom, rendement, jours FROM "auto" WHERE id = $1 AND disponibilite IS TRUE FOR SHARE',
      [autoId],
    );
    const plan = planResult.rows[0];
    if (!plan || !plan.rendement || !plan.jours || plan.jours <= 0) {
      throw new RpcError("investment_plan_unavailable", 404, "P0002");
    }
    const profileResult = await client.query<{ solde: number }>(
      'SELECT solde FROM "user" WHERE id = $1 FOR UPDATE',
      [actor.id],
    );
    if (!profileResult.rows[0]) throw new RpcError("profile_not_found", 404, "P0002");
    const balance = Number(profileResult.rows[0].solde ?? 0);
    if (balance < investmentAmount) throw new RpcError("solde_insuffisant", 400, "P0001");
    const totalReturn = investmentAmount * Number(plan.rendement);
    const profit = totalReturn - investmentAmount;
    await applyBalanceDelta(client, actor.id, -investmentAmount);
    await client.query(
      `UPDATE "user" SET valeur_minage = coalesce(valeur_minage,0) + $1
       WHERE id = $2`,
      [investmentAmount, actor.id],
    );
    const inserted = await client.query<{ num: number }>(
      `INSERT INTO auto_user
        (id, auto_id, nom, montant, retour, cycle, expires_at,
         statut_actif, statut_expire, benef, request_id, request_version)
       VALUES ($1,$2,$3,$4,$5,$6,now() + ($6 * interval '1 day'),true,false,$7,$8,2)
       RETURNING num`,
      [actor.id, plan.id, plan.nom, investmentAmount, totalReturn, plan.jours, profit, requestId],
    );
    return inserted.rows[0].num;
  });
}

async function claimDailyBonus(args: Args, user: AuthenticatedUser | undefined) {
  const actor = requireUser(user);
  const claimedAmount = amount(numberArg(args, "p_amount"), "daily_reward_amount_mismatch");
  return inTransaction(async (client) => {
    const current = await client.query<{
      already_claimed: boolean;
      streak_day: number;
    }>(
      `SELECT
         bonus_claimed_on = (now() AT TIME ZONE 'Africa/Lagos')::date AS already_claimed,
         CASE
           WHEN bonus_claimed_on = (now() AT TIME ZONE 'Africa/Lagos')::date - 1
             AND bonus_streak_day BETWEEN 1 AND 7
           THEN CASE WHEN bonus_streak_day = 7 THEN 1 ELSE bonus_streak_day + 1 END
           ELSE 1
         END AS streak_day
       FROM "user" WHERE id = $1 FOR UPDATE`,
      [actor.id],
    );
    if (!current.rows[0]) throw new RpcError("profile_not_found", 404, "P0002");
    if (current.rows[0].already_claimed) {
      throw new RpcError("daily_reward_already_claimed", 400, "P0001");
    }
    const day = Number(current.rows[0].streak_day);
    const reward = [10, 20, 50, 80, 150, 200, 500][day - 1];
    if (claimedAmount !== reward) {
      throw new RpcError("daily_reward_amount_mismatch", 400, "22023");
    }
    const claimed = await client.query(
      `UPDATE "user" SET "bonus_reçu" = true,
       bonus_claimed_on = (now() AT TIME ZONE 'Africa/Lagos')::date,
       bonus_streak_day = $2
       WHERE id = $1
         AND bonus_claimed_on IS DISTINCT FROM (now() AT TIME ZONE 'Africa/Lagos')::date
       RETURNING id`,
      [actor.id, day],
    );
    if (!claimed.rowCount) {
      throw new RpcError("daily_reward_already_claimed", 400, "P0001");
    }
    await applyBalanceDelta(client, actor.id, reward);
    return reward;
  });
}

async function spinLottery(_args: Args, user: AuthenticatedUser | undefined) {
  const actor = requireUser(user);
  return inTransaction(async (client) => {
    const result = await client.query<{ point_lotterie: number | null }>(
      'SELECT point_lotterie FROM "user" WHERE id = $1 FOR UPDATE',
      [actor.id],
    );
    if (!result.rows[0]) throw new RpcError("profile_not_found", 404, "P0002");
    const points = Number(result.rows[0].point_lotterie ?? 0);
    if (points < 1) throw new RpcError("not_enough_lottery_points", 400, "P0001");
    const roll = Math.floor(Math.random() * 100);
    const reward = roll < 35 ? 500 : roll < 45 ? 2500 : roll < 65 ? 1500 : roll < 95 ? 800 : 4000;
    await applyBalanceDelta(client, actor.id, reward);
    await client.query('UPDATE "user" SET point_lotterie = $1 WHERE id = $2', [
      points - 1,
      actor.id,
    ]);
    return reward;
  });
}

export const walletRpcHandlers: Record<string, RpcHandler> = {
  initialize_profile: initializeProfile,
  request_recharge: requestRecharge,
  request_withdrawal: requestWithdrawal,
  link_bankcard: linkBankcard,
  purchase_product: purchaseProduct,
  claim_product_income: claimProductIncome,
  purchase_auto_investment: purchaseAutoInvestment,
  claim_daily_bonus: claimDailyBonus,
  spin_lottery: spinLottery,
  withdrawals_enabled: async () => withdrawalsEnabled(),
  is_valid_invitation_code: async (args) => {
    const code = stringArg(args, "p_code", false)?.trim() || null;
    if (!code) return false;
    const { pool } = await import("@workspace/db");
    const result = await pool.query(
      'SELECT 1 FROM "user" WHERE code_invitation = $1 LIMIT 1',
      [code],
    );
    return Boolean(result.rowCount);
  },
  can_current_user_invite: async (_args, user) => {
    const actor = requireUser(user);
    const { pool } = await import("@workspace/db");
    const result = await pool.query(
      'SELECT 1 FROM "user" WHERE id = $1 LIMIT 1',
      [actor.id],
    );
    return Boolean(result.rowCount);
  },
  get_agent_level1_product_user_count: async (_args, user) => {
    const actor = requireUser(user);
    const { pool } = await import("@workspace/db");
    const result = await pool.query<{ count: string }>(
      `SELECT count(DISTINCT referral.filleul_id)::text AS count
       FROM parrainage referral
       JOIN "user" invitee ON invitee.id = referral.filleul_id
       WHERE referral.parrain_id = $1 AND referral.niveau = 1
         AND EXISTS (
           SELECT 1 FROM produit_user p
           WHERE p.id = referral.filleul_id AND p.expires_at > now()
         )`,
      [actor.id],
    );
    return Number(result.rows[0]?.count ?? 0);
  },
};

