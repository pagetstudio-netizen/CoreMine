import { createHash, randomUUID, timingSafeEqual } from "node:crypto";

export type PPayFields = Record<string, string | number | null | undefined>;

export interface PPayCountry {
  iso: "TG" | "BJ" | "CI" | "CM";
  currency: "XOF" | "XAF";
  payinWayCode: string;
}

export interface PPayCredentials {
  country: PPayCountry;
  merchantNo: string;
  appId: string;
  privateKey: string;
}

export interface PPayResponse {
  code: number;
  msg?: string;
  sign?: string;
  data?: Record<string, unknown>;
}

const countries: PPayCountry[] = [
  { iso: "TG", currency: "XOF", payinWayCode: "710" },
  { iso: "BJ", currency: "XOF", payinWayCode: "850" },
  { iso: "CI", currency: "XOF", payinWayCode: "837" },
  { iso: "CM", currency: "XAF", payinWayCode: "890" },
];

const apiBase = "https://pay.ppaypros.com";

export function ppayCountry(iso: string | null | undefined): PPayCountry {
  const country = countries.find((entry) => entry.iso === iso?.toUpperCase());
  if (!country) throw new Error("ppay_country_not_supported");
  return country;
}

export function ppayCustomerPhone(
  iso: string,
  value: string | null | undefined,
): string {
  const country = ppayCountry(iso);
  const phone = value?.replace(/\D/g, "") ?? "";
  const valid = {
    TG: /^\d{8}$/.test(phone),
    BJ: /^01\d{8}$/.test(phone),
    CI: /^0\d{9}$/.test(phone),
    CM: /^(?:[1-9]\d{8}|0\d{9})$/.test(phone),
  }[country.iso];
  if (!valid) {
    throw new Error(`ppay_customer_phone_invalid_${country.iso.toLowerCase()}`);
  }
  return phone;
}

export function ppayCredentials(iso: string): PPayCredentials {
  const country = ppayCountry(iso);
  const prefix = `PPAY_${country.iso}_`;
  const merchantNo = process.env[`${prefix}MCH_NO`]?.trim() ?? "";
  const appId = process.env[`${prefix}APP_ID`]?.trim() ?? "";
  const privateKey = process.env[`${prefix}PRIVATE_KEY`]?.trim() ?? "";
  if (!merchantNo || !appId || !privateKey) {
    throw new Error(`ppay_credentials_missing_${country.iso.toLowerCase()}`);
  }
  return { country, merchantNo, appId, privateKey };
}

export function ppayCredentialForMerchant(
  merchantNo: string,
  appId: string,
): PPayCredentials | null {
  for (const country of countries) {
    const prefix = `PPAY_${country.iso}_`;
    const configuredMerchant = process.env[`${prefix}MCH_NO`]?.trim();
    const configuredAppId = process.env[`${prefix}APP_ID`]?.trim();
    const privateKey = process.env[`${prefix}PRIVATE_KEY`]?.trim();
    if (
      configuredMerchant === merchantNo &&
      configuredAppId === appId &&
      privateKey
    ) {
      return {
        country,
        merchantNo: configuredMerchant,
        appId: configuredAppId,
        privateKey,
      };
    }
  }
  return null;
}

export function ppayMerchantOrderNo(): string {
  return randomUUID().replaceAll("-", "");
}

export function signPPayFields(
  fields: PPayFields,
  privateKey: string,
): string {
  const pairs = Object.entries(fields)
    .filter(([, value]) => value !== null && value !== undefined && value !== "")
    .sort(([left], [right]) => (left < right ? -1 : left > right ? 1 : 0))
    .map(([key, value]) => `${key}=${String(value)}`);
  return createHash("md5")
    .update(`${pairs.join("&")}&key=${privateKey}`, "utf8")
    .digest("hex")
    .toUpperCase();
}

export function verifyPPaySignature(
  fields: PPayFields,
  privateKey: string,
  received: string | undefined,
): boolean {
  if (!received || !/^[A-Fa-f0-9]{32}$/.test(received)) return false;
  const expected = Buffer.from(signPPayFields(fields, privateKey), "ascii");
  const actual = Buffer.from(received.toUpperCase(), "ascii");
  return actual.length === expected.length && timingSafeEqual(actual, expected);
}

