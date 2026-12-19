import { Router, type IRouter, type Request, type Response } from "express";
import { pool } from "@workspace/db";
import {
  ppayCredentialForMerchant,
  verifyPPaySignature,
  type PPayFields,
} from "../lib/ppay";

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
  const table = kind === "payin" ? "recharge" : "retrait";
  const amountCheck =
    kind === "payin"
      ? "montant * 100 = $3"
      : "coalesce(montant_net, montant) * 100 = $3";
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

  const result =
    kind === "withdrawal"
      ? await pool.query(
          `UPDATE ${table} SET
             ppay_provider_order_id = coalesce($4, ppay_provider_order_id),
             ppay_state = $5,
             ppay_channel_order_no = coalesce($6, ppay_channel_order_no),
             ppay_voucher = coalesce($7, ppay_voucher),
             ppay_error_message = coalesce($8, ppay_error_message),
             ppay_checked_at = now()
           WHERE ppay_merchant_order_no = $1
             AND upper(ppay_country_iso) = $2
             AND ${amountCheck}`,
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
        )
      : await pool.query(
          `UPDATE ${table} SET
             ppay_provider_order_id = coalesce($4, ppay_provider_order_id),
             ppay_state = $5,
             ppay_channel_order_no = coalesce($6, ppay_channel_order_no),
             ppay_error_message = coalesce($7, ppay_error_message),
             ppay_checked_at = now()
           WHERE ppay_merchant_order_no = $1
             AND upper(ppay_country_iso) = $2
             AND ${amountCheck}`,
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
  if (!result.rowCount) {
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
