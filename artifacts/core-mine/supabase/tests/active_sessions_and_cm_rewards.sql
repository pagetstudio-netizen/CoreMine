-- Caller must set core_mine.test_user_id to the authorized test account ID
-- inside a transaction. All fixtures and reward changes MUST be rolled back.
DO $test$
DECLARE
  v_user uuid := current_setting('core_mine.test_user_id')::uuid;
  v_session uuid := gen_random_uuid();
  v_num bigint := -9000000000000000000 + (random() * 1000000)::bigint;
  v_claims jsonb;
  v_other_user uuid := gen_random_uuid();
  v_blocked boolean;
  v_checks integer := 0;
  v_revenue real;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public."user" WHERE id = v_user) THEN
    RAISE EXCEPTION 'Dedicated test profile required';
  END IF;
  INSERT INTO auth.sessions(id, user_id, not_after)
    VALUES (v_session, v_user, now() + interval '10 minutes');
  INSERT INTO public.produit_user(num, id, revenu)
    VALUES (v_num, v_user::text, 100);
  INSERT INTO public.gains_cm(num, id, "niv_cmF", "qts_F", taux)
    VALUES (v_num, v_user::text, 1, 0, 0.05);

  v_claims := jsonb_build_object('sub', v_user, 'role', 'authenticated',
    'session_id', v_session);
  PERFORM set_config('request.jwt.claim.sub', v_user::text, true);
  PERFORM set_config('request.jwt.claims', v_claims::text, true);
  SET LOCAL ROLE authenticated;
  IF NOT public.current_session_is_active() THEN
    RAISE EXCEPTION 'Live owned session rejected';
  END IF;
  PERFORM public.require_active_session();
  IF (SELECT count(*) FROM public."user" WHERE id = v_user) <> 1 THEN
    RAISE EXCEPTION 'Live session cannot read own profile';
  END IF;
  v_checks := v_checks + 3;

  -- Successful activation exercises the formerly broken mixed-case fields.
  IF public.activate_cm_reward(v_num) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Eligible reward failed';
  END IF;
  SELECT revenu INTO v_revenue FROM public.produit_user WHERE num = v_num;
  IF v_revenue IS DISTINCT FROM 105::real
     OR (SELECT niveau_cm FROM public."user" WHERE id = v_user)
          IS DISTINCT FROM 1::bigint
     OR EXISTS (SELECT 1 FROM public.gains_cm WHERE num = v_num) THEN
    RAISE EXCEPTION 'Reward income, level or consumption incorrect';
  END IF;
  v_checks := v_checks + 2;
  v_blocked := false;
  BEGIN
    PERFORM public.activate_cm_reward(v_num);
  EXCEPTION WHEN SQLSTATE 'P0002' THEN v_blocked := true;
  END;
  IF NOT v_blocked
     OR (SELECT revenu FROM public.produit_user WHERE num = v_num)
          IS DISTINCT FROM 105::real THEN
    RAISE EXCEPTION 'Consumed reward replay allowed';
  END IF;
  v_checks := v_checks + 1;

  RESET ROLE;
  INSERT INTO public.gains_cm(num, id, "niv_cmF", "qts_F", taux)
    VALUES (v_num, v_user::text, 1, 9223372036854775807, 0.05);
  SET LOCAL ROLE authenticated;
  v_blocked := false;
  BEGIN
    PERFORM public.activate_cm_reward(v_num);
  EXCEPTION WHEN SQLSTATE 'P0001' THEN v_blocked := true;
  END;
  IF NOT v_blocked THEN RAISE EXCEPTION 'Referral threshold bypass'; END IF;
  v_checks := v_checks + 1;

  RESET ROLE;
  UPDATE public.gains_cm SET "qts_F" = 0, taux = 0.06 WHERE num = v_num;
  SET LOCAL ROLE authenticated;
  v_blocked := false;
  BEGIN
    PERFORM public.activate_cm_reward(v_num);
  EXCEPTION WHEN SQLSTATE '22023' THEN v_blocked := true;
  END;
  IF NOT v_blocked THEN RAISE EXCEPTION 'Invalid rate accepted'; END IF;
  v_checks := v_checks + 1;

  RESET ROLE;
  UPDATE public.gains_cm SET id = gen_random_uuid()::text, taux = 0.05
    WHERE num = v_num;
  SET LOCAL ROLE authenticated;
  v_blocked := false;
  BEGIN
    PERFORM public.activate_cm_reward(v_num);
  EXCEPTION WHEN SQLSTATE 'P0002' THEN v_blocked := true;
  END;
  IF NOT v_blocked THEN RAISE EXCEPTION 'Foreign reward accepted'; END IF;
  v_checks := v_checks + 1;

  -- Missing, malformed and other-owner session claims all fail closed.
  PERFORM set_config('request.jwt.claims',
    (v_claims - 'session_id')::text, true);
  IF public.current_session_is_active() THEN
    RAISE EXCEPTION 'Missing session ID accepted';
  END IF;
  PERFORM set_config('request.jwt.claims',
    (v_claims || '{"session_id":"invalid-uuid"}'::jsonb)::text, true);
  IF public.current_session_is_active() THEN
    RAISE EXCEPTION 'Malformed session ID accepted';
  END IF;
  PERFORM set_config('request.jwt.claims',
    (v_claims || jsonb_build_object('session_id',gen_random_uuid()))::text, true);
  IF public.current_session_is_active() THEN
    RAISE EXCEPTION 'Unknown session ID accepted';
  END IF;
  v_checks := v_checks + 3;

  -- Bind a real session to its actual owner, not just a supplied session ID.
  PERFORM set_config('request.jwt.claim.sub', v_other_user::text, true);
  PERFORM set_config('request.jwt.claims',
    (v_claims || jsonb_build_object('sub',v_other_user))::text, true);
  IF public.current_session_is_active() THEN
    RAISE EXCEPTION 'Session owner mismatch accepted';
  END IF;
  v_checks := v_checks + 1;
  PERFORM set_config('request.jwt.claim.sub', v_user::text, true);
  PERFORM set_config('request.jwt.claims', v_claims::text, true);
  RESET ROLE;
  UPDATE auth.sessions SET user_id = v_user, not_after = now() - interval '1 second'
    WHERE id = v_session;
  SET LOCAL ROLE authenticated;
  IF public.current_session_is_active() THEN
    RAISE EXCEPTION 'Expired session accepted';
  END IF;
  v_checks := v_checks + 1;

  RESET ROLE;
  DELETE FROM auth.sessions WHERE id = v_session;
  SET LOCAL ROLE authenticated;
  IF public.current_session_is_active() THEN
    RAISE EXCEPTION 'Revoked session accepted';
  END IF;
  v_blocked := false;
  BEGIN
    PERFORM public.require_active_session();
  EXCEPTION WHEN SQLSTATE 'PT401' THEN v_blocked := true;
  END;
  IF NOT v_blocked THEN RAISE EXCEPTION 'Pre-request revocation bypass'; END IF;
  IF EXISTS (SELECT 1 FROM public."user" WHERE id = v_user) THEN
    RAISE EXCEPTION 'RLS exposes profile to revoked session';
  END IF;
  v_blocked := false;
  BEGIN
    PERFORM public.activate_cm_reward(v_num);
  EXCEPTION WHEN SQLSTATE 'PT401' THEN v_blocked := true;
  END;
  IF NOT v_blocked THEN RAISE EXCEPTION 'Revoked session called reward RPC'; END IF;
  v_checks := v_checks + 4;

  PERFORM set_config('request.jwt.claim.sub', '', true);
  PERFORM set_config('request.jwt.claims', '{"role":"anon"}', true);
  SET LOCAL ROLE anon;
  PERFORM public.require_active_session();
  RESET ROLE;
  v_checks := v_checks + 1;
  PERFORM set_config('core_mine.test_results',
    jsonb_build_object('passed',v_checks,'fixture_changes','rollback_required')::text,
    true);
END;
$test$;
