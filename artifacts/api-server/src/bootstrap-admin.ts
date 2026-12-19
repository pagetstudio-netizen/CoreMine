import { pool } from "@workspace/db";
import { seedDefaultCountryCatalog } from "./lib/default-country-catalog";

async function main() {
  const phone = process.argv
    .slice(2)
    .find((argument) => argument !== "--")
    ?.replace(/\D/g, "");
  if (!phone || phone.length < 6 || phone.length > 15) {
    throw new Error("Usage: pnpm --filter @workspace/api-server run bootstrap-admin -- <phone>");
  }

  const client = await pool.connect();
  try {
    await client.query("BEGIN");
    const admins = await client.query("SELECT 1 FROM balance_admins LIMIT 1");
    if (admins.rowCount) {
      throw new Error("An administrator already exists; bootstrap is one-time only.");
    }
    const account = await client.query<{ id: string }>(
      "SELECT id FROM auth_accounts WHERE phone = $1",
      [phone],
    );
    if (!account.rows[0]) {
      throw new Error("No account exists for this phone. Register and finish the profile first.");
    }
    const profile = await client.query(
      'UPDATE "user" SET role = \'admin\' WHERE id = $1 RETURNING id',
      [account.rows[0].id],
    );
    if (!profile.rowCount) {
      throw new Error("The account has no completed profile yet. Finish registration first.");
    }
    await client.query(
      "INSERT INTO balance_admins (user_id) VALUES ($1)",
      [account.rows[0].id],
    );
    await client.query(
      "INSERT INTO withdrawal_settings (id, enabled) VALUES (true, true) ON CONFLICT (id) DO NOTHING",
    );
    await seedDefaultCountryCatalog(client);
    await client.query("COMMIT");
    console.log("Initial administrator enabled. Sign in and set the admin access code.");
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
