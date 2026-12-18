-- Cash-in / cash-out phase 1.
-- Account identity, amounts, status transitions, and balance reservations are
-- handled by SECURITY DEFINER RPCs instead of direct client table writes.

CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated;

CREATE TABLE IF NOT EXISTS private.balance_admins (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE private.balance_admins ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.balance_admins FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.is_balance_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM private.balance_admins AS admins
    WHERE admins.user_id = auth.uid()
  );
$function$;
REVOKE ALL ON FUNCTION public.is_balance_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_balance_admin() TO authenticated;

ALTER TABLE public.recharge
  ADD COLUMN IF NOT EXISTS request_id uuid,
  ADD COLUMN IF NOT EXISTS request_version smallint NOT NULL DEFAULT 1,
  ADD COLUMN IF NOT EXISTS admin_reviewed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS admin_reviewed_at timestamptz;

ALTER TABLE public.retrait
  ADD COLUMN IF NOT EXISTS request_id uuid,
  ADD COLUMN IF NOT EXISTS request_version smallint NOT NULL DEFAULT 1,
  ADD COLUMN IF NOT EXISTS frais integer,
  ADD COLUMN IF NOT EXISTS montant_net integer,
  ADD COLUMN IF NOT EXISTS solde_reserve boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS admin_reviewed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS admin_reviewed_at timestamptz;

-- Legacy pending withdrawals were marked "traitement" only after the old
-- client deducted their gross amount. Preserve that reservation for rejection
-- refunds; do not apply new fee values to historical requests.
UPDATE public.retrait
SET solde_reserve = true
WHERE traitement IS TRUE
  AND termine IS NOT TRUE
  AND rejete IS NOT TRUE
  AND request_version = 1;

CREATE UNIQUE INDEX IF NOT EXISTS recharge_request_id_unique
  ON public.recharge (request_id)
  WHERE request_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS retrait_request_id_unique
  ON public.retrait (request_id)
  WHERE request_id IS NOT NULL;

DO $constraint$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.recharge'::regclass
      AND conname = 'recharge_numero_compte_length_check'
  ) THEN
    ALTER TABLE public.recharge
      ADD CONSTRAINT recharge_numero_compte_length_check
      CHECK (
        numero_compte IS NULL
        OR char_length(btrim(numero_compte)) BETWEEN 6 AND 40
      )
      NOT VALID;
  END IF;
END;
$constraint$;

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
  IF p_reseau IS NULL OR p_reseau NOT IN ('Online', 'USDT') THEN
    RAISE EXCEPTION 'unsupported_recharge_network' USING ERRCODE = '22023';
  END IF;
  IF p_reseau = 'Online'
     AND (v_account IS NULL OR char_length(v_account) NOT BETWEEN 6 AND 40) THEN
    RAISE EXCEPTION 'valid_payment_account_required' USING ERRCODE = '22023';
  END IF;

  SELECT recharge.*
  INTO v_existing
  FROM public.recharge AS recharge
  WHERE recharge.request_id = p_request_id
    AND recharge.id = v_user_id::text;
  IF FOUND THEN
    IF v_existing.montant IS DISTINCT FROM p_amount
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
  v_balance real;
  v_fee integer;
  v_net integer;
  v_method text := nullif(btrim(p_methode), '');
  v_address text := nullif(btrim(p_adresse), '');
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  IF p_request_id IS NULL THEN
    RAISE EXCEPTION 'request_id_required' USING ERRCODE = '22023';
  END IF;
  IF p_amount IS NULL OR p_amount <= 0 THEN
    RAISE EXCEPTION 'invalid_withdrawal_amount' USING ERRCODE = '22023';
  END IF;
  IF v_method IS NULL OR char_length(v_method) > 80
     OR v_address IS NULL OR char_length(v_address) > 200 THEN
    RAISE EXCEPTION 'valid_withdrawal_destination_required' USING ERRCODE = '22023';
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

