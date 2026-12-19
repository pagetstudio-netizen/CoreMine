BEGIN;

DO $migration$
DECLARE
  definition text := pg_get_functiondef(
    'public.initialize_profile(text,text,text,text)'::regprocedure);
  required_code_guard text := $guard$  IF v_referral_code IS NULL THEN
    RAISE EXCEPTION 'invitation_code_required' USING ERRCODE = '22023';
  END IF;
$guard$;
  invalid_code_guard text := $guard$  IF v_sponsor_id IS NULL THEN
    RAISE EXCEPTION 'invalid_invitation_code' USING ERRCODE = '22023';
  END IF;
$guard$;
BEGIN
  IF position(required_code_guard IN definition) = 0
     OR position(invalid_code_guard IN definition) = 0 THEN
    RAISE EXCEPTION
      'Unexpected initialize_profile definition; review before applying optional referral change';
  END IF;

  definition := replace(definition, required_code_guard, '');
  definition := replace(
    definition,
    invalid_code_guard,
    $replacement$  IF v_referral_code IS NOT NULL AND v_sponsor_id IS NULL THEN
    RAISE EXCEPTION 'invalid_invitation_code' USING ERRCODE = '22023';
  END IF;
$replacement$
  );

  EXECUTE definition;
END;
$migration$;

NOTIFY pgrst, 'reload schema';
COMMIT;
