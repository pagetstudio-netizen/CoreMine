import { Router, type IRouter, type Request, type Response } from "express";
import { pool } from "@workspace/db";
import {
  ppayCredentialForMerchant,
  ppayProviderState,
  ppayRequest,
  verifyPPaySignature,
  type PPayFields,
} from "../lib/ppay";
import { applyBalanceDelta, inTransaction } from "../lib/rpc-utils";

const router: IRouter = Router();

function callbackFields(body: unknown): PPayFields {
  if (!body || typeof body !== "object" || Array.isArray(body)) return {};
  const fields: PPayFields = {};
  for (const [key, value] of Object.entries(body)) {
    if (
      typeof value === "string" ||
      typeof value === "number" ||
      value === null
    ) {
      fields[key] = value;
    }
  }
  return fields;
}

async function providerConfirmsCompletion(
  kind: "payin" | "payout",
  credential: NonNullable<ReturnType<typeof ppayCredentialForMerchant>>,
  merchantOrderNo: string,
  amount: number,
): Promise<boolean> {
  const path = kind === "payin" ? "/api/pay/query" : "/api/payout/query";
  const response = await ppayRequest(credential, path, {
    mchOrderNo: merchantOrderNo,
  });
  const data = response.data;
  if (!data || ppayProviderState(data) !== 2) return false;

  const confirmedOrderNo = data.mchOrderNo;
  if (
    confirmedOrderNo === undefined ||
    confirmedOrderNo === null ||
    String(confirmedOrderNo) !== merchantOrderNo
  ) {
    return false;
  }
  const confirmedAmount = data.amount;
  if (
    confirmedAmount === undefined ||
    confirmedAmount === null ||
    Number(confirmedAmount) !== amount
  ) {
    return false;
  }
  return true;
}

async function handleCallback(
  req: Request,
  res: Response,
  kind: "payin" | "payout",
) {
  const fields = callbackFields(req.body);
  const merchantNo = typeof fields.mchNo === "string" ? fields.mchNo : "";
  const appId = typeof fields.appId === "string" ? fields.appId : "";
  const sign = typeof fields.sign === "string" ? fields.sign : undefined;
  const merchantOrderNo =
    typeof fields.mchOrderNo === "string" ? fields.mchOrderNo : "";
  const credential = ppayCredentialForMerchant(merchantNo, appId);
  if (
    !credential ||
    !merchantOrderNo ||
    !verifyPPaySignature(
      Object.fromEntries(
        Object.entries(fields).filter(([key]) => key !== "sign"),
      ),
      credential.privateKey,
      sign,
    )
  ) {
    res.status(400).type("text/plain").send("fail");
    return;
  }

  const state = Number(fields.state);
  const amount = Number(fields.amount);
  if (!Number.isInteger(state) || !Number.isInteger(amount) || amount <= 0) {
    res.status(400).type("text/plain").send("fail");
    return;
  }
  if (
    state === 2 &&
    !(await providerConfirmsCompletion(kind, credential, merchantOrderNo, amount))
  ) {
    res.status(400).type("text/plain").send("fail");
    return;
  }
  const providerId =
    kind === "payin"
      ? typeof fields.payOrderId === "string"
        ? fields.payOrderId
        : null
      : typeof fields.transferId === "string"
        ? fields.transferId
        : null;
  const channelOrderNo =
    typeof fields.channelOrderNo === "string" ? fields.channelOrderNo : null;
  const voucher = typeof fields.voucher === "string" ? fields.voucher : null;
  const errorMessage =
    typeof fields.errMsg === "string" ? fields.errMsg.slice(0, 500) : null;

  let updated = false;
  if (kind === "payin") {
    updated = await inTransaction(async (client) => {
      const transaction = await client.query<{
        id: string;
        montant: number;
        termine: boolean | null;
        admin_reviewed_by: string | null;
      }>(
        `SELECT id, montant, termine, admin_reviewed_by
         FROM recharge
         WHERE ppay_merchant_order_no = $1
           AND upper(ppay_country_iso) = $2
           AND montant * 100 = $3
         FOR UPDATE`,
        [merchantOrderNo, credential.country.iso, amount],
      );
      const row = transaction.rows[0];
      if (!row || row.admin_reviewed_by !== null) return false;

      await client.query(
        `UPDATE recharge SET
           ppay_provider_order_id = coalesce($4, ppay_provider_order_id),
           ppay_state = $5,
           ppay_channel_order_no = coalesce($6, ppay_channel_order_no),
           ppay_error_message = CASE
             WHEN $5 = 2 THEN NULL
             ELSE coalesce($7, ppay_error_message)
           END,
           ppay_checked_at = now(),
           termine = CASE WHEN $5 = 2 THEN TRUE ELSE termine END,
           rejete = CASE
             WHEN $5 = 2 THEN FALSE
             WHEN $5 IN (3, 4, 5, 6) AND termine IS NOT TRUE THEN TRUE
             ELSE rejete
           END,
           traitement = CASE
             WHEN $5 = 2 OR $5 IN (3, 4, 5, 6) THEN FALSE
             ELSE traitement
           END
         WHERE ppay_merchant_order_no = $1
           AND upper(ppay_country_iso) = $2
           AND montant * 100 = $3`,
        [
          merchantOrderNo,
          credential.country.iso,
          amount,
          providerId,
          state,
          channelOrderNo,
          errorMessage,
        ],
      );

      if (state === 2 && row.termine !== true) {
        const balance = await applyBalanceDelta(client, row.id, Number(row.montant));
        if (balance === null) throw new Error("ppay_payin_user_not_found");
        await client.query(
          `UPDATE "user" SET tt_recharge = coalesce(tt_recharge, 0) + $1
           WHERE id = $2`,
          [row.montant, row.id],
        );
      }
      return true;
    });
  } else {
    const result = await pool.query(
      `UPDATE retrait SET
         ppay_provider_order_id = coalesce($4, ppay_provider_order_id),
         ppay_state = $5,
         ppay_channel_order_no = coalesce($6, ppay_channel_order_no),
         ppay_voucher = coalesce($7, ppay_voucher),
         ppay_error_message = coalesce($8, ppay_error_message),
         ppay_checked_at = now()
       WHERE ppay_merchant_order_no = $1
         AND upper(ppay_country_iso) = $2
         AND coalesce(montant_net, montant) * 100 = $3`,
      [
        merchantOrderNo,
        credential.country.iso,
        amount,
        providerId,
        state,
        channelOrderNo,
        voucher,
        errorMessage,
      ],
    );
    updated = Boolean(result.rowCount);
  }
  if (!updated) {
    res.status(400).type("text/plain").send("fail");
    return;
  }
  res.status(200).type("text/plain").send("success");
}

router.post("/ppay/callback/payin", async (req, res, next) => {
  try {
    await handleCallback(req, res, "payin");
  } catch (error) {
    next(error);
  }
});

router.post("/ppay/callback/payout", async (req, res, next) => {
  try {
    await handleCallback(req, res, "payout");
  } catch (error) {
    next(error);
  }
});

export default router;
