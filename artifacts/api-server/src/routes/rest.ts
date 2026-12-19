import { Router, type IRouter, type Request, type Response } from "express";
import { pool } from "@workspace/db";
import { optionalAuth } from "../middlewares/auth";
import { accountRateLimit } from "../middlewares/traffic-security";

interface TableDefinition {
  sqlName: string;
  columns: readonly string[];
  access: "public" | "owner" | "admin" | "hidden";
  ownerColumn?: string;
}

const tableDefinitions: Record<string, TableDefinition> = {
  application: {
    sqlName: '"application"',
    columns: ["id", "created_at", "lien"],
    access: "public",
  },
  auto: {
    sqlName: '"auto"',
    columns: ["id", "created_at", "nom", "taux", "rendement", "jours", "disponibilite"],
    access: "public",
  },
  auto_user: {
    sqlName: '"auto_user"',
    columns: [
      "num", "created_at", "id", "nom", "montant", "retour", "cycle",
      "expires_at", "statut_actif", "statut_expire", "benef", "auto_id",
      "request_id", "request_version",
    ],
    access: "owner",
    ownerColumn: "id",
  },
  bankcard: {
    sqlName: '"bankcard"',
    columns: ["id", "numero", "nom_client", "methode", "created_at"],
    access: "owner",
    ownerColumn: "id",
  },
  bonus_jour: {
    sqlName: '"bonus_jour"',
    columns: ["id", "created_at", "jours"],
    access: "public",
  },
  bonus_user: {
    sqlName: '"bonus_user"',
    columns: ["num", "created_at", "id", "type_bonus", "montant", "source_user_id"],
    access: "owner",
    ownerColumn: "id",
  },
  gains_cm: {
    sqlName: '"gains_cm"',
    columns: [
      "num", "created_at", "id", "niv_cmD", "niv_cmF", "qts_D", "qts_F",
      "Info", "collecte", "taux", "visibilite",
    ],
    access: "owner",
    ownerColumn: "id",
  },
  methode_retrait: {
    sqlName: '"methode_retrait"',
    columns: [
      "id", "created_at", "pays_id", "logo", "reseau", "lien_paiement",
      "numero_depot", "diponibilite",
    ],
    access: "public",
  },
  numero: {
    sqlName: '"numero"',
    columns: ["id", "created_at", "methode", "numero"],
    access: "public",
  },
  parrainage: {
    sqlName: '"parrainage"',
    columns: ["id", "parrain_id", "filleul_id", "niveau", "created_at"],
    access: "owner",
  },
  pays: {
    sqlName: '"pays"',
    columns: [
      "id", "created_at", "nom", "indicatif", "code_iso", "devise",
      "symbole_devise", "disponibilite",
    ],
    access: "public",
  },
  "Produits": {
    sqlName: '"Produits"',
    columns: [
      "id", "created_at", "nom_produits", "image", "montant", "revenus",
      "periode", "temps", "taux", "disponibilite",
    ],
    access: "public",
  },
  produit_user: {
    sqlName: '"produit_user"',
    columns: [
      "num", "created_at", "nom", "image", "montant", "revenu", "periode",
      "temps", "taux", "collecte", "id", "expires_at", "produit_id",
      "request_id", "request_version",
    ],
    access: "owner",
    ownerColumn: "id",
  },
  recharge: {
    sqlName: '"recharge"',
    columns: [
      "num", "created_at", "id", "type", "montant", "numero_compte", "reseau",
      "traitement", "termine", "rejete", "request_id", "request_version",
      "admin_reviewed_by", "admin_reviewed_at",
    ],
    access: "owner",
    ownerColumn: "id",
  },
  retrait: {
    sqlName: '"retrait"',
    columns: [
      "num", "created_at", "id", "montant", "methode", "adresse", "type",
      "traitement", "termine", "rejete", "request_id", "request_version",
      "frais", "montant_net", "solde_reserve", "admin_reviewed_by",
      "admin_reviewed_at",
    ],
    access: "owner",
    ownerColumn: "id",
  },
  service: {
    sqlName: '"service"',
    columns: ["id", "created_at", "whatsapp", "whatsapp_group", "telegram", "telegram_group"],
    access: "public",
  },
  user: {
    sqlName: '"user"',
    columns: [
      "num", "created_at", "id", "email", "code_invitation", "code_parrain",
      "solde", "pays", "whatsapp", "tt_recharge", "tt_retrait", "tt_revenu",
      "tt_machine", "niveau_cm", "revenu_auj", "revenu_hash", "valeur_produits",
      "revenu_minage", "valeur_minage", "tt_revenucumule", "parrain_id",
      "uv_lv1", "uv_lv2", "uv_lv3", "tt_parrainage", "telephone",
      "solde_bonus", "point_lotterie", "bonus_reçu", "bonus_claimed_on",
      "bonus_streak_day", "benef_lv1", "benef_lv2", "TT_benefice", "benef_lv3",
      "revenu_auj_jour", "role", "is_banned", "has_purchased_product",
    ],
    access: "owner",
    ownerColumn: "id",
  },
  v_reseau_utilisateur: {
    sqlName: '"v_reseau_utilisateur"',
    columns: [
      "parrainage_id", "parrain_id", "filleul_id", "niveau", "email",
      "telephone", "tt_recharge", "date_inscription",
    ],
    access: "hidden",
  },
};

