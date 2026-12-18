-- MTN and Orange deposits use the same authenticated, idempotent request flow.
-- This records a pending request only; existing admin approval credits funds.
BEGIN;

CREATE OR REPLACE FUNCTION public.request_recharge(
  p_request_id uuid,
  p_amount integer,
  p_reseau text,
  p_numero_compte text
)
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_num bigint;
  v_existing public.recharge%ROWTYPE;
  v_account text := nullif(btrim(p_numero_compte), '');
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  IF p_request_id IS NULL THEN
    RAISE EXCEPTION 'request_id_required' USING ERRCODE = '22023';
  END IF;
  IF p_amount IS NULL OR p_amount < 3000 THEN
    RAISE EXCEPTION 'minimum_recharge_is_3000' USING ERRCODE = '22023';
  END IF;
  IF p_reseau IS NULL OR p_reseau NOT IN ('Online', 'USDT', 'MTN', 'Orange') THEN
    RAISE EXCEPTION 'unsupported_recharge_network' USING ERRCODE = '22023';
  END IF;
  IF p_reseau = 'Online'
     AND (v_account IS NULL OR char_length(v_account) NOT BETWEEN 6 AND 40) THEN
    RAISE EXCEPTION 'valid_payment_account_required' USING ERRCODE = '22023';
  END IF;
  IF p_reseau IN ('MTN', 'Orange') THEN
    v_account := nullif(
      regexp_replace(v_account, '[[:space:]().-]', '', 'g'), '');
    IF v_account IS NULL OR v_account !~ '^\+?[0-9]{6,15}$' THEN
      RAISE EXCEPTION 'valid_deposit_number_required' USING ERRCODE = '22023';
    END IF;
  END IF;

  -- Serialize retry races before checking the unique request identity.
  PERFORM pg_advisory_xact_lock(hashtextextended(p_request_id::text, 0));
  SELECT recharge.*
  INTO v_existing
  FROM public.recharge AS recharge
  WHERE recharge.request_id = p_request_id;
  IF FOUND THEN
    IF v_existing.id IS DISTINCT FROM v_user_id::text
       OR v_existing.montant IS DISTINCT FROM p_amount
       OR v_existing.reseau IS DISTINCT FROM p_reseau
       OR v_existing.numero_compte IS DISTINCT FROM v_account THEN
      RAISE EXCEPTION 'request_id_reused_with_different_data'
        USING ERRCODE = '22023';
    END IF;
    RETURN v_existing.num;
  END IF;

  INSERT INTO public.recharge (
    id, type, montant, numero_compte, reseau,
    traitement, termine, rejete, request_id, request_version
  )
  VALUES (
    v_user_id::text, 'Recharge', p_amount, v_account, p_reseau,
    true, false, false, p_request_id, 2
  )
  RETURNING num INTO v_num;
  RETURN v_num;
END;
$function$;

REVOKE ALL ON FUNCTION public.request_recharge(uuid, integer, text, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.request_recharge(uuid, integer, text, text)
  TO authenticated;

COMMIT;
