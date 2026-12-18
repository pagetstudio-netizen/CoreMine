-- Read-only feature probes; temporary access-grant changes are rolled back.
-- No profiles, transactions, balances or access codes are created.
BEGIN;
DO $test$
DECLARE
  v_admin uuid;
  v_session uuid := gen_random_uuid();
  v_profile jsonb;
  v_rows jsonb;
  v_table text;
  v_rpc text;
  v_status text;
  v_row record;
  v_count integer;
BEGIN
  SELECT code.user_id INTO v_admin
  FROM private.admin_access_codes AS code
  JOIN private.balance_admins AS admin ON admin.user_id = code.user_id
  JOIN public."user" AS profile ON profile.id = code.user_id
  JOIN auth.users AS account ON account.id = code.user_id
  WHERE account.banned_until IS NULL OR account.banned_until <= now()
  LIMIT 1;
  IF v_admin IS NULL THEN
    RAISE EXCEPTION 'An existing administrator with a code is required for these probes';
  END IF;
  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);
  PERFORM set_config('request.jwt.claims',
    jsonb_build_object('sub',v_admin,'session_id',v_session)::text, true);
  UPDATE private.admin_access_codes
  SET grant_until = now() + interval '1 minute', grant_session_id = v_session
  WHERE user_id = v_admin;

  IF NOT public.is_balance_admin_member() OR NOT public.is_balance_admin() THEN
    RAISE EXCEPTION 'admin_membership_or_code_guard_failed';
  END IF;
  v_profile := public.admin_get_user_profile(v_admin);
  IF v_profile->'profile'->>'id' IS DISTINCT FROM v_admin::text
     OR NOT (v_profile->'profile' ? 'whatsapp')
     OR NOT (v_profile->'profile' ? 'solde_bonus')
     OR NOT (v_profile->'profile' ? 'code_invitation')
     OR v_profile::text LIKE '%encrypted_password%' THEN
    RAISE EXCEPTION 'profile_fields_or_sensitive_data_test_failed';
  END IF;

  FOREACH v_table IN ARRAY ARRAY['recharge','retrait'] LOOP
    v_rpc := CASE v_table WHEN 'recharge' THEN 'admin_search_recharges'
      ELSE 'admin_search_withdrawals' END;
    FOREACH v_status IN ARRAY ARRAY['pending','approved','rejected'] LOOP
      EXECUTE format('SELECT public.%I($1, $2)', v_rpc)
        INTO v_rows USING v_status, '';
      IF jsonb_typeof(v_rows) <> 'array' OR jsonb_array_length(v_rows) > 250 THEN
        RAISE EXCEPTION 'search_shape_or_limit_failed';
      END IF;
      IF jsonb_array_length(v_rows) > 0 THEN
        -- Pick a known match from this status, then search by its full user ID.
        EXECUTE format('SELECT public.%I($1, $2)', v_rpc)
          INTO v_rows USING v_status, v_rows->0->>'id';
        IF jsonb_array_length(v_rows) = 0 THEN
          RAISE EXCEPTION 'user_id_search_failed';
        END IF;
      END IF;
      FOR v_row IN SELECT * FROM jsonb_array_elements(v_rows) LOOP
        IF (v_status='approved' AND (v_row.value->>'termine')::boolean IS NOT TRUE)
          OR (v_status='rejected' AND (v_row.value->>'rejete')::boolean IS NOT TRUE)
          OR (v_status='pending' AND (
            (v_row.value->>'traitement')::boolean IS NOT TRUE
            OR (v_row.value->>'termine')::boolean IS NOT FALSE
            OR (v_row.value->>'rejete')::boolean IS NOT FALSE)) THEN
          RAISE EXCEPTION 'search_status_filter_failed';
        END IF;
      END LOOP;
    END LOOP;
    EXECUTE format('SELECT public.%I($1, $2)', v_rpc)
      INTO v_rows USING 'pending', 'impossible-match-' || gen_random_uuid()::text;
    IF v_rows <> '[]'::jsonb THEN
      RAISE EXCEPTION 'empty_search_failed';
    END IF;
    -- Verify case-insensitive e-mail search without printing client details.
    FOR v_row IN EXECUTE format(
      'SELECT profile.email, request.id FROM public.%I request
       JOIN public."user" profile ON profile.id::text=request.id
       WHERE request.termine IS TRUE AND profile.email IS NOT NULL
       ORDER BY request.created_at DESC NULLS LAST LIMIT 1', v_table)
    LOOP
      EXECUTE format('SELECT public.%I($1, $2)', v_rpc)
        INTO v_rows USING 'approved', upper(v_row.email);
      IF jsonb_array_length(v_rows) = 0 THEN
        RAISE EXCEPTION 'email_search_failed';
      END IF;
    END LOOP;
  END LOOP;

  -- The session binding remains enforced even for a valid administrator.
  PERFORM set_config('request.jwt.claims',
    jsonb_build_object('sub',v_admin,'session_id',gen_random_uuid())::text, true);
  BEGIN
    PERFORM public.admin_get_user_profile(v_admin);
    RAISE EXCEPTION 'wrong_session_was_accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  -- Expired grants and non-administrators must not read any of the new data.
  UPDATE private.admin_access_codes SET grant_until=now()-interval '1 second'
    WHERE user_id=v_admin;
  FOR v_count IN 1..2 LOOP
    IF v_count=2 THEN
      PERFORM set_config('request.jwt.claim.sub',gen_random_uuid()::text,true);
    END IF;
    BEGIN
      PERFORM public.admin_get_user_profile(v_admin);
      RAISE EXCEPTION 'unauthorized_profile_read';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
      PERFORM public.admin_search_recharges('pending','');
      RAISE EXCEPTION 'unauthorized_deposit_search';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
      PERFORM public.admin_search_withdrawals('pending','');
      RAISE EXCEPTION 'unauthorized_withdrawal_search';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
  END LOOP;
  IF has_function_privilege('anon','public.admin_get_user_profile(uuid)','execute')
    OR has_function_privilege('anon','public.admin_search_recharges(text,text)','execute')
    OR has_function_privilege('anon','public.admin_search_withdrawals(text,text)','execute') THEN
    RAISE EXCEPTION 'anonymous_function_access';
  END IF;
END;
$test$;
ROLLBACK;
