BEGIN;

ALTER TABLE public."user"
  ADD COLUMN IF NOT EXISTS bonus_streak_day integer NOT NULL DEFAULT 0;

DO $block$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_constraint
    WHERE conrelid = 'public."user"'::regclass
      AND conname = 'user_bonus_streak_day_check'
  ) THEN
    ALTER TABLE public."user"
      ADD CONSTRAINT user_bonus_streak_day_check
      CHECK (bonus_streak_day BETWEEN 0 AND 7);
  END IF;
END;
$block$;

CREATE OR REPLACE FUNCTION public.get_agent_level1_product_user_count()
RETURNS bigint
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT pg_catalog.count(DISTINCT referral.filleul_id)
  FROM public.parrainage AS referral
  JOIN public."user" AS referred_user
    ON referred_user.id = referral.filleul_id
  WHERE referral.parrain_id = auth.uid()
    AND referral.niveau = 1
    AND EXISTS (
      SELECT 1
      FROM public.produit_user AS position
      WHERE position.id = referral.filleul_id::text
        AND position.expires_at > pg_catalog.now()
    );
$function$;
REVOKE ALL ON FUNCTION public.get_agent_level1_product_user_count()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_agent_level1_product_user_count()
  TO authenticated;

CREATE OR REPLACE FUNCTION public.claim_daily_bonus(p_amount integer)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_today date := (pg_catalog.now() AT TIME ZONE 'Africa/Lagos')::date;
  v_last_claimed_on date;
  v_previous_streak_day integer;
  v_current_day integer;
  v_reward integer;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;

  SELECT
    coalesce(profile.bonus_streak_day, 0),
    profile.bonus_claimed_on
  INTO v_previous_streak_day, v_last_claimed_on
  FROM public."user" AS profile
  WHERE profile.id = v_user_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'profile_not_found' USING ERRCODE = 'P0002';
  END IF;

  IF v_last_claimed_on = v_today THEN
    RAISE EXCEPTION 'daily_reward_already_claimed' USING ERRCODE = 'P0001';
  END IF;

  IF v_last_claimed_on = v_today - 1
     AND v_previous_streak_day BETWEEN 1 AND 7 THEN
    v_current_day := CASE
      WHEN v_previous_streak_day = 7 THEN 1
      ELSE v_previous_streak_day + 1
    END;
  ELSE
    v_current_day := 1;
  END IF;

  v_reward := CASE v_current_day
    WHEN 1 THEN 10
    WHEN 2 THEN 20
    WHEN 3 THEN 50
    WHEN 4 THEN 80
    WHEN 5 THEN 150
    WHEN 6 THEN 200
    ELSE 500
  END;

  IF p_amount IS DISTINCT FROM v_reward THEN
    RAISE EXCEPTION 'daily_reward_amount_mismatch' USING ERRCODE = '22023';
  END IF;

  UPDATE public."user" AS profile
  SET solde = coalesce(profile.solde, 0) + v_reward,
      "bonus_reçu" = true,
      bonus_claimed_on = v_today,
      bonus_streak_day = v_current_day
  WHERE profile.id = v_user_id;

  RETURN v_reward;
END;
$function$;
REVOKE ALL ON FUNCTION public.claim_daily_bonus(integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.claim_daily_bonus(integer)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_dashboard_stats()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_stats jsonb;
  v_today date := (pg_catalog.now() AT TIME ZONE 'Africa/Lagos')::date;
BEGIN
  IF NOT public.is_balance_admin() THEN
    RAISE EXCEPTION 'admin_only' USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'users_total', count(*),
    'users_regular', count(*) FILTER (WHERE profile.role = 'user'),
    'users_promoter', count(*) FILTER (WHERE profile.role = 'promoter'),
    'users_admin', count(*) FILTER (WHERE profile.role = 'admin'),
    'users_banned', count(*) FILTER (WHERE profile.is_banned),
    'wallet_total', coalesce(sum(profile.solde), 0),
    'wallet_bonus_total', coalesce(sum(profile.solde_bonus), 0),
    'revenue_today', coalesce(sum(
      CASE
        WHEN profile.revenu_auj_jour = v_today THEN profile.revenu_auj
        ELSE 0
      END
    ), 0),
    'revenue_all_time', coalesce(sum(profile.tt_revenu), 0),
    'product_value_total', coalesce(sum(profile.valeur_produits), 0),
    'deposits_pending_count', (
      SELECT count(*) FROM public.recharge AS request
      WHERE request.termine IS NOT TRUE AND request.rejete IS NOT TRUE
    ),
    'deposits_pending_amount', (
      SELECT coalesce(sum(request.montant), 0) FROM public.recharge AS request
      WHERE request.termine IS NOT TRUE AND request.rejete IS NOT TRUE
    ),
    'deposits_approved_count', (
      SELECT count(*) FROM public.recharge AS request
      WHERE request.termine IS TRUE
    ),
    'deposits_approved_amount', (
      SELECT coalesce(sum(request.montant), 0) FROM public.recharge AS request
      WHERE request.termine IS TRUE
    ),
    'deposits_rejected_count', (
      SELECT count(*) FROM public.recharge AS request
      WHERE request.rejete IS TRUE
    ),
    'withdrawals_pending_count', (
      SELECT count(*) FROM public.retrait AS request
      WHERE request.termine IS NOT TRUE AND request.rejete IS NOT TRUE
    ),
    'withdrawals_pending_amount', (
      SELECT coalesce(sum(request.montant), 0) FROM public.retrait AS request
      WHERE request.termine IS NOT TRUE AND request.rejete IS NOT TRUE
    ),
    'withdrawals_approved_count', (
      SELECT count(*) FROM public.retrait AS request
      WHERE request.termine IS TRUE
    ),
    'withdrawals_approved_amount', (
      SELECT coalesce(sum(request.montant), 0) FROM public.retrait AS request
      WHERE request.termine IS TRUE
    ),
    'withdrawals_rejected_count', (
      SELECT count(*) FROM public.retrait AS request
      WHERE request.rejete IS TRUE
    ),
    'products_owned_count', (
      SELECT count(*) FROM public.produit_user
    ),
    'products_owned_value', (
      SELECT coalesce(sum(position.montant), 0) FROM public.produit_user AS position
    ),
    'daily_bonus_claims', (
      SELECT count(*) FROM public."user" AS profile
      WHERE profile.bonus_claimed_on = v_today
    ),
    'daily_bonus_paid', (
      SELECT coalesce(sum(
        CASE greatest(1, least(7, profile.bonus_streak_day))
          WHEN 1 THEN 10
          WHEN 2 THEN 20
          WHEN 3 THEN 50
          WHEN 4 THEN 80
          WHEN 5 THEN 150
          WHEN 6 THEN 200
          ELSE 500
        END
      ), 0)
      FROM public."user" AS profile
      WHERE profile.bonus_claimed_on = v_today
    )
  )
  INTO v_stats
  FROM public."user" AS profile;

  RETURN v_stats;
END;
$function$;

COMMIT;
