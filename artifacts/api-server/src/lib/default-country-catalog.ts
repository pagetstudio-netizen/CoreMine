import type { QueryRunner } from "./rpc-utils";

const defaultCatalog = [
  {
    name: "Togo",
    code: "TG",
    callingCode: "+228",
    currencyCode: "XOF",
    currencySymbol: "FCFA",
    operators: ["TMoney (Yas)", "Flooz (Moov)"],
  },
  {
    name: "Bénin",
    code: "BJ",
    callingCode: "+229",
    currencyCode: "XOF",
    currencySymbol: "FCFA",
    operators: ["MTN MoMo", "Moov Money"],
  },
  {
    name: "Côte d’Ivoire",
    code: "CI",
    callingCode: "+225",
    currencyCode: "XOF",
    currencySymbol: "FCFA",
    operators: ["Wave"],
  },
  {
    name: "Cameroun",
    code: "CM",
    callingCode: "+237",
    currencyCode: "XAF",
    currencySymbol: "FCFA",
    operators: ["MTN MoMo", "Orange Money"],
  },
];

export async function seedDefaultCountryCatalog(client: QueryRunner) {
  await client.query("SELECT pg_advisory_xact_lock(482910, 17)");
  const existing = await client.query("SELECT 1 FROM pays LIMIT 1");
  if (existing.rowCount) return { seeded: false };

  for (const country of defaultCatalog) {
    const inserted = await client.query<{ id: number }>(
      `INSERT INTO pays
         (nom, indicatif, code_iso, devise, symbole_devise, disponibilite)
       VALUES ($1, $2, $3, $4, $5, true)
       RETURNING id`,
      [
        country.name,
        country.callingCode,
        country.code,
        country.currencyCode,
        country.currencySymbol,
      ],
    );
    const countryId = inserted.rows[0].id;
    for (const operator of country.operators) {
      await client.query(
        `INSERT INTO methode_retrait
           (pays_id, reseau, diponibilite)
         VALUES ($1, $2, true)`,
        [countryId, operator],
      );
    }
  }
  return { seeded: true };
}
