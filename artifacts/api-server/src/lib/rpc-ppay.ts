import { pool } from "@workspace/db";
import type { AuthenticatedUser } from "../middlewares/auth";
import {
  requireAdmin,
  recordAdminAction,
  RpcError,
  stringArg,
} from "./rpc-utils";
import {
  ppayCallbackUrl,
  ppayConfiguredCountries,
  ppayCredentials,
  ppayCustomerPhone,
  ppayMerchantOrderNo,
  ppayPayoutAccountCode,
  ppayProviderState,
  ppayRequest,
  type PPayResponse,
} from "./ppay";

type Args = Record<string, unknown>;
type RpcHandler = (
  args: Args,
  user: AuthenticatedUser | undefined,
) => Promise<unknown>;
type TransactionKind = "deposit" | "withdrawal";

interface PPayTransactionRow {
  num: number;
  id: string;
  montant: number;
  montant_net: number | null;
  reseau: string | null;
  methode: string | null;
  adresse: string | null;
  ppay_country_iso: string | null;
  ppay_merchant_order_no: string | null;
  ppay_provider_order_id: string | null;
  ppay_state: number | null;
  ppay_submitted_at: Date | null;
  ppay_pay_data: string | null;
  email: string | null;
  telephone: string | null;
  whatsapp: string | null;
  auth_phone: string;
  account_name: string | null;
  account_number: string | null;
  account_operator: string | null;
  currency_symbol: string | null;
  country_iso: string | null;
}

function stringValue(value: unknown): string {
  return typeof value === "string" ? value.trim() : "";
}

function positiveInteger(args: Args, key: string): number {
  const value = Number(args[key]);
  if (!Number.isInteger(value) || value <= 0) {
    throw new RpcError(`invalid_${key}`, 400, "22023");
  }
  return value;
}

function digits(value: string): string {
  return value.replace(/\D/g, "");
}

async function loadTransaction(
  kind: TransactionKind,
  num: number,
): Promise<PPayTransactionRow | undefined> {
  const table = kind === "deposit" ? "recharge" : "retrait";
  const result = await pool.query<PPayTransactionRow>(
    `SELECT transaction.num, transaction.id, transaction.montant,
       ${kind === "withdrawal" ? "transaction.montant_net" : "NULL::integer AS montant_net"},
       ${kind === "deposit" ? "transaction.reseau" : "NULL::text AS reseau"},
       ${kind === "withdrawal" ? "transaction.methode" : "NULL::text AS methode"},
       ${kind === "withdrawal" ? "transaction.adresse" : "NULL::text AS adresse"},
       transaction.ppay_country_iso, transaction.ppay_merchant_order_no,
       transaction.ppay_provider_order_id, transaction.ppay_state,
        transaction.ppay_submitted_at,
        ${kind === "deposit" ? "transaction.ppay_pay_data" : "NULL::text AS ppay_pay_data"},
        profile.email, profile.telephone,
       profile.whatsapp, account.phone AS auth_phone, card.nom_client AS account_name,
       card.numero AS account_number, card.methode AS account_operator,
       country.symbole_devise AS currency_symbol,
       country.code_iso AS country_iso
     FROM ${table} AS transaction
     JOIN "user" AS profile ON profile.id = transaction.id
     JOIN auth_accounts AS account ON account.id = transaction.id
     LEFT JOIN bankcard AS card ON card.id = transaction.id
     LEFT JOIN pays AS country ON country.indicatif = profile.pays
     WHERE transaction.num = $1
     LIMIT 1`,
    [num],
  );
  return result.rows[0];
}

function transactionKind(value: string | null): TransactionKind {
  if (value === "deposit" || value === "withdrawal") return value;
  throw new RpcError("invalid_ppay_transaction_type", 400, "22023");
}

function ppayStateOrNull(response: PPayResponse): number | null {
  return response.data ? ppayProviderState(response.data) : null;
}

function stateLabel(state: number | null): string {
  switch (state) {
    case 2:
      return "paid";
    case 3:
    case 4:
    case 5:
    case 6:
      return "failed";
    case 7:
      return "processing";
    case 0:
    case 1:
      return "pending";
    default:
      return "unknown";
  }
}

