import { pool } from "@workspace/db";
import { seedDefaultCountryCatalog } from "./lib/default-country-catalog";

async function main() {
  const client = await pool.connect();
  try {
    await client.query("BEGIN");
    const result = await seedDefaultCountryCatalog(client);
    await client.query("COMMIT");
    console.log(
      result.seeded
        ? "Default countries and operators added."
        : "Country catalog already contains data; no changes made.",
    );
  } catch (error) {
    await client.query("ROLLBACK");
    throw error;
  } finally {
    client.release();
  }
}

main()
  .catch((error: unknown) => {
    console.error(error instanceof Error ? error.message : "Country seeding failed.");
    process.exitCode = 1;
  })
  .finally(async () => {
    await pool.end();
  });
