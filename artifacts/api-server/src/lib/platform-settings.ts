import { DEFAULT_PLATFORM_SETTINGS } from "@workspace/db";
import type { QueryRunner } from "./rpc-utils";

export type PlatformSettings = {
  min_deposit_amount: number;
  min_withdrawal_amount: number;
  withdrawal_fee_percent: number;
  signup_bonus_amount: number;
  referral_level_1_percent: number;
  referral_level_2_percent: number;
  referral_level_3_percent: number;
  max_withdrawals_per_day: number;
  withdrawal_days_mask: number;
  withdrawal_start_time: string;
  withdrawal_end_time: string;
  withdrawal_timezone: string;
  withdrawal_processing_hours: number;
};

export async function getPlatformSettings(
  client: QueryRunner,
): Promise<PlatformSettings> {
  const result = await client.query<Record<string, unknown>>(
    `SELECT min_deposit_amount, min_withdrawal_amount,
            withdrawal_fee_percent, signup_bonus_amount,
            referral_level_1_percent,
            referral_level_2_percent, referral_level_3_percent,
            max_withdrawals_per_day, withdrawal_days_mask,
            withdrawal_start_time, withdrawal_end_time,
            withdrawal_timezone, withdrawal_processing_hours
     FROM platform_settings
     WHERE id IS TRUE
     LIMIT 1`,
  );
  const row = result.rows[0];
  return {
    min_deposit_amount: Number(
      row?.min_deposit_amount ?? DEFAULT_PLATFORM_SETTINGS.min_deposit_amount,
    ),
    min_withdrawal_amount: Number(
      row?.min_withdrawal_amount ??
        DEFAULT_PLATFORM_SETTINGS.min_withdrawal_amount,
    ),
    withdrawal_fee_percent: Number(
      row?.withdrawal_fee_percent ??
        DEFAULT_PLATFORM_SETTINGS.withdrawal_fee_percent,
    ),
    signup_bonus_amount: Number(
      row?.signup_bonus_amount ??
        DEFAULT_PLATFORM_SETTINGS.signup_bonus_amount,
    ),
    referral_level_1_percent: Number(
      row?.referral_level_1_percent ??
        DEFAULT_PLATFORM_SETTINGS.referral_level_1_percent,
    ),
    referral_level_2_percent: Number(
      row?.referral_level_2_percent ??
        DEFAULT_PLATFORM_SETTINGS.referral_level_2_percent,
    ),
    referral_level_3_percent: Number(
      row?.referral_level_3_percent ??
        DEFAULT_PLATFORM_SETTINGS.referral_level_3_percent,
    ),
    max_withdrawals_per_day: Number(
      row?.max_withdrawals_per_day ??
        DEFAULT_PLATFORM_SETTINGS.max_withdrawals_per_day,
    ),
    withdrawal_days_mask: Number(
      row?.withdrawal_days_mask ??
        DEFAULT_PLATFORM_SETTINGS.withdrawal_days_mask,
    ),
    withdrawal_start_time:
      String(
        row?.withdrawal_start_time ??
          DEFAULT_PLATFORM_SETTINGS.withdrawal_start_time,
      ),
    withdrawal_end_time: String(
      row?.withdrawal_end_time ??
        DEFAULT_PLATFORM_SETTINGS.withdrawal_end_time,
    ),
    withdrawal_timezone: String(
      row?.withdrawal_timezone ??
        DEFAULT_PLATFORM_SETTINGS.withdrawal_timezone,
    ),
    withdrawal_processing_hours: Number(
      row?.withdrawal_processing_hours ??
        DEFAULT_PLATFORM_SETTINGS.withdrawal_processing_hours,
    ),
  };
}