async function saveProviderResponse(
  kind: TransactionKind,
  num: number,
  response: PPayResponse,
  checked: boolean,
): Promise<void> {
  const data = response.data ?? {};
  const state = ppayStateOrNull(response);
  if (kind === "deposit") {
    await pool.query(
      `UPDATE recharge SET
         ppay_provider_order_id = coalesce($2, ppay_provider_order_id),
         ppay_state = coalesce($3, ppay_state),
         ppay_pay_data_type = coalesce($4, ppay_pay_data_type),
         ppay_pay_data = coalesce($5, ppay_pay_data),
         ppay_channel_order_no = coalesce($6, ppay_channel_order_no),
         ppay_error_message = coalesce($7, ppay_error_message),
         ppay_checked_at = CASE WHEN $8 THEN now() ELSE ppay_checked_at END
       WHERE num = $1`,
      [
        num,
        stringValue(data.payOrderId) || null,
        state,
        stringValue(data.payDataType) || null,
        stringValue(data.payData) || null,
        stringValue(data.channelOrderNo) || null,
        stringValue(data.errMsg) || null,
        checked,
      ],
    );
    return;
  }

  await pool.query(
    `UPDATE retrait SET
       ppay_provider_order_id = coalesce($2, ppay_provider_order_id),
       ppay_state = coalesce($3, ppay_state),
       ppay_channel_order_no = coalesce($4, ppay_channel_order_no),
       ppay_voucher = coalesce($5, ppay_voucher),
       ppay_error_message = coalesce($6, ppay_error_message),
       ppay_checked_at = CASE WHEN $7 THEN now() ELSE ppay_checked_at END
     WHERE num = $1`,
    [
      num,
      stringValue(data.transferId) || null,
      state,
      stringValue(data.channelOrderNo) || null,
      stringValue(data.voucher) || null,
      stringValue(data.errMsg) || null,
      checked,
    ],
  );
}

async function sendDeposit(row: PPayTransactionRow, num: number) {
  const iso = row.ppay_country_iso ?? row.country_iso ?? "";
  const credentials = ppayCredentials(iso);
  let phone: string;
  try {
    phone = ppayCustomerPhone(iso, row.auth_phone);
  } catch {
    throw new RpcError(
      `ppay_customer_phone_invalid_${iso.toLowerCase()}`,
      400,
      "22023",
    );
  }
  const email = stringValue(row.email);
  const merchantOrderNo = ppayMerchantOrderNo();
  const notifyUrl = ppayCallbackUrl("payin");
  const fields = {
    mchOrderNo: merchantOrderNo,
    amount: row.montant * 100,
    customerName: row.account_name || "CoreMine Customer",
    customerEmail: email || `${phone}@coremine.invalid`,
    customerPhone: phone,
    wayCode: credentials.country.payinWayCode,
    ...(iso === "CI" ? { extParam: phone } : {}),
    ...(notifyUrl ? { notifyUrl } : {}),
  };
  const reserved = await pool.query(
    `UPDATE recharge SET ppay_country_iso = $2, ppay_merchant_order_no = $3,
       ppay_submitted_at = now(), ppay_error_message = NULL
     WHERE num = $1 AND ppay_merchant_order_no IS NULL`,
    [num, iso, merchantOrderNo],
  );
  if (!reserved.rowCount) {
    throw new RpcError("ppay_order_already_created_check_status", 409, "P0001");
  }
  const response = await ppayRequest(credentials, "/api/pay/pay", fields);
  await saveProviderResponse("deposit", num, response, false);
  return {
    merchant_order_no: merchantOrderNo,
    provider_order_id: stringValue(response.data?.payOrderId) || null,
    state: ppayStateOrNull(response),
    status: stateLabel(ppayStateOrNull(response)),
    pay_data_type: stringValue(response.data?.payDataType) || null,
    pay_data: stringValue(response.data?.payData) || null,
  };
}

