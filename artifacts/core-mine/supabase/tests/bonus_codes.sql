-- Caller sets core_mine.test_user_id inside BEGIN and MUST finish with ROLLBACK.
-- All balances, Auth fixtures, admin grants, codes and claims are temporary.
DO $test$
DECLARE
  u uuid := current_setting('core_mine.test_user_id')::uuid;
  u2 uuid := gen_random_uuid();
  s uuid := gen_random_uuid(); s2 uuid := gen_random_uuid();
  c1 jsonb; c2 jsonb; c3 jsonb; c4 jsonb; r jsonb;
  prefix text := 'TEST-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
  denied boolean; i integer; checks integer := 0;
BEGIN
  IF EXISTS(SELECT 1 FROM private.balance_admins WHERE user_id=u) THEN
    RAISE EXCEPTION 'Dedicated ordinary test account required';
  END IF;
  INSERT INTO auth.users(id) VALUES(u2);
  INSERT INTO public."user"(id,solde) VALUES(u2,0);
  UPDATE public."user" SET solde=0 WHERE id=u;
  INSERT INTO auth.sessions(id,user_id) VALUES(s,u),(s2,u2);
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  PERFORM set_config('request.jwt.claims',jsonb_build_object(
    'sub',u,'role','authenticated','session_id',s)::text,true);
  SET LOCAL ROLE authenticated;
  FOR i IN 1..3 LOOP
    denied:=false;
    BEGIN
      CASE i
        WHEN 1 THEN PERFORM public.admin_create_bonus_code(100,1,prefix);
        WHEN 2 THEN PERFORM public.admin_list_bonus_codes();
        WHEN 3 THEN PERFORM public.admin_delete_bonus_code(gen_random_uuid());
      END CASE;
    EXCEPTION WHEN insufficient_privilege THEN denied:=true;
    END;
    IF NOT denied THEN RAISE EXCEPTION 'Non-admin management permitted'; END IF;
    checks:=checks+1;
  END LOOP;
  denied:=false;
  BEGIN PERFORM * FROM private.bonus_codes;
  EXCEPTION WHEN insufficient_privilege THEN denied:=true;
  END;
  IF NOT denied THEN RAISE EXCEPTION 'Private codes exposed'; END IF;
  checks:=checks+1;
  RESET ROLE;
  INSERT INTO private.balance_admins(user_id) VALUES(u);
  INSERT INTO private.admin_access_codes(user_id,code_hash,grant_session_id,grant_until)
    VALUES(u,'temporary-unusable-hash',s,now()+interval '15 minutes');
  SET LOCAL ROLE authenticated;
  c1:=public.admin_create_bonus_code(100,1,prefix||'-1');
  c2:=public.admin_create_bonus_code(50,2,prefix||'-2');
  c3:=public.admin_create_bonus_code(25,2,prefix||'-3');
  c4:=public.admin_create_bonus_code(1,1,NULL);
  IF c4->>'code' !~ '^[A-F0-9]{16}$' THEN
    RAISE EXCEPTION 'Generated code entropy/format incorrect';
  END IF;
  IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.admin_list_bonus_codes()) x
    WHERE x->>'id'=c1->>'id') THEN RAISE EXCEPTION 'Admin list missing code'; END IF;
  checks:=checks+2;
  denied:=false;
  BEGIN PERFORM public.admin_create_bonus_code(0,1,NULL);
  EXCEPTION WHEN invalid_parameter_value THEN denied:=true;
  END;
  IF NOT denied THEN RAISE EXCEPTION 'Invalid amount accepted'; END IF;
  checks:=checks+1;
  RESET ROLE;
  DELETE FROM private.balance_admins WHERE user_id=u;
  SET LOCAL ROLE authenticated;
  r:=public.redeem_bonus_code(' '||lower(c1->>'code')||' ');
  IF (r->>'amount')::bigint<>100 OR (r->>'balance')::real<>100 THEN
    RAISE EXCEPTION 'First credit incorrect';
  END IF;
  r:=public.redeem_bonus_code(c1->>'code');
  IF r->>'code'<>'bonus_code_already_used'
     OR (SELECT solde FROM public."user" WHERE id=u)<>100 THEN
    RAISE EXCEPTION 'Duplicate credit permitted';
  END IF;
  r:=public.redeem_bonus_code(c2->>'code');
  IF (r->>'balance')::real<>150 THEN
    RAISE EXCEPTION 'One-use rule incorrectly applied across all codes';
  END IF;
  checks:=checks+3;
  PERFORM set_config('request.jwt.claim.sub',u2::text,true);
  PERFORM set_config('request.jwt.claims',jsonb_build_object(
    'sub',u2,'role','authenticated','session_id',s2)::text,true);
  r:=public.redeem_bonus_code(c1->>'code');
  IF r->>'code'<>'bonus_code_exhausted'
     OR (SELECT solde FROM public."user" WHERE id=u2)<>0 THEN
    RAISE EXCEPTION 'Activation cap bypassed';
  END IF;
  r:=public.redeem_bonus_code(c2->>'code');
  IF (r->>'balance')::real<>50 THEN
    RAISE EXCEPTION 'Second authorized activation rejected';
  END IF;
  checks:=checks+2;
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  PERFORM set_config('request.jwt.claims',jsonb_build_object(
    'sub',u,'role','authenticated','session_id',s)::text,true);
  r:=public.redeem_bonus_code(c3->>'code');
  IF (r->>'balance')::real<>175 THEN RAISE EXCEPTION 'Third code failed'; END IF;
  RESET ROLE;
  INSERT INTO private.balance_admins(user_id) VALUES(u);
  SET LOCAL ROLE authenticated;
  IF NOT public.admin_delete_bonus_code((c3->>'id')::uuid) THEN
    RAISE EXCEPTION 'Admin deletion failed';
  END IF;
  IF (SELECT solde FROM public."user" WHERE id=u)<>175 THEN
    RAISE EXCEPTION 'Deletion reversed a credited bonus';
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(public.admin_list_bonus_codes()) x
    WHERE x->>'id'=c3->>'id') THEN RAISE EXCEPTION 'Deleted code still listed'; END IF;
  denied:=false;
  BEGIN PERFORM public.admin_create_bonus_code(25,2,c3->>'code');
  EXCEPTION WHEN invalid_parameter_value THEN denied:=true;
  END;
  IF NOT denied THEN RAISE EXCEPTION 'Deleted code reused to reset history'; END IF;
  checks:=checks+4;
  PERFORM set_config('request.jwt.claim.sub',u2::text,true);
  PERFORM set_config('request.jwt.claims',jsonb_build_object(
    'sub',u2,'role','authenticated','session_id',s2)::text,true);
  r:=public.redeem_bonus_code(c3->>'code');
  IF r->>'code'<>'bonus_code_invalid' THEN RAISE EXCEPTION 'Deleted code redeemed'; END IF;
  checks:=checks+1;

  -- The float4 wallet must never silently round away all/part of a credit.
  RESET ROLE;
  UPDATE public."user" SET solde=16777216 WHERE id=u;
  SET LOCAL ROLE authenticated;
  PERFORM set_config('request.jwt.claim.sub',u::text,true);
  PERFORM set_config('request.jwt.claims',jsonb_build_object(
    'sub',u,'role','authenticated','session_id',s)::text,true);
  r:=public.redeem_bonus_code(c4->>'code');
  IF r->>'code'<>'balance_precision_limit' THEN
    RAISE EXCEPTION 'Rounded credit silently accepted';
  END IF;
  checks:=checks+1;
  RESET ROLE;
  UPDATE public."user" SET solde=175 WHERE id=u;
  DELETE FROM private.bonus_redemption_attempts WHERE user_id=u;
  SET LOCAL ROLE authenticated;
  FOR i IN 1..10 LOOP
    r:=public.redeem_bonus_code('NO-SUCH-BONUS-CODE');
    IF r->>'code'<>'bonus_code_invalid' THEN RAISE EXCEPTION 'Invalid error incorrect'; END IF;
  END LOOP;
  r:=public.redeem_bonus_code(c4->>'code');
  IF r->>'code'<>'too_many_bonus_attempts'
     OR current_setting('response.status',true)<>'429' THEN
    RAISE EXCEPTION 'Redemption rate limit bypassed';
  END IF;
  RESET ROLE;
  IF EXISTS(SELECT 1 FROM private.bonus_code_redemptions
    WHERE code_id=(c4->>'id')::uuid) THEN RAISE EXCEPTION 'Failed attempt credited'; END IF;
  UPDATE private.bonus_redemption_attempts
    SET window_started=now()-interval '2 minutes' WHERE user_id=u;
  SET LOCAL ROLE authenticated;
  r:=public.redeem_bonus_code(c4->>'code');
  IF (r->>'balance')::real<>176 THEN RAISE EXCEPTION 'Retry after cooldown failed'; END IF;
  checks:=checks+3;
  RESET ROLE;
  IF (SELECT activation_count FROM private.bonus_codes WHERE id=(c2->>'id')::uuid)<>2
    OR (SELECT count(*) FROM private.bonus_code_redemptions
      WHERE code_id=(c2->>'id')::uuid)<>2 THEN
    RAISE EXCEPTION 'Claim ledger/counter mismatch';
  END IF;
  DELETE FROM auth.sessions WHERE id=s;
  SET LOCAL ROLE authenticated;
  denied:=false;
  BEGIN PERFORM public.redeem_bonus_code(c1->>'code');
  EXCEPTION WHEN SQLSTATE 'PT401' THEN denied:=true;
  END;
  IF NOT denied THEN RAISE EXCEPTION 'Revoked session redeemed'; END IF;
  SET LOCAL ROLE anon;
  denied:=false;
  BEGIN PERFORM public.redeem_bonus_code(c1->>'code');
  EXCEPTION WHEN insufficient_privilege THEN denied:=true;
  END;
  IF NOT denied THEN RAISE EXCEPTION 'Anonymous redemption permitted'; END IF;
  RESET ROLE;
  checks:=checks+3;
  PERFORM set_config('core_mine.test_results',
    jsonb_build_object('passed',checks,'all_changes','rollback_required')::text,true);
END;
$test$;
