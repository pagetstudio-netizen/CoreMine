import { sql } from "drizzle-orm";
import {
  boolean,
  date,
  index,
  integer,
  pgTable,
  pgView,
  real,
  serial,
  text,
  timestamp,
  uniqueIndex,
  uuid,
} from "drizzle-orm/pg-core";
import { authAccounts, userProfiles } from "./users";

export const application = pgTable("application", {
  id: serial("id").primaryKey(),
  createdAt: timestamp("created_at", { withTimezone: true })
    .defaultNow()
    .notNull(),
  lien: text("lien"),
});

export const auto = pgTable("auto", {
  id: serial("id").primaryKey(),
  createdAt: timestamp("created_at", { withTimezone: true })
    .defaultNow()
    .notNull(),
  nom: text("nom"),
  taux: text("taux"),
  rendement: real("rendement"),
  jours: integer("jours"),
  disponibilite: boolean("disponibilite").default(true),
});

export const autoUser = pgTable(
  "auto_user",
  {
    num: serial("num").primaryKey(),
    createdAt: timestamp("created_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
    id: uuid("id").references(() => authAccounts.id, { onDelete: "cascade" }),
    nom: text("nom"),
    montant: integer("montant"),
    retour: real("retour"),
    cycle: integer("cycle"),
    expiresAt: timestamp("expires_at", { withTimezone: true }),
    statutActif: boolean("statut_actif").default(true),
    statutExpire: boolean("statut_expire").default(false),
    benef: real("benef").default(0),
    autoId: integer("auto_id").references(() => auto.id, {
      onDelete: "set null",
    }),
    requestId: uuid("request_id"),
    requestVersion: integer("request_version").default(1).notNull(),
  },
  (table) => ({
    ownerIdx: index("auto_user_owner_idx").on(table.id, table.createdAt),
    requestUnique: uniqueIndex("auto_user_request_id_unique").on(
      table.requestId,
    ),
  }),
);

export const bonusJour = pgTable("bonus_jour", {
  id: serial("id").primaryKey(),
  createdAt: timestamp("created_at", { withTimezone: true })
    .defaultNow()
    .notNull(),
  jours: integer("jours"),
});

export const bonusUser = pgTable(
  "bonus_user",
  {
    num: serial("num").primaryKey(),
    createdAt: timestamp("created_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
    id: uuid("id").references(() => authAccounts.id, { onDelete: "cascade" }),
    typeBonus: text("type_bonus"),
    montant: integer("montant"),
    sourceUserId: uuid("source_user_id").references(() => authAccounts.id, {
      onDelete: "set null",
    }),
  },
  (table) => ({
    ownerIdx: index("bonus_user_owner_idx").on(table.id, table.createdAt),
    sourceUnique: uniqueIndex("bonus_user_source_unique").on(
      table.sourceUserId,
    ),
  }),
);

export const gainsCm = pgTable(
  "gains_cm",
  {
    num: serial("num").primaryKey(),
    createdAt: timestamp("created_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
    id: uuid("id").references(() => authAccounts.id, { onDelete: "cascade" }),
    nivCmD: integer("niv_cmD"),
    nivCmF: integer("niv_cmF"),
    qtsD: integer("qts_D"),
    qtsF: integer("qts_F"),
    info: text("Info"),
    collecte: boolean("collecte").default(false),
    taux: real("taux"),
    visibilite: boolean("visibilite").default(true),
  },
  (table) => ({
    ownerIdx: index("gains_cm_owner_idx").on(table.id, table.createdAt),
  }),
);

export const pays = pgTable("pays", {
  id: serial("id").primaryKey(),
  createdAt: timestamp("created_at", { withTimezone: true })
    .defaultNow()
    .notNull(),
  nom: text("nom"),
  indicatif: text("indicatif"),
  codeIso: text("code_iso"),
  devise: text("devise"),
  symboleDevise: text("symbole_devise"),
  disponibilite: boolean("disponibilite").default(true).notNull(),
}, (table) => ({
  isoUnique: uniqueIndex("pays_code_iso_unique").on(table.codeIso),
  enabledIdx: index("pays_disponibilite_idx").on(table.disponibilite),
}));

export const methodeRetrait = pgTable(
  "methode_retrait",
  {
    id: serial("id").primaryKey(),
    createdAt: timestamp("created_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
    paysId: integer("pays_id").references(() => pays.id, {
      onDelete: "cascade",
    }),
    logo: text("logo"),
    reseau: text("reseau"),
    lienPaiement: text("lien_paiement"),
    numeroDepot: text("numero_depot"),
    diponibilite: boolean("diponibilite").default(true).notNull(),
  },
  (table) => ({
    countryOperatorUnique: uniqueIndex("methode_retrait_country_network_unique")
      .on(table.paysId, table.reseau),
    countryEnabledIdx: index("methode_retrait_country_enabled_idx").on(
      table.paysId,
      table.diponibilite,
    ),
  }),
);

export const numero = pgTable("numero", {
  id: serial("id").primaryKey(),
  createdAt: timestamp("created_at", { withTimezone: true })
    .defaultNow()
    .notNull(),
  methode: text("methode"),
  numero: text("numero"),
});

export const parrainage = pgTable(
  "parrainage",
  {
    id: serial("id").primaryKey(),
    parrainId: uuid("parrain_id")
      .notNull()
      .references(() => authAccounts.id, { onDelete: "cascade" }),
    filleulId: uuid("filleul_id")
      .notNull()
      .references(() => authAccounts.id, { onDelete: "cascade" }),
    niveau: integer("niveau").notNull(),
    createdAt: timestamp("created_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
  },
  (table) => ({
    referrerIdx: index("parrainage_referrer_idx").on(
      table.parrainId,
      table.niveau,
    ),
    childUnique: uniqueIndex("parrainage_child_level_unique").on(
      table.filleulId,
      table.niveau,
    ),
  }),
);

export const produits = pgTable("Produits", {
  id: serial("id").primaryKey(),
  createdAt: timestamp("created_at", { withTimezone: true })
    .defaultNow()
    .notNull(),
  nomProduits: text("nom_produits"),
  image: text("image"),
  montant: integer("montant"),
  revenus: integer("revenus"),
  periode: text("periode"),
  temps: integer("temps"),
  taux: text("taux"),
  disponibilite: boolean("disponibilite").default(true),
});

export const produitUser = pgTable(
  "produit_user",
  {
    num: serial("num").primaryKey(),
    createdAt: timestamp("created_at", { withTimezone: true })
      .defaultNow()
      .notNull(),
    nom: text("nom"),
    image: text("image"),
    montant: integer("montant"),
    revenu: real("revenu"),
    periode: text("periode"),
    temps: integer("temps"),
    taux: text("taux"),
    collecte: boolean("collecte").default(false),
    id: uuid("id").references(() => authAccounts.id, { onDelete: "cascade" }),
    expiresAt: timestamp("expires_at", { withTimezone: true }),
    produitId: integer("produit_id").references(() => produits.id, {
      onDelete: "set null",
    }),
    requestId: uuid("request_id"),
    requestVersion: integer("request_version").default(1).notNull(),
  },
  (table) => ({
    ownerIdx: index("produit_user_owner_idx").on(table.id, table.createdAt),
    requestUnique: uniqueIndex("produit_user_request_id_unique").on(
      table.requestId,
    ),
  }),
);

export const service = pgTable("service", {
  id: serial("id").primaryKey(),
  createdAt: timestamp("created_at", { withTimezone: true })
    .defaultNow()
    .notNull(),
  whatsapp: text("whatsapp"),
  whatsappGroup: text("whatsapp_group"),
  telegram: text("telegram"),
  telegramGroup: text("telegram_group"),
});

export const vReseauUtilisateur = pgView("v_reseau_utilisateur", {
  parrainageId: integer("parrainage_id"),
  parrainId: uuid("parrain_id"),
  filleulId: uuid("filleul_id"),
  niveau: integer("niveau"),
  email: text("email"),
  telephone: text("telephone"),
  ttRecharge: integer("tt_recharge"),
  dateInscription: timestamp("date_inscription", { withTimezone: true }),
}).as(sql`
  SELECT
    ${parrainage.id} AS parrainage_id,
    ${parrainage.parrainId} AS parrain_id,
    ${parrainage.filleulId} AS filleul_id,
    ${parrainage.niveau} AS niveau,
    ${userProfiles.email} AS email,
    ${userProfiles.telephone} AS telephone,
    ${userProfiles.ttRecharge} AS tt_recharge,
    ${userProfiles.createdAt} AS date_inscription
  FROM ${parrainage}
  JOIN ${userProfiles} ON ${userProfiles.id} = ${parrainage.filleulId}
`);