async function sendWithdrawal(row: PPayTransactionRow, num: number) {
  const iso = row.ppay_country_iso ?? row.country_iso ?? "";
  const credentials = ppayCredentials(iso);
  const phone = digits(row.telephone || row.whatsapp || row.auth_phone);
  const accountNo = stringValue(row.account_number || row.adresse);
  const accountName = stringValue(row.account_name);
  const operator = stringValue(row.account_operator || row.methode);
  if (!phone || !accountNo || !accountName || !operator) {
    throw new RpcError("ppay_withdrawal_account_incomplete", 400, "22023");
  }
  if (
    iso === "CI" &&
    operator.toLowerCase().includes("wave") &&
    !/^7\d{8}$/.test(digits(accountNo))
  ) {
    throw new RpcError("ppay_civ_wave_account_invalid", 400, "22023");
  }
  let accountCode: string;
  try {
    accountCode = ppayPayoutAccountCode(iso, operator);
  } catch (error) {
    throw new RpcError(
      error instanceof Error ? error.message : "ppay_operator_mapping_missing",
      400,
      "22023",
    );
  }
  const amount = row.montant_net ?? row.montant;
  if (!amount || amount <= 0) {
    throw new RpcError("ppay_withdrawal_amount_invalid", 400, "22023");
  }
  const merchantOrderNo = ppayMerchantOrderNo();
  const notifyUrl = ppayCallbackUrl("payout");
  const fields = {
    mchOrderNo: merchantOrderNo,
    amount: amount * 100,
    entryType: "BANK_CARD",
    accountNo,
    accountCode,
    accountName,
    accountEmail: row.email || `${phone}@coremine.invalid`,
    accountPhone: phone,
    ...(notifyUrl ? { notifyUrl } : {}),
  };
  const reserved = await pool.query(
    `UPDATE retrait SET ppay_country_iso = $2, ppay_merchant_order_no = $3,
       ppay_submitted_at = now(), ppay_error_message = NULL
     WHERE num = $1 AND ppay_merchant_order_no IS NULL`,
    [num, iso, merchantOrderNo],
  );
  if (!reserved.rowCount) {
    throw new RpcError("ppay_order_already_created_check_status", 409, "P0001");
  }
  const response = await ppayRequest(credentials, "/api/payout/pay", fields);
  await saveProviderResponse("withdrawal", num, response, false);
  return {
    merchant_order_no: merchantOrderNo,
    provider_order_id: stringValue(response.data?.transferId) || null,
    state: ppayStateOrNull(response),
    status: stateLabel(ppayStateOrNull(response)),
  };
}

async function submitOrder(args: Args, user: AuthenticatedUser | undefined) {
  const actor = await requireAdmin(pool, user, true);
  const kind = transactionKind(stringArg(args, "p_type"));
  const num = positiveInteger(args, "p_num");
  const row = await loadTransaction(kind, num);
  if (!row) throw new RpcError("ppay_transaction_not_found", 404, "P0002");
  if (row.ppay_merchant_order_no) {
    throw new RpcError("ppay_order_already_created_check_status", 409, "P0001");
  }
  if (kind === "deposit" && row.reseau !== "PPay") {
    throw new RpcError("ppay_only_supports_ppay_deposits", 400, "22023");
  }
  const terminal = await pool.query<{ termine: boolean; rejete: boolean }>(
    `SELECT termine, rejete FROM ${kind === "deposit" ? "recharge" : "retrait"}
     WHERE num = $1`,
    [num],
  );
  if (terminal.rows[0]?.termine || terminal.rows[0]?.rejete) {
    throw new RpcError("ppay_transaction_already_reviewed", 409, "P0001");
  }
  try {
    const result =
      kind === "deposit"
        ? await sendDeposit(row, num)
        : await sendWithdrawal(row, num);
    await recordAdminAction(
      pool,
      actor.id,
      row.id,
      `ppay_${kind}_submitted`,
      { num, merchant_order_no: result.merchant_order_no },
    );
    return result;
  } catch (error) {
    if (error instanceof RpcError) throw error;
    const message =
      error instanceof Error ? error.message : "ppay_provider_request_failed";
    await pool.query(
      `UPDATE ${kind === "deposit" ? "recharge" : "retrait"}
       SET ppay_error_message = $2, ppay_checked_at = now()
       WHERE num = $1 AND ppay_merchant_order_no IS NOT NULL`,
      [num, message.slice(0, 500)],
    );
    throw new RpcError(message, 502, "P0001");
  }
}

