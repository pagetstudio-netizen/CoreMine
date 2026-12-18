BEGIN;

-- Preserve the deployed initialization logic and its grants; remove only the
-- sponsor-purchase guard. Fail explicitly if the expected definition changed.
DO $migration$
DECLARE
  definition text := pg_get_functiondef(
    'public.initialize_profile(text,text,text,text)'::regprocedure);
  purchase_guard text := $guard$  IF NOT EXISTS (
    SELECT 1
    FROM public."user" AS sponsor
    WHERE sponsor.id = v_sponsor_id
      AND sponsor.has_purchased_product IS TRUE
  ) THEN
    RAISE EXCEPTION 'inviter_has_not_purchased_product'
      USING ERRCODE = '22023';
  END IF;
$guard$;
BEGIN
  IF position('inviter_has_not_purchased_product' IN definition) > 0 THEN
    IF position(purchase_guard IN definition) = 0 THEN
      RAISE EXCEPTION 'Unexpected initialize_profile purchase guard; review before applying';
    END IF;
    EXECUTE replace(definition, purchase_guard, '');
  END IF;
END;
$migration$;

CREATE OR REPLACE FUNCTION public.can_current_user_invite()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM public."user" AS profile
    WHERE profile.id = auth.uid()
  );
$function$;

CREATE OR REPLACE FUNCTION public.is_valid_invitation_code(p_code text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT nullif(btrim(p_code), '') IS NOT NULL
    AND EXISTS (
      SELECT 1 FROM public."user" AS profile
      WHERE profile.code_invitation = btrim(p_code)
    );
$function$;

NOTIFY pgrst, 'reload schema';
COMMIT;
