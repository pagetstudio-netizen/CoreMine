-- Fixed withdrawal amounts, one payout account per user, and an admin switch.

CREATE TABLE IF NOT EXISTS public.bankcard (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  numero text NOT NULL,
  nom_client text NOT NULL,
  methode text NOT NULL CHECK (methode IN ('Orange Money', 'MTN mobile Money')),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT bankcard_numero_length_check
    CHECK (char_length(btrim(numero)) BETWEEN 6 AND 20),
  CONSTRAINT bankcard_nom_client_length_check
    CHECK (char_length(btrim(nom_client)) BETWEEN 2 AND 100)
);

ALTER TABLE public.bankcard ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.bankcard FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.bankcard TO authenticated;
DROP POLICY IF EXISTS bankcard_select_owner ON public.bankcard;
CREATE POLICY bankcard_select_owner
  ON public.bankcard FOR SELECT TO authenticated
  USING (id = auth.uid());

CREATE OR REPLACE FUNCTION public.link_bankcard(
  p_numero text,
  p_nom_client text,
  p_methode text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_numero text := nullif(pg_catalog.btrim(p_numero), '');
  v_nom text := nullif(pg_catalog.btrim(p_nom_client), '');
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  IF v_numero IS NULL OR pg_catalog.char_length(v_numero) NOT BETWEEN 6 AND 20
     OR v_nom IS NULL OR pg_catalog.char_length(v_nom) NOT BETWEEN 2 AND 100
     OR p_methode IS NULL
     OR p_methode NOT IN ('Orange Money', 'MTN mobile Money') THEN
    RAISE EXCEPTION 'invalid_bankcard_details' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.bankcard (id, numero, nom_client, methode)
  VALUES (auth.uid(), v_numero, v_nom, p_methode);
  RETURN true;
EXCEPTION
  WHEN unique_violation THEN
    RAISE EXCEPTION 'bankcard_already_linked' USING ERRCODE = '23505';
END;
$function$;
REVOKE ALL ON FUNCTION public.link_bankcard(text, text, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.link_bankcard(text, text, text)
  TO authenticated;

CREATE TABLE IF NOT EXISTS private.withdrawal_settings (
  id boolean PRIMARY KEY DEFAULT true CHECK (id),
  enabled boolean NOT NULL DEFAULT true,
  updated_at timestamptz NOT NULL DEFAULT now(),
  updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL
);
ALTER TABLE private.withdrawal_settings ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.withdrawal_settings FROM PUBLIC, anon, authenticated;
INSERT INTO private.withdrawal_settings (id, enabled)
VALUES (true, true)
ON CONFLICT (id) DO NOTHING;

CREATE OR REPLACE FUNCTION public.withdrawals_enabled()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT coalesce(
    (SELECT settings.enabled
     FROM private.withdrawal_settings AS settings
     WHERE settings.id IS TRUE),
    false
  );
$function$;
REVOKE ALL ON FUNCTION public.withdrawals_enabled() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.withdrawals_enabled() TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_set_withdrawals_enabled(p_enabled boolean)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NOT public.is_balance_admin() THEN
    RAISE EXCEPTION 'admin_only' USING ERRCODE = '42501';
  END IF;
  IF p_enabled IS NULL THEN
    RAISE EXCEPTION 'withdrawal_setting_required' USING ERRCODE = '22023';
  END IF;

  INSERT INTO private.withdrawal_settings (id, enabled, updated_at, updated_by)
  VALUES (true, p_enabled, pg_catalog.now(), auth.uid())
  ON CONFLICT (id) DO UPDATE
    SET enabled = EXCLUDED.enabled,
        updated_at = EXCLUDED.updated_at,
        updated_by = EXCLUDED.updated_by;

  RETURN p_enabled;
END;
$function$;
REVOKE ALL ON FUNCTION public.admin_set_withdrawals_enabled(boolean)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_set_withdrawals_enabled(boolean)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.request_withdrawal(
  p_request_id uuid,
  p_amount integer,
  p_methode text,
  p_adresse text
)
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_num bigint;
  v_existing public.retrait%ROWTYPE;
  v_bankcard public.bankcard%ROWTYPE;
  v_balance real;
  v_fee integer;
  v_net integer;
  v_method text := nullif(pg_catalog.btrim(p_methode), '');
  v_address text := nullif(pg_catalog.btrim(p_adresse), '');
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  IF p_request_id IS NULL THEN
    RAISE EXCEPTION 'request_id_required' USING ERRCODE = '22023';
  END IF;
  IF p_amount IS NULL OR p_amount NOT IN (1500, 5500, 18000, 45000, 120000, 250000) THEN
    RAISE EXCEPTION 'unsupported_withdrawal_amount' USING ERRCODE = '22023';
  END IF;

  SELECT card.*
  INTO v_bankcard
  FROM public.bankcard AS card
  WHERE card.id = v_user_id
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'bankcard_required' USING ERRCODE = 'P0002';
  END IF;
  IF v_method IS DISTINCT FROM v_bankcard.methode
     OR v_address IS DISTINCT FROM v_bankcard.numero THEN
    RAISE EXCEPTION 'withdrawal_destination_must_match_bankcard'
      USING ERRCODE = '22023';
  END IF;

  SELECT retrait.*
  INTO v_existing
  FROM public.retrait AS retrait
  WHERE retrait.request_id = p_request_id
    AND retrait.id = v_user_id::text;
  IF FOUND THEN
    IF v_existing.montant IS DISTINCT FROM p_amount
       OR v_existing.methode IS DISTINCT FROM v_method
       OR v_existing.adresse IS DISTINCT FROM v_address THEN
      RAISE EXCEPTION 'request_id_reused_with_different_data'
        USING ERRCODE = '22023';
    END IF;
    RETURN v_existing.num;
  END IF;

  IF NOT public.withdrawals_enabled() THEN
    RAISE EXCEPTION 'withdrawals_temporarily_disabled' USING ERRCODE = 'P0001';
  END IF;

  SELECT coalesce(profile.solde, 0)
  INTO v_balance
  FROM public."user" AS profile
  WHERE profile.id = v_user_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'profile_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF v_balance < p_amount THEN
    RAISE EXCEPTION 'solde_insuffisant' USING ERRCODE = 'P0001';
  END IF;

  v_fee := round(p_amount::numeric * 0.10)::integer;
  v_net := p_amount - v_fee;

  UPDATE public."user" AS profile
  SET solde = v_balance - p_amount
  WHERE profile.id = v_user_id;

  INSERT INTO public.retrait (
    id, montant, methode, adresse, type,
    traitement, termine, rejete, request_id, request_version,
    frais, montant_net, solde_reserve
  )
  VALUES (
    v_user_id::text, p_amount, v_method, v_address, 'Retrait',
    true, false, false, p_request_id, 2,
    v_fee, v_net, true
  )
  RETURNING num INTO v_num;

  RETURN v_num;
END;
$function$;
REVOKE ALL ON FUNCTION public.request_withdrawal(uuid, integer, text, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.request_withdrawal(uuid, integer, text, text)
  TO authenticated;
