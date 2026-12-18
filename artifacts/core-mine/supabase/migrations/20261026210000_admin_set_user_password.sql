-- Allow a recently re-authenticated administrator to set a user's password
-- directly, without sending a reset email.
BEGIN;

CREATE OR REPLACE FUNCTION public.admin_set_user_password(
  p_user_id uuid,
  p_password text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NOT public.is_balance_admin() THEN
    RAISE EXCEPTION 'admin_only' USING ERRCODE = '42501';
  END IF;

  IF p_password IS NULL
     OR pg_catalog.char_length(p_password) < 8
     OR pg_catalog.octet_length(p_password) > 72 THEN
    RAISE EXCEPTION 'invalid_password_policy' USING ERRCODE = '22023';
  END IF;

  UPDATE auth.users AS target
  SET encrypted_password =
        extensions.crypt(p_password, extensions.gen_salt('bf', 12)),
      updated_at = pg_catalog.now()
  WHERE target.id = p_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'user_not_found' USING ERRCODE = 'P0002';
  END IF;

  DELETE FROM auth.sessions WHERE user_id = p_user_id;

  PERFORM private.record_admin_action(
    p_user_id,
    'user_password_changed',
    '{}'::jsonb
  );
  RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION public.admin_set_user_password(uuid, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_set_user_password(uuid, text)
  TO authenticated;

COMMENT ON FUNCTION public.admin_set_user_password(uuid, text) IS
  'Sets a user password directly after fresh admin MFA; the plaintext password is never logged.';

COMMIT;
