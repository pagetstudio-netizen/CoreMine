-- Execute within a transaction with core_mine.test_user_id set, then ROLLBACK.
-- Uses only temporary membership/code/session fixtures for the dedicated user.
DO $test$
DECLARE
  v_user uuid := current_setting('core_mine.test_user_id')::uuid;
  v_session uuid := gen_random_uuid();
  v_other_session uuid := gen_random_uuid();
  v_code text := lpad((100000 + floor(random()*800000))::text,6,'0');
  v_new_code text := lpad((100000 + floor(random()*800000))::text,6,'0');
  v_denied boolean;
  v_success boolean;
  v_attempt integer;
  v_failed integer;
  v_locked timestamptz;
  v_hash text;
  v_checks integer := 0;
BEGIN
  IF EXISTS (SELECT 1 FROM private.balance_admins WHERE user_id=v_user) THEN
    RAISE EXCEPTION 'Tests require the dedicated ordinary account';
  END IF;
  INSERT INTO auth.sessions(id,user_id) VALUES(v_session,v_user),(v_other_session,v_user);
  PERFORM set_config('request.jwt.claim.sub',v_user::text,true);
  PERFORM set_config('request.jwt.claims',jsonb_build_object(
    'sub',v_user,'role','authenticated','session_id',v_session)::text,true);
  SET LOCAL ROLE authenticated;
  FOR v_attempt IN 1..3 LOOP
    v_denied := false;
    BEGIN
      CASE v_attempt
        WHEN 1 THEN PERFORM public.admin_verify_access_code(v_code);
        WHEN 2 THEN PERFORM public.admin_enroll_access_code(v_code);
        WHEN 3 THEN PERFORM public.admin_change_access_code(v_code,v_new_code);
      END CASE;
    EXCEPTION WHEN insufficient_privilege THEN
      IF SQLERRM <> 'admin_only' THEN RAISE; END IF;
      v_denied := true;
    END;
    IF NOT v_denied THEN RAISE EXCEPTION 'Non-admin allowed into code gate'; END IF;
    v_checks := v_checks+1;
  END LOOP;

  RESET ROLE;
  INSERT INTO private.balance_admins(user_id) VALUES(v_user);
  -- Enrollment must work without requiring an already unlocked admin session.
  SET LOCAL ROLE authenticated;
  v_success := public.admin_enroll_access_code(v_code);
  IF NOT v_success OR NOT public.is_balance_admin() THEN
    RAISE EXCEPTION 'Admin enrollment is circular or grant was not created';
  END IF;
  IF public.admin_enroll_access_code(v_new_code) THEN
    RAISE EXCEPTION 'Existing code overwritten by enrollment';
  END IF;
  v_checks := v_checks+2;

  -- Lower fixture bcrypt cost only inside this rolled-back test, never live.
  RESET ROLE;
  UPDATE private.admin_access_codes
    SET code_hash=extensions.crypt(v_code,extensions.gen_salt('bf',4)),
        grant_until=NULL,grant_session_id=NULL
    WHERE user_id=v_user;
  SET LOCAL ROLE authenticated;
  FOR v_attempt IN 1..5 LOOP
    PERFORM set_config('response.status','',true);
    IF public.admin_verify_access_code(lpad(v_attempt::text,6,'0')) THEN
      RAISE EXCEPTION 'Incorrect code accepted';
    END IF;
    RESET ROLE;
    SELECT failed_attempts,locked_until INTO v_failed,v_locked
      FROM private.admin_access_codes WHERE user_id=v_user;
    IF v_attempt<5 AND (v_failed<>v_attempt OR v_locked IS NOT NULL) THEN
      RAISE EXCEPTION 'Failed-attempt counter not persisted';
    END IF;
    IF v_attempt=5 AND (
      v_locked IS NULL OR v_locked<clock_timestamp()+interval '14 minutes'
      OR current_setting('response.status',true)<>'429') THEN
      RAISE EXCEPTION 'Fifth attempt must persist lock and HTTP 429';
    END IF;
    SET LOCAL ROLE authenticated;
    v_checks := v_checks+1;
  END LOOP;
  IF public.is_balance_admin() THEN RAISE EXCEPTION 'Failure kept an admin grant'; END IF;
  v_checks := v_checks+1;

  -- Changing Auth session or using another endpoint cannot bypass the lock.
  PERFORM set_config('request.jwt.claims',jsonb_build_object(
    'sub',v_user,'role','authenticated','session_id',v_other_session)::text,true);
  PERFORM set_config('response.status','',true);
  IF public.admin_verify_access_code(v_code)
     OR current_setting('response.status',true)<>'429' THEN
    RAISE EXCEPTION 'New session bypassed the account lock';
  END IF;
  IF public.admin_change_access_code(v_code,v_new_code) THEN
    RAISE EXCEPTION 'Change endpoint bypassed the account lock';
  END IF;
  IF public.admin_enroll_access_code(v_new_code) THEN
    RAISE EXCEPTION 'Enrollment reset a locked code';
  END IF;
  v_checks := v_checks+3;

  -- Repeat the reported 48 wrong codes against an admin, not a non-admin.
  FOR v_attempt IN 6..48 LOOP
    IF public.admin_verify_access_code(lpad(v_attempt::text,6,'0')) THEN
      RAISE EXCEPTION 'Burst bypassed lock';
    END IF;
  END LOOP;
  RESET ROLE;
  IF (SELECT locked_until FROM private.admin_access_codes WHERE user_id=v_user)
      IS DISTINCT FROM v_locked THEN
    RAISE EXCEPTION 'Burst changed lock expiry';
  END IF;
  v_checks := v_checks+1;

  -- No clock change: expire only the temporary fixture.
  UPDATE private.admin_access_codes SET locked_until=now()-interval '1 second'
    WHERE user_id=v_user;
  SET LOCAL ROLE authenticated;
  PERFORM set_config('response.status','',true);
  v_success := public.admin_verify_access_code(v_code);
  IF NOT v_success OR NOT public.is_balance_admin() THEN
    RAISE EXCEPTION 'Correct code failed after lock expiry';
  END IF;
  v_checks := v_checks+1;
  IF public.admin_change_access_code('000001',v_new_code) THEN
    RAISE EXCEPTION 'Wrong current code changed credential';
  END IF;
  RESET ROLE;
  IF (SELECT failed_attempts FROM private.admin_access_codes WHERE user_id=v_user)<>1 THEN
    RAISE EXCEPTION 'Change endpoint did not share attempt counter';
  END IF;
  SET LOCAL ROLE authenticated;
  v_success := public.admin_change_access_code(v_code,v_new_code);
  IF NOT v_success THEN
    RAISE EXCEPTION 'Legitimate code change failed';
  END IF;
  IF NOT public.admin_verify_access_code(v_new_code) THEN
    RAISE EXCEPTION 'Changed code cannot unlock admin access';
  END IF;
  v_checks := v_checks+2;

  RESET ROLE;
  SELECT code_hash INTO v_hash FROM private.admin_access_codes WHERE user_id=v_user;
  IF v_hash=v_new_code OR extensions.crypt(v_new_code,v_hash)<>v_hash THEN
    RAISE EXCEPTION 'Credential hash incorrect';
  END IF;
  DELETE FROM auth.sessions WHERE id=v_other_session;
  SET LOCAL ROLE authenticated;
  v_denied := false;
  BEGIN
    PERFORM public.admin_verify_access_code(v_new_code);
  EXCEPTION WHEN SQLSTATE 'PT401' THEN v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'Revoked session accepted'; END IF;
  RESET ROLE;
  v_checks := v_checks+2;
  PERFORM set_config('core_mine.test_results',
    jsonb_build_object('passed',v_checks,'burst_codes_checked',48)::text,true);
END;
$test$;