export async function submitUserPPayDeposit(
  num: number,
  ownerId: string,
): Promise<void> {
  const row = await loadTransaction("deposit", num);
  if (!row || row.id !== ownerId) {
    throw new RpcError("ppay_transaction_not_found", 404, "P0002");
  }
  if (row.reseau !== "PPay") {
    throw new RpcError("ppay_only_supports_ppay_deposits", 400, "22023");
  }

  const terminal = await pool.query<{ termine: boolean; rejete: boolean }>(
    `SELECT termine, rejete FROM recharge WHERE num = $1 AND id = $2`,
    [num, ownerId],
  );
  if (!terminal.rows[0]) {
    throw new RpcError("ppay_transaction_not_found", 404, "P0002");
  }
  if (terminal.rows[0].termine || terminal.rows[0].rejete) {
    throw new RpcError("ppay_transaction_already_reviewed", 409, "P0001");
  }

  // Retries for the same request must not create a second PPay order.
  // If the first provider response was interrupted, query the saved order.
  if (row.ppay_merchant_order_no) {
    if (row.ppay_pay_data || row.ppay_provider_order_id || row.ppay_state !== null) {
      return;
    }
    try {
      const iso = row.ppay_country_iso ?? row.country_iso ?? "";
      const response = await ppayRequest(
        ppayCredentials(iso),
        "/api/pay/query",
        { mchOrderNo: row.ppay_merchant_order_no },
      );
      await saveProviderResponse("deposit", num, response, true);
      return;
    } catch (error) {
      if (error instanceof RpcError) throw error;
      const message =
        error instanceof Error ? error.message : "ppay_provider_request_failed";
      await pool.query(
        `UPDATE recharge SET ppay_error_message = $3, ppay_checked_at = now()
         WHERE num = $1 AND id = $2`,
        [num, ownerId, message.slice(0, 500)],
      );
      throw new RpcError(message, 502, "P0001");
    }
  }

  try {
    await sendDeposit(row, num);
  } catch (error) {
    if (error instanceof RpcError) throw error;
    const message =
      error instanceof Error ? error.message : "ppay_provider_request_failed";
    await pool.query(
      `UPDATE recharge SET ppay_error_message = $3, ppay_checked_at = now()
       WHERE num = $1 AND id = $2 AND ppay_merchant_order_no IS NOT NULL`,
      [num, ownerId, message.slice(0, 500)],
    );
    throw new RpcError(message, 502, "P0001");
  }
}

async function queryOrder(args: Args, user: AuthenticatedUser | undefined) {
  await requireAdmin(pool, user, true);
  const kind = transactionKind(stringArg(args, "p_type"));
  const num = positiveInteger(args, "p_num");
  const row = await loadTransaction(kind, num);
  if (!row) throw new RpcError("ppay_transaction_not_found", 404, "P0002");
  const merchantOrderNo = row.ppay_merchant_order_no;
  if (!merchantOrderNo) {
    throw new RpcError("ppay_order_not_submitted", 400, "P0001");
  }
  const credentials = ppayCredentials(
    row.ppay_country_iso ?? row.country_iso ?? "",
  );
  const path =
    kind === "deposit" ? "/api/pay/query" : "/api/payout/query";
  const response = await ppayRequest(credentials, path, { mchOrderNo: merchantOrderNo });
  await saveProviderResponse(kind, num, response, true);
  return {
    merchant_order_no: merchantOrderNo,
    provider_order_id:
      stringValue(response.data?.payOrderId) ||
      stringValue(response.data?.transferId) ||
      null,
    state: ppayStateOrNull(response),
    status: stateLabel(ppayStateOrNull(response)),
    error_message: stringValue(response.data?.errMsg) || null,
    voucher: stringValue(response.data?.voucher) || null,
  };
}

async function countryBalances(
  _args: Args,
  user: AuthenticatedUser | undefined,
) {
  await requireAdmin(pool, user, true);
  const configured = new Map(
    ppayConfiguredCountries().map(
      (country): [string, boolean] => [country.iso, country.configured],
    ),
  );
  const result = await pool.query<{
    code_iso: string;
    nom: string;
    symbole_devise: string | null;
  }>(
    `SELECT code_iso, nom, symbole_devise
     FROM pays
     WHERE upper(code_iso) IN ('TG', 'BJ', 'CI', 'CM')
     ORDER BY nom`,
  );
  return Promise.all(
    result.rows.map(async (country) => {
      const iso = country.code_iso.toUpperCase();
      if (!configured.get(iso)) {
        return {
          country_iso: iso,
          country_name: country.nom,
          currency_symbol: country.symbole_devise,
          configured: false,
          status: "not_configured",
        };
      }
      try {
        const credentials = ppayCredentials(iso);
        const response = await ppayRequest(
          credentials,
          "/api/payout/balance",
          {},
        );
        const data = response.data ?? {};
        return {
          country_iso: iso,
          country_name: country.nom,
          currency_symbol: country.symbole_devise,
          configured: true,
          status: "available",
          collection_balance: Number(data.balance ?? 0) / 100,
          payout_balance: Number(data.payoutBalance ?? 0) / 100,
          frozen_balance: Number(data.agentBalance ?? 0) / 100,
          checked_at: new Date().toISOString(),
        };
      } catch {
        return {
          country_iso: iso,
          country_name: country.nom,
          currency_symbol: country.symbole_devise,
          configured: true,
          status: "unavailable",
        };
      }
    }),
  );
}

export const ppayAdminRpcHandlers: Record<string, RpcHandler> = {
  admin_ppay_submit_order: submitOrder,
  admin_ppay_query_order: queryOrder,
  admin_ppay_country_balances: countryBalances,
};