CREATE OR REPLACE FUNCTION public.admin_decide_recharge(
  p_num bigint,
  p_approve boolean
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_request public.recharge%ROWTYPE;
  v_user_id uuid;
BEGIN
  IF NOT public.is_balance_admin() THEN
    RAISE EXCEPTION 'admin_only' USING ERRCODE = '42501';
  END IF;

  SELECT recharge.*
  INTO v_request
  FROM public.recharge AS recharge
  WHERE recharge.num = p_num
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'recharge_not_found' USING ERRCODE = 'P0002';
  END IF;

  IF v_request.termine IS TRUE THEN
    IF p_approve IS TRUE THEN RETURN true; END IF;
    RAISE EXCEPTION 'recharge_already_approved' USING ERRCODE = 'P0001';
  END IF;
  IF v_request.rejete IS TRUE THEN
    IF p_approve IS FALSE THEN RETURN true; END IF;
    RAISE EXCEPTION 'recharge_already_rejected' USING ERRCODE = 'P0001';
  END IF;
  IF v_request.montant IS NULL OR v_request.montant <= 0 THEN
    RAISE EXCEPTION 'invalid_recharge_amount' USING ERRCODE = '22023';
  END IF;

  v_user_id := v_request.id::uuid;
  IF p_approve IS NULL THEN
    RAISE EXCEPTION 'approval_decision_required' USING ERRCODE = '22023';
  END IF;

  IF p_approve THEN
    UPDATE public."user" AS profile
    SET solde = coalesce(profile.solde, 0) + v_request.montant,
        tt_recharge = coalesce(profile.tt_recharge, 0) + v_request.montant
    WHERE profile.id = v_user_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'profile_not_found' USING ERRCODE = 'P0002';
    END IF;
    UPDATE public.recharge
    SET traitement = false,
        termine = true,
        rejete = false,
        admin_reviewed_by = auth.uid(),
        admin_reviewed_at = now()
    WHERE num = p_num;
  ELSE
    UPDATE public.recharge
    SET traitement = false,
        termine = false,
        rejete = true,
        admin_reviewed_by = auth.uid(),
        admin_reviewed_at = now()
    WHERE num = p_num;
  END IF;

  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_decide_withdrawal(
  p_num bigint,
  p_action text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_request public.retrait%ROWTYPE;
  v_user_id uuid;
BEGIN
  IF NOT public.is_balance_admin() THEN
    RAISE EXCEPTION 'admin_only' USING ERRCODE = '42501';
  END IF;
  IF p_action IS NULL OR p_action NOT IN ('paid', 'reject') THEN
    RAISE EXCEPTION 'action_must_be_paid_or_reject' USING ERRCODE = '22023';
  END IF;

  SELECT retrait.*
  INTO v_request
  FROM public.retrait AS retrait
  WHERE retrait.num = p_num
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'withdrawal_not_found' USING ERRCODE = 'P0002';
  END IF;

  IF v_request.termine IS TRUE THEN
    IF p_action = 'paid' THEN RETURN true; END IF;
    RAISE EXCEPTION 'withdrawal_already_paid' USING ERRCODE = 'P0001';
  END IF;
  IF v_request.rejete IS TRUE THEN
    IF p_action = 'reject' THEN RETURN true; END IF;
    RAISE EXCEPTION 'withdrawal_already_rejected' USING ERRCODE = 'P0001';
  END IF;
  IF v_request.montant IS NULL OR v_request.montant <= 0 THEN
    RAISE EXCEPTION 'invalid_withdrawal_amount' USING ERRCODE = '22023';
  END IF;

  v_user_id := v_request.id::uuid;
  IF p_action = 'reject' THEN
    IF v_request.solde_reserve IS NOT TRUE THEN
      RAISE EXCEPTION 'withdrawal_balance_not_reserved' USING ERRCODE = 'P0001';
    END IF;
    UPDATE public."user" AS profile
    SET solde = coalesce(profile.solde, 0) + v_request.montant
    WHERE profile.id = v_user_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'profile_not_found' USING ERRCODE = 'P0002';
    END IF;
    UPDATE public.retrait
    SET traitement = false,
        termine = false,
        rejete = true,
        solde_reserve = false,
        admin_reviewed_by = auth.uid(),
        admin_reviewed_at = now()
    WHERE num = p_num;
  ELSE
    UPDATE public."user" AS profile
    SET tt_retrait = coalesce(profile.tt_retrait, 0) + v_request.montant
    WHERE profile.id = v_user_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'profile_not_found' USING ERRCODE = 'P0002';
    END IF;
    UPDATE public.retrait
    SET traitement = false,
        termine = true,
        rejete = false,
        solde_reserve = false,
        frais = coalesce(
          v_request.frais,
          round(v_request.montant::numeric * 0.10)::integer
        ),
        montant_net = coalesce(
          v_request.montant_net,
          v_request.montant
            - coalesce(
                v_request.frais,
                round(v_request.montant::numeric * 0.10)::integer
              )
        ),
        admin_reviewed_by = auth.uid(),
        admin_reviewed_at = now()
    WHERE num = p_num;
  END IF;

  RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION public.request_recharge(uuid, integer, text, text)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.request_withdrawal(uuid, integer, text, text)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.admin_decide_recharge(bigint, boolean)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.admin_decide_withdrawal(bigint, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.request_recharge(uuid, integer, text, text)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_withdrawal(uuid, integer, text, text)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_decide_recharge(bigint, boolean)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_decide_withdrawal(bigint, text)
  TO authenticated;

DROP POLICY IF EXISTS "Enable delete for users based on user_id" ON public.recharge;
DROP POLICY IF EXISTS "Enable insert for users based on user_id" ON public.recharge;
DROP POLICY IF EXISTS "Enable users to view their own data only" ON public.recharge;
DROP POLICY IF EXISTS "user can update their own recharge" ON public.recharge;
DROP POLICY IF EXISTS "Enable delete for users based on user_id" ON public.retrait;
DROP POLICY IF EXISTS "Enable insert for users based on user_id" ON public.retrait;
DROP POLICY IF EXISTS "Enable users to view their own data only" ON public.retrait;
DROP POLICY IF EXISTS "Users can update their own retrait" ON public.retrait;
DROP POLICY IF EXISTS balance_requests_select_owner_or_admin ON public.recharge;
DROP POLICY IF EXISTS withdrawal_requests_select_owner_or_admin ON public.retrait;

ALTER TABLE public.recharge ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.retrait ENABLE ROW LEVEL SECURITY;

CREATE POLICY balance_requests_select_owner_or_admin
  ON public.recharge
  FOR SELECT
  TO authenticated
  USING (id = auth.uid()::text OR public.is_balance_admin());
CREATE POLICY withdrawal_requests_select_owner_or_admin
  ON public.retrait
  FOR SELECT
  TO authenticated
  USING (id = auth.uid()::text OR public.is_balance_admin());

REVOKE INSERT, UPDATE, DELETE ON TABLE public.recharge FROM anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.retrait FROM anon, authenticated;
GRANT SELECT ON TABLE public.recharge TO authenticated;
GRANT SELECT ON TABLE public.retrait TO authenticated;
