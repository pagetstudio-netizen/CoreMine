import { pool } from "@workspace/db";
import type { AuthenticatedUser } from "../middlewares/auth";
import {
  isValidSupportContactUrl,
  requireUser,
  stringArg,
} from "./rpc-utils";

type Args = Record<string, unknown>;
type RpcHandler = (
  args: Args,
  user: AuthenticatedUser | undefined,
) => Promise<unknown>;

export const catalogRpcHandlers: Record<string, RpcHandler> = {
  support_contact_config: async () => {
    const result = await pool.query<{
      enabled: boolean;
      platform: string;
      url: string | null;
      group_enabled: boolean;
      group_platform: string;
      group_url: string | null;
    }>(
      `SELECT support_enabled AS enabled, support_platform AS platform,
              support_url AS url,
              group_enabled, group_platform, group_url
       FROM service ORDER BY id LIMIT 1`,
    );
    const row = result.rows[0];
    const platform = row?.platform === "whatsapp" ? "whatsapp" : "telegram";
    const url = row?.url?.trim() || null;
    const enabled = Boolean(
      row?.enabled && url && isValidSupportContactUrl(platform, url),
    );
    const groupPlatform =
      row?.group_platform === "whatsapp" ? "whatsapp" : "telegram";
    const groupUrl = row?.group_url?.trim() || null;
    const groupEnabled = Boolean(
      row?.group_enabled &&
        groupUrl &&
        isValidSupportContactUrl(groupPlatform, groupUrl),
    );
    return {
      enabled,
      platform,
      url: enabled ? url : null,
      group_enabled: groupEnabled,
      group_platform: groupPlatform,
      group_url: groupEnabled ? groupUrl : null,
    };
  },
  list_active_countries: async () => {
    const result = await pool.query(
      `SELECT id, nom, indicatif, code_iso, devise, symbole_devise
       FROM pays WHERE disponibilite IS TRUE
       ORDER BY nom`,
    );
    return result.rows;
  },
  list_current_user_operators: async (_args, user) => {
    const actor = requireUser(user);
    const profile = await pool.query<{ pays: string | null }>(
      'SELECT pays FROM "user" WHERE id = $1',
      [actor.id],
    );
    const callingCode = profile.rows[0]?.pays;
    if (!callingCode) return [];
    const result = await pool.query(
      `SELECT method.id, method.pays_id, method.reseau, method.logo,
              method.lien_paiement, method.numero_depot,
              country.devise AS currency_code,
              country.symbole_devise AS currency_symbol
       FROM methode_retrait AS method
       JOIN pays AS country ON country.id = method.pays_id
       WHERE country.indicatif = $1
         AND country.disponibilite IS TRUE
         AND method.diponibilite IS TRUE
       ORDER BY method.reseau`,
      [callingCode],
    );
    return result.rows;
  },
  current_user_country_settings: async (_args, user) => {
    const actor = requireUser(user);
    const result = await pool.query(
      `SELECT country.id, country.nom, country.indicatif, country.code_iso,
              country.devise AS currency_code,
              country.symbole_devise AS currency_symbol
       FROM "user" AS profile
       JOIN pays AS country ON country.indicatif = profile.pays
       WHERE profile.id = $1
       LIMIT 1`,
      [actor.id],
    );
    return result.rows[0] ?? null;
  },
  validate_country_operator: async (args, user) => {
    const actor = requireUser(user);
    const name = stringArg(args, "p_reseau")?.trim();
    if (!name) return false;
    const result = await pool.query(
      `SELECT 1 FROM "user" AS profile
       JOIN pays AS country ON country.indicatif = profile.pays
       JOIN methode_retrait AS method ON method.pays_id = country.id
       WHERE profile.id = $1 AND country.disponibilite IS TRUE
         AND method.diponibilite IS TRUE AND lower(method.reseau) = lower($2)
       LIMIT 1`,
      [actor.id, name],
    );
    return Boolean(result.rowCount);
  },
};

