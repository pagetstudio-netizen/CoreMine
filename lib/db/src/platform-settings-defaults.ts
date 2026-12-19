export const DEFAULT_PLATFORM_SETTINGS = {
  min_deposit_amount: 3000,
  min_withdrawal_amount: 1500,
  withdrawal_fee_percent: 10,
  referral_level_1_percent: 20,
  referral_level_2_percent: 3,
  referral_level_3_percent: 2,
  max_withdrawals_per_day: 2,
  withdrawal_days_mask: 127,
  withdrawal_start_time: "08:00",
  withdrawal_end_time: "16:00",
  withdrawal_timezone: "Africa/Lome",
  withdrawal_processing_hours: 6,
} as const;