function columnSql(definition: TableDefinition, column: string): string {
  if (!definition.columns.includes(column)) {
    throw new Error(`Unsupported column: ${column}`);
  }
  return `"${column.replaceAll('"', '""')}"`;
}

function parseLiteral(value: string): unknown {
  const unwrapped = value.startsWith('"') && value.endsWith('"')
    ? value.slice(1, -1).replaceAll('\\"', '"').replaceAll("\\\\", "\\")
    : value;
  if (unwrapped === "null") return null;
  if (unwrapped === "true") return true;
  if (unwrapped === "false") return false;
  return unwrapped;
}

function appendFilter(
  parts: string[],
  params: unknown[],
  definition: TableDefinition,
  column: string,
  expression: string,
): void {
  const split = expression.indexOf(".");
  if (split <= 0) throw new Error("Invalid filter");
  const operator = expression.slice(0, split);
  const raw = expression.slice(split + 1);
  const col = columnSql(definition, column);

  if (operator === "in") {
    const valuesText = raw.startsWith("(") && raw.endsWith(")")
      ? raw.slice(1, -1)
      : "";
    const values = valuesText ? valuesText.split(",").map(parseLiteral) : [];
    if (!values.length) {
      parts.push("FALSE");
      return;
    }
    const placeholders = values.map((value) => {
      params.push(value);
      return `$${params.length}`;
    });
    parts.push(`${col} IN (${placeholders.join(", ")})`);
    return;
  }

  const value = parseLiteral(raw);
  if (operator === "is") {
    if (value === null) parts.push(`${col} IS NULL`);
    else if (typeof value === "boolean") parts.push(`${col} IS ${value ? "TRUE" : "FALSE"}`);
    else throw new Error("Unsupported is filter");
    return;
  }
  const operators: Record<string, string> = {
    eq: "=",
    neq: "<>",
    gt: ">",
    gte: ">=",
    lt: "<",
    lte: "<=",
    like: "LIKE",
    ilike: "ILIKE",
  };
  const sqlOperator = operators[operator];
  if (!sqlOperator) throw new Error(`Unsupported filter operator: ${operator}`);
  params.push(value);
  parts.push(`${col} ${sqlOperator} $${params.length}`);
}

