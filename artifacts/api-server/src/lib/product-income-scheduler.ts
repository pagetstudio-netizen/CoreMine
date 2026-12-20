import { pool } from "@workspace/db";
import { applyBalanceDelta, inTransaction } from "./rpc-utils";
import { logger } from "./logger";

const batchSize = 100;
const intervalMs = 30_000;

type DuePosition = {
  num: number;
  id: string;
  revenu: number | string | null;
  temps: number | null;
  due_cycles: number;
};

let schedulerStarted = false;
let batchRunning = false;

async function creditPosition(positionNum: number): Promise<{
  amount: number;
  cycles: number;
} | null> {
  return inTransaction(async (client) => {
    const result = await client.query<DuePosition>(
      `SELECT num, id, revenu, temps,
              LEAST(
                temps,
                floor(extract(epoch FROM (now() - expires_at)) / 86400)::integer + 1
              )::integer AS due_cycles
       FROM produit_user
       WHERE num = $1
         AND expires_at IS NOT NULL
         AND expires_at <= now()
         AND coalesce(temps, 0) > 0
         AND coalesce(revenu, 0) > 0
       FOR UPDATE`,
      [positionNum],
    );
    const position = result.rows[0];
    if (!position) return null;

    const cycles = Number(position.due_cycles);
    const remainingDays = Number(position.temps);
    const dailyIncome = Number(position.revenu);
    const amount = dailyIncome * cycles;
    if (
      !Number.isInteger(cycles) ||
      cycles <= 0 ||
      !Number.isInteger(remainingDays) ||
      remainingDays <= 0 ||
      !Number.isFinite(dailyIncome) ||
      dailyIncome <= 0 ||
      !Number.isFinite(amount) ||
      amount <= 0
    ) {
      throw new Error("invalid_due_product_income");
    }

    const balance = await applyBalanceDelta(client, position.id, amount);
    if (balance === null) {
      throw new Error("product_income_profile_not_found");
    }
    await client.query(
      `UPDATE "user"
       SET tt_revenu = coalesce(tt_revenu, 0) + $1,
           revenu_hash = coalesce(revenu_hash, 0) + $1,
           tt_revenucumule = coalesce(tt_revenucumule, 0) + $1
       WHERE id = $2`,
      [amount, position.id],
    );

    const remainingAfterCredit = remainingDays - cycles;
    if (remainingAfterCredit <= 0) {
      await client.query(
        "DELETE FROM produit_user WHERE num = $1 AND id = $2",
        [position.num, position.id],
      );
    } else {
      await client.query(
        `UPDATE produit_user
         SET collecte = false,
             expires_at = expires_at + ($2::integer * interval '24 hours'),
             temps = temps - $2
         WHERE num = $1 AND id = $3`,
        [position.num, cycles, position.id],
      );
    }
    return { amount, cycles };
  });
}

async function processDueProductIncome(): Promise<void> {
  if (batchRunning) return;
  batchRunning = true;
  try {
    const due = await pool.query<{ num: number }>(
      `SELECT num
       FROM produit_user
       WHERE expires_at IS NOT NULL
         AND expires_at <= now()
         AND coalesce(temps, 0) > 0
         AND coalesce(revenu, 0) > 0
       ORDER BY expires_at, num
       LIMIT $1`,
      [batchSize],
    );

    let processedPositions = 0;
    let creditedCycles = 0;
    let totalAmount = 0;
    for (const row of due.rows) {
      try {
        const credited = await creditPosition(row.num);
        if (!credited) continue;
        processedPositions += 1;
        creditedCycles += credited.cycles;
        totalAmount += credited.amount;
      } catch (error) {
        logger.error(
          { positionNum: row.num, err: error },
          "Automatic product income could not be credited",
        );
      }
    }

    if (processedPositions > 0) {
      logger.info(
        { processedPositions, creditedCycles, totalAmount },
        "Automatic product income credited",
      );
    }
  } finally {
    batchRunning = false;
  }
}

export function startProductIncomeScheduler(): void {
  if (schedulerStarted) return;
  schedulerStarted = true;

  const run = () => {
    void processDueProductIncome().catch((error) => {
      logger.error({ err: error }, "Automatic product income scheduler failed");
    });
  };
  run();
  const timer = setInterval(run, intervalMs);
  timer.unref();
}
