import {
  boolean,
  index,
  integer,
  pgTable,
  primaryKey,
  serial,
  smallint,
  text,
  timestamp,
  uniqueIndex,
  uuid,
} from "drizzle-orm/pg-core";
import { DEFAULT_PLATFORM_SETTINGS } from "../platform-settings-defaults";
import { authAccounts } from "./users";

export const bankcard = pgTable("bankcard", {
  id: uuid("id")
    .primaryKey()
    .references(() => authAccounts.id, { onDelete: "cascade" }),
  numero: text("numero").notNull(),
  nomClient: text("nom_client").notNull(),
  methode: text("methode").notNull(),
  createdAt: timestamp("created_at", { withTimezone: true })
    .defaultNow()
    .notNull(),
});

export const bankcardAuditLog = pgTable(
  "bankcard_audit_log",
  {
    id: serial("id").primaryKey(),
    userId: uuid("user_id")
      .notNull()
      .references(() => authAccounts.id, { onDelete: "cascade" }),
    actorId: uuid("actor_id").references(() => authAccounts.id, {
      onDelete: "set null",
    }),
    ipAddress: text("ip_address"),
    oldNumero: text("old_numero"),
    newNumero: text("new_numero").notNull(),
    oldNomClient: text("old_nom_client"),
    newNomClient: text("new_nom_client").notNull(),
    oldMethode: text("old_methode"),
    newMethode: text("new_methode").notNull(),
    createdAt: timestamp("created_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
  },
  (table) => ({
    userIdx: index("bankcard_audit_log_user_idx").on(
      table.userId,
      table.createdAt,
    ),
  }),
);

export const recharge = pgTable(
  "recharge",
  {
    num: serial("num").primaryKey(),
    createdAt: timestamp("created_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
    id: uuid("id").references(() => authAccounts.id, { onDelete: "cascade" }),
    type: text("type"),
    montant: integer("montant"),
    numeroCompte: text("numero_compte"),
    reseau: text("reseau"),
    traitement: boolean("traitement").default(false),
    termine: boolean("termine").default(false),
    rejete: boolean("rejete").default(false),
    requestId: uuid("request_id"),
    requestVersion: smallint("request_version").default(1).notNull(),
    siteReference: text("site_reference"),
    ppayCountryIso: text("ppay_country_iso"),
    ppayMerchantOrderNo: text("ppay_merchant_order_no"),
    ppayProviderOrderId: text("ppay_provider_order_id"),
    ppayState: smallint("ppay_state"),
    ppayPayDataType: text("ppay_pay_data_type"),
    ppayPayData: text("ppay_pay_data"),
    ppayChannelOrderNo: text("ppay_channel_order_no"),
    ppayErrorMessage: text("ppay_error_message"),
    ppaySubmittedAt: timestamp("ppay_submitted_at", { withTimezone: true }),
    ppayCheckedAt: timestamp("ppay_checked_at", { withTimezone: true }),
    adminReviewedBy: uuid("admin_reviewed_by").references(
      () => authAccounts.id,
      { onDelete: "set null" },
    ),
    adminReviewedAt: timestamp("admin_reviewed_at", { withTimezone: true }),
  },
  (table) => ({
    requestUnique: uniqueIndex("recharge_request_id_unique").on(
      table.requestId,
    ),
    ppayMerchantOrderUnique: uniqueIndex("recharge_ppay_merchant_order_unique").on(
      table.ppayMerchantOrderNo,
    ),
    ownerIdx: index("recharge_owner_created_idx").on(table.id, table.createdAt),
  }),
);

export const retrait = pgTable(
  "retrait",
  {
    num: serial("num").primaryKey(),
    createdAt: timestamp("created_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
    id: uuid("id").references(() => authAccounts.id, { onDelete: "cascade" }),
    montant: integer("montant"),
    methode: text("methode"),
    adresse: text("adresse"),
    type: text("type"),
    traitement: boolean("traitement").default(false),
    termine: boolean("termine").default(false),
    rejete: boolean("rejete").default(false),
    requestId: uuid("request_id"),
    requestVersion: smallint("request_version").default(1).notNull(),
    frais: integer("frais"),
    montantNet: integer("montant_net"),
    soldeReserve: boolean("solde_reserve").default(false).notNull(),
    siteReference: text("site_reference"),
    ppayCountryIso: text("ppay_country_iso"),
    ppayMerchantOrderNo: text("ppay_merchant_order_no"),
    ppayProviderOrderId: text("ppay_provider_order_id"),
    ppayState: smallint("ppay_state"),
    ppayChannelOrderNo: text("ppay_channel_order_no"),
    ppayVoucher: text("ppay_voucher"),
    ppayErrorMessage: text("ppay_error_message"),
    ppaySubmittedAt: timestamp("ppay_submitted_at", { withTimezone: true }),
    ppayCheckedAt: timestamp("ppay_checked_at", { withTimezone: true }),
    adminReviewedBy: uuid("admin_reviewed_by").references(
      () => authAccounts.id,
      { onDelete: "set null" },
    ),
    adminReviewedAt: timestamp("admin_reviewed_at", { withTimezone: true }),
  },
  (table) => ({
    requestUnique: uniqueIndex("retrait_request_id_unique").on(
      table.requestId,
    ),
    ppayMerchantOrderUnique: uniqueIndex("retrait_ppay_merchant_order_unique").on(
      table.ppayMerchantOrderNo,
    ),
    ownerIdx: index("retrait_owner_created_idx").on(table.id, table.createdAt),
  }),
);

export const withdrawalSettings = pgTable("withdrawal_settings", {
  id: boolean("id").primaryKey().default(true),
  enabled: boolean("enabled").default(true).notNull(),
  updatedAt: timestamp("updated_at", { withTimezone: true })
    .defaultNow()
    .notNull(),
  updatedBy: uuid("updated_by").references(() => authAccounts.id, {
    onDelete: "set null",
  }),
});

export const platformSettings = pgTable("platform_settings", {
  id: boolean("id").primaryKey().default(true),
  minDepositAmount: integer("min_deposit_amount")
    .default(DEFAULT_PLATFORM_SETTINGS.min_deposit_amount)
    .notNull(),
  signupBonusAmount: integer("signup_bonus_amount")
    .default(DEFAULT_PLATFORM_SETTINGS.signup_bonus_amount)
    .notNull(),
  minWithdrawalAmount: integer("min_withdrawal_amount")
    .default(DEFAULT_PLATFORM_SETTINGS.min_withdrawal_amount)
    .notNull(),
  withdrawalFeePercent: smallint("withdrawal_fee_percent")
    .default(DEFAULT_PLATFORM_SETTINGS.withdrawal_fee_percent)
    .notNull(),
  referralLevel1Percent: smallint("referral_level_1_percent")
    .default(DEFAULT_PLATFORM_SETTINGS.referral_level_1_percent)
    .notNull(),
  referralLevel2Percent: smallint("referral_level_2_percent")
    .default(DEFAULT_PLATFORM_SETTINGS.referral_level_2_percent)
    .notNull(),
  referralLevel3Percent: smallint("referral_level_3_percent")
    .default(DEFAULT_PLATFORM_SETTINGS.referral_level_3_percent)
    .notNull(),
  maxWithdrawalsPerDay: smallint("max_withdrawals_per_day")
    .default(DEFAULT_PLATFORM_SETTINGS.max_withdrawals_per_day)
    .notNull(),
  withdrawalDaysMask: smallint("withdrawal_days_mask")
    .default(DEFAULT_PLATFORM_SETTINGS.withdrawal_days_mask)
    .notNull(),
  withdrawalStartTime: text("withdrawal_start_time")
    .default(DEFAULT_PLATFORM_SETTINGS.withdrawal_start_time)
    .notNull(),
  withdrawalEndTime: text("withdrawal_end_time")
    .default(DEFAULT_PLATFORM_SETTINGS.withdrawal_end_time)
    .notNull(),
  withdrawalTimezone: text("withdrawal_timezone")
    .default(DEFAULT_PLATFORM_SETTINGS.withdrawal_timezone)
    .notNull(),
  withdrawalProcessingHours: smallint("withdrawal_processing_hours")
    .default(DEFAULT_PLATFORM_SETTINGS.withdrawal_processing_hours)
    .notNull(),
  statsResetAt: timestamp("stats_reset_at", { withTimezone: true }),
  updatedAt: timestamp("updated_at", { withTimezone: true })
    .defaultNow()
    .notNull(),
  updatedBy: uuid("updated_by").references(() => authAccounts.id, {
    onDelete: "set null",
  }),
});

export const bonusCodes = pgTable(
  "bonus_codes",
  {
    id: uuid("id").defaultRandom().primaryKey(),
    code: text("code").notNull(),
    amount: integer("amount").notNull(),
    maxActivations: integer("max_activations").notNull(),
    activationCount: integer("activation_count").default(0).notNull(),
    active: boolean("active").default(true).notNull(),
    createdBy: uuid("created_by").references(() => authAccounts.id, {
      onDelete: "set null",
    }),
    createdAt: timestamp("created_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
    deletedAt: timestamp("deleted_at", { withTimezone: true }),
  },
  (table) => ({
    codeUnique: uniqueIndex("bonus_codes_code_unique").on(table.code),
    activeIdx: index("bonus_codes_active_created_idx").on(
      table.active,
      table.createdAt,
    ),
  }),
);

export const bonusCodeRedemptions = pgTable(
  "bonus_code_redemptions",
  {
    codeId: uuid("code_id")
      .notNull()
      .references(() => bonusCodes.id),
    userId: uuid("user_id")
      .notNull()
      .references(() => authAccounts.id, { onDelete: "cascade" }),
    amount: integer("amount").notNull(),
    redeemedAt: timestamp("redeemed_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
  },
  (table) => ({
    redemptionPk: primaryKey({
      name: "bonus_code_redemptions_pk",
      columns: [table.codeId, table.userId],
    }),
    userIdx: index("bonus_code_redemptions_user_idx").on(table.userId),
  }),
);

export const bonusRedemptionAttempts = pgTable("bonus_redemption_attempts", {
  userId: uuid("user_id")
    .primaryKey()
    .references(() => authAccounts.id, { onDelete: "cascade" }),
  windowStarted: timestamp("window_started", { withTimezone: true }).notNull(),
  attempts: integer("attempts").default(1).notNull(),
});

export const supportChatMessages = pgTable(
  "support_chat_messages",
  {
    id: serial("id").primaryKey(),
    userId: uuid("user_id")
      .notNull()
      .references(() => authAccounts.id, { onDelete: "cascade" }),
    senderId: uuid("sender_id")
      .notNull()
      .references(() => authAccounts.id, { onDelete: "cascade" }),
    senderRole: text("sender_role").notNull(),
    message: text("message").notNull(),
    createdAt: timestamp("created_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
    isRead: boolean("is_read").default(false).notNull(),
  },
  (table) => ({
    userCreatedIdx: index("support_chat_messages_user_created_idx").on(
      table.userId,
      table.createdAt,
      table.id,
    ),
    unreadIdx: index("support_chat_messages_unread_idx").on(
      table.userId,
      table.senderRole,
      table.isRead,
    ),
  }),
);