export function ppayCallbackUrl(kind: "payin" | "payout"): string | null {
  const base = process.env.PPAY_NOTIFY_BASE_URL?.trim().replace(/\/+$/, "");
  return base ? `${base}/api/ppay/callback/${kind}` : null;
}

function parseData(data: unknown): Record<string, unknown> | undefined {
  if (data && typeof data === "object" && !Array.isArray(data)) {
    return data as Record<string, unknown>;
  }
  if (typeof data === "string") {
    try {
      const parsed: unknown = JSON.parse(data);
      if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
        return parsed as Record<string, unknown>;
      }
    } catch {
      return undefined;
    }
  }
  return undefined;
}

export async function ppayRequest(
  credentials: PPayCredentials,
  path: string,
  fields: PPayFields,
): Promise<PPayResponse> {
  const requestFields: PPayFields = {
    ...fields,
    mchNo: credentials.merchantNo,
    appId: credentials.appId,
  };
  requestFields.sign = signPPayFields(requestFields, credentials.privateKey);
  let response: Response;
  try {
    response = await fetch(`${apiBase}${path}`, {
      method: "POST",
      headers: { "content-type": "application/json; charset=utf-8" },
      body: JSON.stringify(requestFields),
      signal: AbortSignal.timeout(20_000),
    });
  } catch {
    throw new Error("ppay_provider_unreachable");
  }
  if (!response.ok) throw new Error("ppay_provider_http_error");

  let raw: unknown;
  try {
    raw = await response.json();
  } catch {
    throw new Error("ppay_invalid_provider_response");
  }
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
    throw new Error("ppay_invalid_provider_response");
  }
  const body = raw as Record<string, unknown>;
  const code = Number(body.code);
  const data = parseData(body.data);
  const sign = typeof body.sign === "string" ? body.sign : undefined;
  if (
    data &&
    Object.keys(data).length > 0 &&
    !verifyPPaySignature(data as PPayFields, credentials.privateKey, sign)
  ) {
    throw new Error("ppay_invalid_provider_signature");
  }
  if (!Number.isInteger(code)) throw new Error("ppay_invalid_provider_response");
  if (code !== 0) {
    const msg =
      typeof body.msg === "string" && body.msg.length <= 128
        ? body.msg
        : "provider_request_failed";
    throw new Error(`ppay_provider_error:${msg}`);
  }
  return {
    code,
    ...(typeof body.msg === "string" ? { msg: body.msg } : {}),
    ...(sign ? { sign } : {}),
    ...(data ? { data } : {}),
  };
}

export function ppayProviderState(data: Record<string, unknown>): number | null {
  const state = Number(data.state ?? data.orderState);
  return Number.isInteger(state) ? state : null;
}

export function ppayPayoutAccountCode(
  countryIso: string,
  operator: string,
): string {
  const country = countryIso.trim().toUpperCase();
  const normalized = operator.trim().toLowerCase();
  if (country === "CI" && normalized.includes("wave")) return "6";
  if (country === "BJ") return "Bank";
  if (country === "CM") {
    if (normalized.includes("orange")) return "ORANGE";
    if (normalized.includes("mtn")) return "MTN";
    throw new Error("ppay_operator_mapping_missing");
  }
  if (country === "TG") {
    const isSupportedTogoWallet =
      normalized.includes("flooz") ||
      normalized.includes("t-money") ||
      normalized.includes("tmoney") ||
      normalized.includes("yas");
    if (isSupportedTogoWallet) return "bank";
    throw new Error("ppay_operator_mapping_missing");
  }
  throw new Error("ppay_operator_mapping_missing");
}

export function ppayConfiguredCountries(): Array<{
  iso: PPayCountry["iso"];
  configured: boolean;
}> {
  return countries.map(({ iso }) => {
    const prefix = `PPAY_${iso}_`;
    return {
      iso,
      configured: Boolean(
        process.env[`${prefix}MCH_NO`]?.trim() &&
          process.env[`${prefix}APP_ID`]?.trim() &&
          process.env[`${prefix}PRIVATE_KEY`]?.trim(),
      ),
    };
  });
}
