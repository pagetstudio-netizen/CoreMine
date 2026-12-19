import {
  createHash,
  createHmac,
  randomBytes,
  scrypt,
  timingSafeEqual,
} from "node:crypto";
const accessTokenLifetimeSeconds = 15 * 60;
const refreshTokenLifetimeDays = 30;
const passwordCost = 16_384;

export interface AccessClaims {
  sub: string;
  sid: string;
  iat: number;
  exp: number;
}

function signingSecret(): string {
  const secret = process.env.SESSION_SECRET;
  if (!secret || secret.length < 32) {
    throw new Error("SESSION_SECRET must contain at least 32 characters");
  }
  return secret;
}

function base64Url(value: Buffer | string): string {
  return Buffer.from(value).toString("base64url");
}

export function signAccessToken(accountId: string, sessionId: string): string {
  const now = Math.floor(Date.now() / 1000);
  const header = base64Url(JSON.stringify({ alg: "HS256", typ: "JWT" }));
  const payload = base64Url(
    JSON.stringify({
      aud: "authenticated",
      exp: now + accessTokenLifetimeSeconds,
      iat: now,
      iss: "coremine-replit",
      role: "authenticated",
      sid: sessionId,
      sub: accountId,
    }),
  );
  const unsigned = `${header}.${payload}`;
  const signature = createHmac("sha256", signingSecret())
    .update(unsigned)
    .digest("base64url");
  return `${unsigned}.${signature}`;
}

export function verifyAccessToken(token: string): AccessClaims | null {
  const [header, payload, signature, extra] = token.split(".");
  if (!header || !payload || !signature || extra) return null;
  const unsigned = `${header}.${payload}`;
  const expected = createHmac("sha256", signingSecret())
    .update(unsigned)
    .digest();
  let actual: Buffer;
  try {
    actual = Buffer.from(signature, "base64url");
  } catch {
    return null;
  }
  if (actual.length !== expected.length || !timingSafeEqual(actual, expected)) {
    return null;
  }
  try {
    const claims = JSON.parse(Buffer.from(payload, "base64url").toString()) as
      | AccessClaims
      | null;
    if (
      !claims ||
      typeof claims.sub !== "string" ||
      typeof claims.sid !== "string" ||
      typeof claims.exp !== "number" ||
      claims.exp <= Math.floor(Date.now() / 1000)
    ) {
      return null;
    }
    return claims;
  } catch {
    return null;
  }
}

export async function hashPassword(password: string): Promise<string> {
  const salt = randomBytes(16);
  const derived = await derivePassword(password, salt, 64, passwordCost);
  return `scrypt$${passwordCost}$${salt.toString("base64url")}$${derived.toString("base64url")}`;
}

export async function verifyPassword(
  password: string,
  encoded: string,
): Promise<boolean> {
  const [algorithm, costText, saltText, hashText] = encoded.split("$");
  const cost = Number(costText);
  if (
    algorithm !== "scrypt" ||
    !Number.isInteger(cost) ||
    cost < 2 ** 12 ||
    cost > 2 ** 18 ||
    !saltText ||
    !hashText
  ) {
    return false;
  }
  try {
    const salt = Buffer.from(saltText, "base64url");
    const expected = Buffer.from(hashText, "base64url");
    if (salt.length < 16 || expected.length !== 64) return false;
    const actual = await derivePassword(password, salt, expected.length, cost);
    return timingSafeEqual(actual, expected);
  } catch {
    return false;
  }
}

function derivePassword(
  password: string,
  salt: Buffer,
  length: number,
  cost: number,
): Promise<Buffer> {
  return new Promise((resolve, reject) => {
    scrypt(
      password,
      salt,
      length,
      { N: cost, r: 8, p: 1, maxmem: 64 * 1024 * 1024 },
      (error, key) => (error ? reject(error) : resolve(key as Buffer)),
    );
  });
}

export function createRefreshToken(): string {
  return randomBytes(48).toString("base64url");
}

export function hashRefreshToken(token: string): string {
  return createHash("sha256").update(token).digest("hex");
}

export function refreshExpiresAt(): Date {
  const expires = new Date();
  expires.setDate(expires.getDate() + refreshTokenLifetimeDays);
  return expires;
}

export function bearerToken(header: string | undefined): string | null {
  const match = header?.match(/^Bearer\s+(.+)$/i);
  return match?.[1] ?? null;
}
