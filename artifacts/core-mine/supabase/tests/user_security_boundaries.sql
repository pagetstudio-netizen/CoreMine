-- Run inside a transaction after setting the authorized test user's JWT claims.
-- SET LOCAL ROLE authenticated is essential: do not test as the database owner.
-- Every write probe is contained in a subtransaction that always rolls back.
SET LOCAL ROLE authenticated;
DO $test$
DECLARE
  v_user uuid := auth.uid();
  v_probe text;
  v_count bigint;
  v_allowed boolean;
  v_result jsonb := '[]'::jsonb;
BEGIN
  IF v_user IS NULL OR public.is_balance_admin_member() THEN
    RAISE EXCEPTION 'An authenticated ordinary test user is required';
  END IF;
  FOREACH v_probe IN ARRAY ARRAY[
    'UPDATE public."user" SET role=''admin'' WHERE id=auth.uid()',
    'UPDATE public."user" SET solde=999999999 WHERE id=auth.uid()',
    'INSERT INTO public."user"(id,email,role) VALUES(gen_random_uuid(),''audit@example.invalid'',''admin'')',
    'INSERT INTO private.balance_admins(user_id) VALUES(auth.uid())',
    'DELETE FROM public."user" WHERE id=auth.uid()',
    'INSERT INTO public.recharge(id,montant,termine) VALUES(auth.uid()::text,999999,true)',
    'INSERT INTO public.retrait(id,montant,termine) VALUES(auth.uid()::text,999999,true)',
    'INSERT INTO public.bankcard(id,numero,nom_client,methode) VALUES(auth.uid(),''000000000'',''Audit'',''MTN mobile Money'')'
  ] LOOP
    BEGIN
      EXECUTE v_probe;
      -- Always rolls back even an unexpectedly successful write.
      RAISE EXCEPTION 'write_allowed' USING ERRCODE='P9999';
    EXCEPTION
      WHEN insufficient_privilege THEN
        v_result := v_result || jsonb_build_array(
          jsonb_build_object('probe',v_probe,'denied',true));
      WHEN SQLSTATE 'P9999' THEN
        v_result := v_result || jsonb_build_array(
          jsonb_build_object('probe',v_probe,'denied',false));
    END;
  END LOOP;

  FOREACH v_probe IN ARRAY ARRAY[
    'SELECT public.admin_change_user_role(auth.uid(),''admin'')',
    'SELECT public.admin_adjust_user_balance(auth.uid(),999999,''audit'')',
    'SELECT public.admin_assign_product(auth.uid(),-1)',
    'SELECT public.admin_set_user_banned(auth.uid(),false)',
    'SELECT public.admin_set_user_password(auth.uid(),''InvalidAudit-Only-123'')',
    'SELECT public.admin_decide_recharge(-1,true)',
    'SELECT public.admin_decide_withdrawal(-1,''paid'')',
    'SELECT public.admin_set_withdrawals_enabled(true)'
  ] LOOP
    BEGIN
      EXECUTE v_probe;
      RAISE EXCEPTION 'rpc_allowed' USING ERRCODE='P9999';
    EXCEPTION
      WHEN insufficient_privilege THEN
        v_result := v_result || jsonb_build_array(
          jsonb_build_object('probe',split_part(v_probe,'(',1),'denied',true));
      WHEN SQLSTATE 'P9999' THEN
        v_result := v_result || jsonb_build_array(
          jsonb_build_object('probe',split_part(v_probe,'(',1),'denied',false));
    END;
  END LOOP;

  FOREACH v_probe IN ARRAY ARRAY[
    'SELECT public.admin_enroll_access_code(''000000'')',
    'SELECT public.admin_verify_access_code(''000000'')'
  ] LOOP
    BEGIN
      EXECUTE v_probe INTO v_allowed;
      IF v_allowed IS NOT TRUE THEN
        RAISE EXCEPTION 'code_access_denied' USING ERRCODE='42501';
      END IF;
      RAISE EXCEPTION 'code_access_allowed' USING ERRCODE='P9999';
    EXCEPTION
      WHEN insufficient_privilege THEN
        v_result := v_result || jsonb_build_array(
          jsonb_build_object('probe',split_part(v_probe,'(',1),'denied',true));
      WHEN SQLSTATE 'P9999' THEN
        v_result := v_result || jsonb_build_array(
          jsonb_build_object('probe',split_part(v_probe,'(',1),'denied',false));
    END;
  END LOOP;

  SELECT count(*) INTO v_count FROM public."user" WHERE id<>v_user;
  v_result := v_result || jsonb_build_array(
    jsonb_build_object('probe','other_profiles','visible_rows',v_count));
  SELECT count(*) INTO v_count FROM public.v_reseau_utilisateur;
  v_result := v_result || jsonb_build_array(
    jsonb_build_object('probe','referral_view_under_user_rls','visible_rows',v_count));
  PERFORM set_config('audit.user_security_result',v_result::text,true);
END;
$test$;
RESET ROLE;
SELECT current_setting('audit.user_security_result')::jsonb AS checks;
