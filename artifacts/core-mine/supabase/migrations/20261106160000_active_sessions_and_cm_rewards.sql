BEGIN;

-- A signed JWT is not proof that its Auth session is still live. Check the
-- server-owned session row, including its owner and any absolute expiration.
CREATE OR REPLACE FUNCTION public.current_session_is_active()
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_session_id uuid;
  v_user_id uuid := auth.uid();
BEGIN
  IF v_user_id IS NULL THEN
    RETURN false;
  END IF;
  BEGIN
    v_session_id := nullif(auth.jwt() ->> 'session_id', '')::uuid;
  EXCEPTION WHEN invalid_text_representation THEN
    RETURN false;
  END;
  RETURN EXISTS (
    SELECT 1 FROM auth.sessions AS session
    WHERE session.id = v_session_id
      AND session.user_id = v_user_id
      AND (session.not_after IS NULL OR session.not_after > now())
  );
END;
$function$;
REVOKE ALL ON FUNCTION public.current_session_is_active() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.current_session_is_active() TO authenticated;

-- Runs before every PostgREST request, including SECURITY DEFINER RPCs.
-- Anonymous public data and trusted service-role requests retain their access.
CREATE OR REPLACE FUNCTION public.require_active_session()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF auth.role() = 'authenticated'
     AND NOT public.current_session_is_active() THEN
    RAISE SQLSTATE 'PT401'
      USING MESSAGE = 'session_revoked',
        DETAIL = 'This session is no longer active. Sign in again.';
  END IF;
END;
$function$;
REVOKE ALL ON FUNCTION public.require_active_session() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.require_active_session()
  TO anon, authenticated, service_role;

-- Preserve any unrelated pre-request hook rather than silently replacing it.
DO $migration$
DECLARE
  v_existing text;
  v_table record;
BEGIN
  SELECT option_value INTO v_existing
  FROM pg_db_role_setting AS settings
  CROSS JOIN LATERAL pg_options_to_table(settings.setconfig)
  WHERE settings.setrole = 'authenticator'::regrole
    AND option_name = 'pgrst.db_pre_request';
  IF v_existing IS NOT NULL
     AND v_existing <> 'public.require_active_session' THEN
    RAISE EXCEPTION 'An existing PostgREST pre-request hook must be composed first';
  END IF;

  -- Defense in depth for ordinary table reads/writes and RLS-aware consumers.
  -- Restrictive policies cannot be bypassed by an existing permissive policy.
  FOR v_table IN
    SELECT class.relname FROM pg_class AS class
    JOIN pg_namespace AS namespace ON namespace.oid = class.relnamespace
    WHERE namespace.nspname = 'public'
      AND class.relkind IN ('r', 'p') AND class.relrowsecurity
  LOOP
    EXECUTE format(
      'DROP POLICY IF EXISTS active_session_required ON public.%I',
      v_table.relname);
    EXECUTE format(
      'CREATE POLICY active_session_required ON public.%I
       AS RESTRICTIVE FOR ALL TO authenticated
       USING ((SELECT public.current_session_is_active()))
       WITH CHECK ((SELECT public.current_session_is_active()))',
      v_table.relname);
  END LOOP;
END;
$migration$;

ALTER ROLE authenticator SET pgrst.db_pre_request = 'public.require_active_session';

CREATE OR REPLACE FUNCTION public.activate_cm_reward(p_num bigint)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_reward public.gains_cm%ROWTYPE;
  v_profile public."user"%ROWTYPE;
  v_referral_count bigint;
  v_expected_rate double precision;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  -- Also enforce revocation when called outside PostgREST.
  PERFORM public.require_active_session();

  SELECT gain.* INTO v_reward
  FROM public.gains_cm AS gain
  WHERE gain.num = p_num AND gain.id = v_user_id::text
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'cm_reward_not_found' USING ERRCODE = 'P0002';
  END IF;

  SELECT profile.* INTO v_profile
  FROM public."user" AS profile
  WHERE profile.id = v_user_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'profile_not_found' USING ERRCODE = 'P0002';
  END IF;

  v_expected_rate := CASE v_reward."niv_cmF"
    WHEN 1 THEN 0.05 WHEN 2 THEN 0.10 WHEN 3 THEN 0.20
    WHEN 4 THEN 0.50 WHEN 5 THEN 1.00 ELSE NULL
  END;
  IF v_expected_rate IS NULL
     OR v_reward.taux IS DISTINCT FROM v_expected_rate
     OR v_reward."qts_F" IS NULL THEN
    RAISE EXCEPTION 'invalid_cm_reward' USING ERRCODE = '22023';
  END IF;

  SELECT count(*) INTO v_referral_count
  FROM public."user" AS invitee
  WHERE invitee.code_parrain = v_profile.code_invitation;
  IF v_referral_count < v_reward."qts_F" THEN
    RAISE EXCEPTION 'cm_referral_threshold_not_met' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.produit_user AS position
  SET revenu = position.revenu * (1 + v_expected_rate)
  WHERE position.id = v_user_id::text AND position.revenu IS NOT NULL;
  UPDATE public."user" AS profile
  SET niveau_cm = v_reward."niv_cmF"
  WHERE profile.id = v_user_id;
  DELETE FROM public.gains_cm WHERE num = p_num;
  RETURN true;
END;
$function$;
REVOKE ALL ON FUNCTION public.activate_cm_reward(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.activate_cm_reward(bigint) TO authenticated;

NOTIFY pgrst, 'reload config';
NOTIFY pgrst, 'reload schema';
COMMIT;
