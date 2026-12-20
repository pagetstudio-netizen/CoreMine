import {
  boolean,
  date,
  index,
  integer,
  jsonb,
  pgTable,
  real,
  serial,
  text,
  timestamp,
  uniqueIndex,
  uuid,
  varchar,
} from "drizzle-orm/pg-core";

export const authAccounts = pgTable(
  "auth_accounts",
  {
    id: uuid("id").defaultRandom().primaryKey(),
    phone: varchar("phone", { length: 32 }).notNull(),
    passwordHash: text("password_hash").notNull(),
    createdAt: timestamp("created_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
    updatedAt: timestamp("updated_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
    resetRequired: boolean("reset_required").default(false).notNull(),
  },
  (table) => ({
    phoneUnique: uniqueIndex("auth_accounts_phone_unique").on(table.phone),
  }),
);

export const authSessions = pgTable(
  "auth_sessions",
  {
    id: uuid("id").defaultRandom().primaryKey(),
    accountId: uuid("account_id")
      .notNull()
      .references(() => authAccounts.id, { onDelete: "cascade" }),
    refreshTokenHash: text("refresh_token_hash").notNull(),
    expiresAt: timestamp("expires_at", { withTimezone: true }).notNull(),
    revokedAt: timestamp("revoked_at", { withTimezone: true }),
    createdAt: timestamp("created_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
    lastUsedAt: timestamp("last_used_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
  },
  (table) => ({
    refreshTokenUnique: uniqueIndex("auth_sessions_refresh_token_unique").on(
      table.refreshTokenHash,
    ),
    accountIdx: index("auth_sessions_account_idx").on(table.accountId),
    expiryIdx: index("auth_sessions_expiry_idx").on(table.expiresAt),
  }),
);

export const authLoginAttempts = pgTable("auth_login_attempts", {
  phone: varchar("phone", { length: 32 }).primaryKey(),
  windowStarted: timestamp("window_started", { withTimezone: true }).notNull(),
  failedAttempts: integer("failed_attempts").default(0).notNull(),
  lockedUntil: timestamp("locked_until", { withTimezone: true }),
  updatedAt: timestamp("updated_at", { withTimezone: true })
    .defaultNow()
    .notNull(),
});

export const authAccountIps = pgTable(
  "auth_account_ips",
  {
    userId: uuid("user_id")
      .notNull()
      .references(() => authAccounts.id, { onDelete: "cascade" }),
    ipAddress: text("ip_address").notNull(),
    firstSeenAt: timestamp("first_seen_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
    lastSeenAt: timestamp("last_seen_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
  },
  (table) => ({
    accountIpUnique: uniqueIndex("auth_account_ips_user_ip_unique").on(
      table.userId,
      table.ipAddress,
    ),
    recentIpIdx: index("auth_account_ips_recent_idx").on(
      table.userId,
      table.lastSeenAt,
    ),
  }),
);

export const authIpBlocks = pgTable(
  "auth_ip_blocks",
  {
    userId: uuid("user_id")
      .notNull()
      .references(() => authAccounts.id, { onDelete: "cascade" }),
    ipAddress: text("ip_address").notNull(),
    createdAt: timestamp("created_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
  },
  (table) => ({
    accountIpUnique: uniqueIndex("auth_ip_blocks_user_ip_unique").on(
      table.userId,
      table.ipAddress,
    ),
    ipIdx: index("auth_ip_blocks_ip_idx").on(table.ipAddress),
  }),
);

export const userProfiles = pgTable(
  "user",
  {
    num: serial("num").primaryKey(),
    createdAt: timestamp("created_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
    id: uuid("id")
      .notNull()
      .references(() => authAccounts.id, { onDelete: "cascade" }),
    email: text("email"),
    codeInvitation: text("code_invitation"),
    codeParrain: text("code_parrain"),
    solde: real("solde").default(0).notNull(),
    pays: text("pays"),
    whatsapp: text("whatsapp"),
    ttRecharge: integer("tt_recharge").default(0).notNull(),
    ttRetrait: integer("tt_retrait").default(0).notNull(),
    ttRevenu: real("tt_revenu").default(0).notNull(),
    ttMachine: integer("tt_machine").default(0).notNull(),
    niveauCm: integer("niveau_cm").default(0).notNull(),
    revenuAuj: real("revenu_auj").default(0).notNull(),
    revenuHash: real("revenu_hash").default(0).notNull(),
    valeurProduits: integer("valeur_produits").default(0).notNull(),
    revenuMinage: real("revenu_minage").default(0).notNull(),
    valeurMinage: real("valeur_minage").default(0).notNull(),
    ttRevenucumule: real("tt_revenucumule").default(0).notNull(),
    parrainId: uuid("parrain_id"),
    uvLv1: integer("uv_lv1").default(0).notNull(),
    uvLv2: integer("uv_lv2").default(0).notNull(),
    uvLv3: integer("uv_lv3").default(0).notNull(),
    ttParrainage: integer("tt_parrainage").default(0).notNull(),
    telephone: text("telephone"),
    soldeBonus: real("solde_bonus").default(0).notNull(),
    pointLotterie: integer("point_lotterie").default(0).notNull(),
    bonusRecu: boolean("bonus_reçu").default(false).notNull(),
    bonusClaimedOn: date("bonus_claimed_on"),
    bonusStreakDay: integer("bonus_streak_day").default(0).notNull(),
    benefLv1: real("benef_lv1").default(0).notNull(),
    benefLv2: real("benef_lv2").default(0).notNull(),
    tTBenefice: real("TT_benefice").default(0).notNull(),
    benefLv3: real("benef_lv3").default(0).notNull(),
    revenuAujJour: date("revenu_auj_jour"),
    role: varchar("role", { length: 20 }).default("user").notNull(),
    isBanned: boolean("is_banned").default(false).notNull(),
    hasPurchasedProduct: boolean("has_purchased_product")
      .default(false)
      .notNull(),
    withdrawalBlocked: boolean("withdrawal_blocked").default(false).notNull(),
    requireReferralForWithdrawal: boolean("require_referral_for_withdrawal")
      .default(false)
      .notNull(),
  },
  (table) => ({
    accountUnique: uniqueIndex("user_account_unique").on(table.id),
    invitationCodeUnique: uniqueIndex("user_code_invitation_unique").on(
      table.codeInvitation,
    ),
    roleIdx: index("user_role_idx").on(table.role),
    referrerIdx: index("user_parrain_id_idx").on(table.parrainId),
  }),
);

export const balanceAdmins = pgTable(
  "balance_admins",
  {
    userId: uuid("user_id")
      .primaryKey()
      .references(() => authAccounts.id, { onDelete: "cascade" }),
    createdAt: timestamp("created_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
  },
);

export const adminAccessCodes = pgTable("admin_access_codes", {
  userId: uuid("user_id")
    .primaryKey()
    .references(() => authAccounts.id, { onDelete: "cascade" }),
  codeHash: text("code_hash").notNull(),
  failedAttempts: integer("failed_attempts").default(0).notNull(),
  lockedUntil: timestamp("locked_until", { withTimezone: true }),
  grantUntil: timestamp("grant_until", { withTimezone: true }),
  grantSessionId: uuid("grant_session_id"),
  createdAt: timestamp("created_at", { withTimezone: true })
    .defaultNow()
    .notNull(),
  updatedAt: timestamp("updated_at", { withTimezone: true })
    .defaultNow()
    .notNull(),
});

export const adminActionLog = pgTable(
  "admin_action_log",
  {
    id: serial("id").primaryKey(),
    actorId: uuid("actor_id").references(() => authAccounts.id, {
      onDelete: "set null",
    }),
    targetId: uuid("target_id").references(() => authAccounts.id, {
      onDelete: "set null",
    }),
    action: text("action").notNull(),
    details: jsonb("details").default({}).notNull(),
    createdAt: timestamp("created_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
  },
  (table) => ({
    actorIdx: index("admin_action_actor_idx").on(table.actorId, table.createdAt),
    targetIdx: index("admin_action_target_idx").on(
      table.targetId,
      table.createdAt,
    ),
  }),
);
