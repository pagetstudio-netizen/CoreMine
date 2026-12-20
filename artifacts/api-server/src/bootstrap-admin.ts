import { randomInt } from "node:crypto";
import { pool } from "@workspace/db";
import { hashPassword } from "./lib/security";
import { seedDefaultCountryCatalog } from "./lib/default-country-catalog";

interface InitialAdminConfig {
  phone: string;
  countryIdentifier: string;
  password: string;
  pin: string;
}

function initialAdminConfig(): InitialAdminConfig {
  const phone = process.env.INITIAL_ADMIN_PHONE?.replace(/\D/g, "") ?? "";
  const countryIdentifier = process.env.INITIAL_ADMIN_COUNTRY_ISO?.trim() ?? "";
  const password = process.env.INITIAL_ADMIN_PASSWORD ?? "";
  const pin = process.env.INITIAL_ADMIN_PIN?.trim() ?? "";

  if (phone.length < 6 || phone.length > 15) {
    throw new Error("INITIAL_ADMIN_PHONE must be a local phone number with 6 to 15 digits.");
  }
  if (!countryIdentifier || countryIdentifier.length > 80) {
    throw new Error("INITIAL_ADMIN_COUNTRY_ISO must identify an enabled country.");
  }
  if (password.length < 12) {
    throw new Error("INITIAL_ADMIN_PASSWORD must contain at least 12 characters.");
  }
  if (!/^\d{6}$/.test(pin)) {
    throw new Error("INITIAL_ADMIN_PIN must contain exactly 6 digits.");
  }

  return { phone, countryIdentifier, password, pin };
}

function invitationCode(): string {
  return `1${randomInt(0, 10_000_000_000).toString().padStart(10, "0")}`;
}

function normalizedCountryName(value: string): string {
  return value
    .normalize("NFKD")
    .replace(/\p{Diacritic}/gu, "")
    .toLowerCase()
    .replace(/[^a-z0-9]/g, "");
}

async function main() {
  const config = initialAdminConfig();
  const passwordHash = await hashPassword(config.password);
  const pinHash = await hashPassword(config.pin);

  const client = await pool.connect();
  try {
    await client.query("BEGIN");
    await client.query("LOCK TABLE balance_admins IN EXCLUSIVE MODE");
    const admins = await client.query("SELECT 1 FROM balance_admins LIMIT 1");
    if (admins.rowCount) {
      throw new Error("An administrator already exists; bootstrap is one-time only.");
    }
    const existingAccount = await client.query(
      "SELECT 1 FROM auth_accounts WHERE phone = $1",
      [config.phone],
    );
    if (existingAccount.rowCount) {
      throw new Error("An account already uses INITIAL_ADMIN_PHONE; bootstrap will not change it.");
    }

    await seedDefaultCountryCatalog(client);
    const countries = await client.query<{
      indicatif: string | null;
      code_iso: string | null;
      nom: string | null;
    }>(
      `SELECT indicatif, code_iso, nom FROM pays
       WHERE disponibilite IS TRUE`,
    );
    const countryDigits = config.countryIdentifier.replace(/\D/g, "");
    const countryIsCallingCode = /^\+?[\d\s().-]+$/.test(
      config.countryIdentifier,
    );
    const country = countries.rows.find((candidate) => {
      const matchesIso =
        candidate.code_iso?.toUpperCase() ===
        config.countryIdentifier.toUpperCase();
      const matchesCallingCode =
        countryIsCallingCode &&
        countryDigits.length > 0 &&
        candidate.indicatif?.replace(/\D/g, "") === countryDigits;
      const matchesName =
        Boolean(candidate.nom) &&
        normalizedCountryName(candidate.nom!) ===
          normalizedCountryName(config.countryIdentifier);
      return matchesIso || matchesCallingCode || matchesName;
    });
    if (!country?.indicatif) {
      throw new Error("INITIAL_ADMIN_COUNTRY_ISO must match an enabled country by ISO code, calling code, or name.");
    }

    const account = await client.query<{ id: string }>(
      `INSERT INTO auth_accounts (phone, password_hash)
       VALUES ($1, $2)
       RETURNING id`,
      [config.phone, passwordHash],
    );
    const accountId = account.rows[0].id;
    const email = `${config.phone}@gmail.com`;
    await client.query(
      `INSERT INTO "user" (
         id, email, code_invitation, pays, whatsapp, telephone, role,
         is_banned, revenu_auj, revenu_auj_jour
       ) VALUES (
         $1, $2, $3, $4, $5, $5, 'admin', false, 0,
         (now() AT TIME ZONE 'Africa/Lagos')::date
       )`,
      [
        accountId,
        email,
        invitationCode(),
        country.indicatif,
        config.phone,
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
      [accountId],
    );
    await client.query(
      "INSERT INTO balance_admins (user_id) VALUES ($1)",
      [accountId],
    );
    await client.query(
      "INSERT INTO admin_access_codes (user_id, code_hash) VALUES ($1, $2)",
      [accountId, pinHash],
    );
    await client.query(
      "INSERT INTO withdrawal_settings (id, enabled) VALUES (true, true) ON CONFLICT (id) DO NOTHING",
    );
    await client.query("COMMIT");
    console.log("Initial administrator created. Sign in with the configured phone and password.");
  } catch (error) {
    await client.query("ROLLBACK");
    throw error;
  } finally {
    client.release();
  }
}

main()
  .catch((error: unknown) => {
    console.error(error instanceof Error ? error.message : "Admin bootstrap failed.");
    process.exitCode = 1;
  })
  .finally(async () => {
    await pool.end();
  });