function addOwnerPredicate(
  where: string[],
  params: unknown[],
  definition: TableDefinition,
  req: Request,
): void {
  const user = req.authUser;
  if (definition.access === "public") return;
  if (definition.access === "hidden") throw new Error("Table not found");
  if (!user) throw new Error("Authentication required");
  if (definition.access === "admin" && user.role !== "admin") {
    throw new Error("Administrator access required");
  }
  if (user.role === "admin") return;
  if (definition.sqlName === '"parrainage"') {
    params.push(user.id);
    where.push(`("parrain_id" = $${params.length} OR "filleul_id" = $${params.length})`);
    return;
  }
  const ownerColumn = definition.ownerColumn;
  if (!ownerColumn) throw new Error("Table access rule is missing");
  params.push(user.id);
  where.push(`${columnSql(definition, ownerColumn)} = $${params.length}`);
}

function parseOrder(
  value: string | undefined,
  definition: TableDefinition,
): string {
  if (!value) return "";
  const clauses = value.split(",").map((part) => {
    const [column, direction] = part.split(".");
    if (!column || (direction && direction !== "asc" && direction !== "desc")) {
      throw new Error("Invalid order");
    }
    return `${columnSql(definition, column)} ${direction === "desc" ? "DESC" : "ASC"}`;
  });
  return ` ORDER BY ${clauses.join(", ")}`;
}

function sendPostgrestError(res: Response, error: unknown): void {
  const message = error instanceof Error ? error.message : "Database request failed";
  const status = message === "Authentication required"
    ? 401
    : message === "Administrator access required"
      ? 403
      : message === "Table not found" || message.startsWith("Unsupported")
        ? 400
        : 400;
  res.status(status).json({
    code: status === 401 ? "PGRST301" : "PGRST100",
    details: null,
    hint: null,
    message,
  });
}

const router: IRouter = Router();
router.use(optionalAuth);
router.use(accountRateLimit);

router.get("/rest/v1/:table", async (req, res, next) => {
  try {
    const definition = tableDefinitions[req.params.table];
    if (!definition) {
      res.status(404).json({ message: "Table not found" });
      return;
    }
    const where: string[] = [];
    const params: unknown[] = [];
    addOwnerPredicate(where, params, definition, req);

    for (const [column, value] of Object.entries(req.query)) {
      if (
        column === "select" ||
        column === "order" ||
        column === "limit" ||
        column === "offset" ||
        column === "or"
      ) {
        continue;
      }
      if (Array.isArray(value) || typeof value !== "string") {
        throw new Error("Invalid filter");
      }
      appendFilter(where, params, definition, column, value);
    }

    const conditions = where.length ? ` WHERE ${where.join(" AND ")}` : "";
    const order = parseOrder(
      typeof req.query.order === "string" ? req.query.order : undefined,
      definition,
    );
    const range = req.header("range");
    const rangeParts = range?.match(/^(\d+)-(\d+)$/);
    const offset = Math.max(
      0,
      Number(
        typeof req.query.offset === "string"
          ? req.query.offset
          : rangeParts?.[1] ?? 0,
      ),
    );
    const requestedLimit = Number(
      typeof req.query.limit === "string" ? req.query.limit : 1000,
    );
    const limit = Math.min(
      1000,
      Math.max(0, rangeParts ? Number(rangeParts[2]) - offset + 1 : requestedLimit),
    );
    params.push(limit, offset);
    const result = await pool.query(
      `SELECT * FROM ${definition.sqlName}${conditions}${order}
       LIMIT $${params.length - 1} OFFSET $${params.length}`,
      params,
    );
    if (req.query.select === "count") {
      const rowCount = result.rowCount ?? result.rows.length;
      res.setHeader("Content-Range", `0-${Math.max(0, rowCount - 1)}/*`);
    } else {
      res.setHeader(
        "Content-Range",
        result.rows.length
          ? `0-${result.rows.length - 1}/*`
          : "*/0",
      );
    }
    res.json(result.rows);
  } catch (error) {
    sendPostgrestError(res, error);
  }
});

router.all("/rest/v1/:table", (_req, res) => {
  res.status(405).json({
    code: "PGRST101",
    message: "Direct table writes are disabled; use the authenticated API action.",
  });
});

export default router;
