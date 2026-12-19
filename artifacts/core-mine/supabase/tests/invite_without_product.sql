-- Run inside BEGIN, and always ROLLBACK. No real accounts or balances retained.
DO $test$
DECLARE
  sponsor uuid := gen_random_uuid();
  recruit uuid := gen_random_uuid();
  recruit_without_referral uuid := gen_random_uuid();
  session_id uuid := gen_random_uuid();
  no_referral_session_id uuid := gen_random_uuid();
  code text := 'TEST-' || replace(gen_random_uuid()::text, '-', '');
  rejected boolean;
  result boolean;
  before_bonus real;
BEGIN
  INSERT INTO auth.users(id) VALUES(sponsor), (recruit), (recruit_without_referral);
  INSERT INTO public."user"(id, code_invitation, has_purchased_product, solde_bonus)
    VALUES(sponsor, code, false, 0);
  INSERT INTO auth.sessions(id,user_id)
    VALUES(session_id,recruit), (no_referral_session_id,recruit_without_referral);
  SET LOCAL ROLE anon;
  IF NOT public.is_valid_invitation_code(' ' || code || ' ') THEN
    RAISE EXCEPTION 'Code of sponsor without product rejected';
  END IF;
  IF public.is_valid_invitation_code('') OR
     public.is_valid_invitation_code(NULL) OR
     public.is_valid_invitation_code('MISSING-' || code) THEN
    RAISE EXCEPTION 'Invalid invitation accepted';
  END IF;
  RESET ROLE;

  PERFORM set_config(
    'request.jwt.claim.sub', recruit_without_referral::text, true);
  PERFORM set_config('request.jwt.claims', jsonb_build_object(
    'sub',recruit_without_referral,'role','authenticated',
    'session_id',no_referral_session_id)::text,true);
  SET LOCAL ROLE authenticated;
  result := public.initialize_profile('', 'Test', '', '');
  IF result IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Profile initialization without referral failed';
  END IF;
  RESET ROLE;
  IF NOT EXISTS (SELECT 1 FROM public."user"
    WHERE id=recruit_without_referral
      AND parrain_id IS NULL
      AND code_parrain IS NULL) THEN
    RAISE EXCEPTION 'Profile without referral was not saved correctly';
  END IF;
  IF (SELECT count(*) FROM public.gains_cm
      WHERE id=recruit_without_referral::text) <> 5 THEN
    RAISE EXCEPTION 'Reward levels were not initialized without referral';
  END IF;

  PERFORM set_config('request.jwt.claim.sub', recruit::text, true);
  PERFORM set_config('request.jwt.claims', jsonb_build_object(
    'sub',recruit,'role','authenticated','session_id',session_id)::text,true);
  SET LOCAL ROLE authenticated;
  rejected := false;
  BEGIN
    PERFORM public.initialize_profile('MISSING-' || code, 'Test', '', '');
  EXCEPTION WHEN invalid_parameter_value THEN rejected := true;
  END;
  IF NOT rejected THEN RAISE EXCEPTION 'Unknown referral allowed'; END IF;
  result := public.initialize_profile(code, 'Test', '', '');
  IF result IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Profile initialization failed';
  END IF;
  RESET ROLE;
  IF NOT EXISTS (SELECT 1 FROM public."user"
    WHERE id=recruit AND parrain_id=sponsor AND code_parrain=code) THEN
    RAISE EXCEPTION 'Referral relationship not saved';
  END IF;
  IF (SELECT count(*) FROM public.gains_cm WHERE id=recruit::text) <> 5 THEN
    RAISE EXCEPTION 'Reward levels not initialized';
  END IF;
  SELECT solde_bonus INTO before_bonus FROM public."user" WHERE id=sponsor;
  SET LOCAL ROLE authenticated;
  IF NOT public.can_current_user_invite() THEN
    RAISE EXCEPTION 'New user without product cannot invite';
  END IF;
  result := public.initialize_profile(code, 'Test', '', '');
  RESET ROLE;
  IF (SELECT solde_bonus FROM public."user" WHERE id=sponsor)
     IS DISTINCT FROM before_bonus THEN
    RAISE EXCEPTION 'Repeated initialization duplicated sponsor bonus';
  END IF;
END;
$test$;
SELECT 'Optional referral: registration with and without a referral, validation, rewards and idempotence passed' AS result;
