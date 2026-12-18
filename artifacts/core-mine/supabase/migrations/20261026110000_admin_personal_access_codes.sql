-- Replace the email OTP gate with per-admin six-digit access codes.
-- Codes are bcrypt-hashed and cannot be read back by application clients.

CREATE TABLE IF NOT EXISTS private.admin_access_codes (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  code_hash text NOT NULL,
  failed_attempts integer NOT NULL DEFAULT 0
    CHECK (failed_attempts BETWEEN 0 AND 4),
  locked_until timestamptz,
  grant_until timestamptz,
  grant_session_id uuid,
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now()
);

ALTER TABLE private.admin_access_codes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.admin_access_codes FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.is_balance_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT public.is_balance_admin_member()
    AND EXISTS (
      SELECT 1
      FROM private.admin_access_codes AS access_code
      WHERE access_code.user_id = auth.uid()
        AND access_code.grant_until > pg_catalog.now()
        AND access_code.grant_session_id =
          nullif(auth.jwt() ->> 'session_id', '')::uuid
    );
$function$;
REVOKE ALL ON FUNCTION public.is_balance_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_balance_admin() TO authenticated;

CREATE OR REPLACE FUNCTION private.verify_admin_access_code(p_code text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_record private.admin_access_codes%ROWTYPE;
  v_now timestamptz := pg_catalog.now();
  v_next_attempt integer;
  v_session_id uuid := nullif(auth.jwt() ->> 'session_id', '')::uuid;
BEGIN
  IF NOT public.is_balance_admin_member() OR v_session_id IS NULL THEN
    RETURN false;
  END IF;

  SELECT *
  INTO v_record
  FROM private.admin_access_codes AS access_code
  WHERE access_code.user_id = auth.uid()
  FOR UPDATE;

  IF NOT FOUND OR v_record.locked_until > v_now THEN
    RETURN false;
  END IF;

  IF p_code ~ '^[0-9]{6}$'
     AND extensions.crypt(p_code, v_record.code_hash) = v_record.code_hash THEN
    UPDATE private.admin_access_codes
    SET failed_attempts = 0,
        locked_until = NULL,
        grant_until = v_now + interval '15 minutes',
        grant_session_id = v_session_id,
        updated_at = v_now
    WHERE user_id = auth.uid();
    RETURN true;
  END IF;

  v_next_attempt := v_record.failed_attempts + 1;
  UPDATE private.admin_access_codes
  SET failed_attempts = CASE WHEN v_next_attempt >= 5 THEN 0 ELSE v_next_attempt END,
      locked_until = CASE
        WHEN v_next_attempt >= 5 THEN v_now + interval '15 minutes'
        ELSE NULL
      END,
      grant_until = NULL,
      grant_session_id = NULL,
      updated_at = v_now
  WHERE user_id = auth.uid();
  RETURN false;
END;
$function$;
REVOKE ALL ON FUNCTION private.verify_admin_access_code(text)
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.admin_has_access_code()
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NOT public.is_balance_admin_member() THEN
    RETURN false;
  END IF;

  RETURN EXISTS (
    SELECT 1
    FROM private.admin_access_codes AS access_code
    WHERE access_code.user_id = auth.uid()
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_enroll_access_code(p_code text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_session_id uuid := nullif(auth.jwt() ->> 'session_id', '')::uuid;
BEGIN
  IF NOT public.is_balance_admin_member()
     OR v_session_id IS NULL
     OR p_code IS NULL
     OR p_code !~ '^[0-9]{6}$' THEN
    RETURN false;
  END IF;

  INSERT INTO private.admin_access_codes (
    user_id, code_hash, failed_attempts, grant_until, grant_session_id
  )
  VALUES (
    auth.uid(),
    extensions.crypt(p_code, extensions.gen_salt('bf', 12)),
    0,
    pg_catalog.now() + interval '15 minutes',
    v_session_id
  )
  ON CONFLICT (user_id) DO NOTHING;

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  PERFORM private.record_admin_action(
    auth.uid(), 'admin_access_code_enrolled', '{}'::jsonb
  );
  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_verify_access_code(p_code text)
RETURNS boolean
LANGUAGE sql
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT private.verify_admin_access_code(p_code);
$function$;

CREATE OR REPLACE FUNCTION public.admin_change_access_code(
  p_current_code text,
  p_new_code text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_session_id uuid := nullif(auth.jwt() ->> 'session_id', '')::uuid;
BEGIN
  IF NOT public.is_balance_admin_member()
     OR v_session_id IS NULL
     OR p_new_code IS NULL
     OR p_new_code !~ '^[0-9]{6}$'
     OR NOT private.verify_admin_access_code(p_current_code) THEN
    RETURN false;
  END IF;

  UPDATE private.admin_access_codes
  SET code_hash = extensions.crypt(p_new_code, extensions.gen_salt('bf', 12)),
      failed_attempts = 0,
      locked_until = NULL,
      grant_until = pg_catalog.now() + interval '15 minutes',
      grant_session_id = v_session_id,
      updated_at = pg_catalog.now()
  WHERE user_id = auth.uid();

  PERFORM private.record_admin_action(
    auth.uid(), 'admin_access_code_changed', '{}'::jsonb
  );
  RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION public.admin_has_access_code()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.admin_enroll_access_code(text)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.admin_verify_access_code(text)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.admin_change_access_code(text, text)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.admin_has_access_code() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_enroll_access_code(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_verify_access_code(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_change_access_code(text, text)
  TO authenticated;
