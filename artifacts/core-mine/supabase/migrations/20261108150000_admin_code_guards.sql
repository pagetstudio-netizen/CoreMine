BEGIN;

-- Code enrollment/verification must check membership, NOT an already unlocked
-- admin grant: requiring that grant here would make the login gate impossible.
CREATE OR REPLACE FUNCTION private.require_admin_code_member()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  PERFORM public.require_active_session();
  IF NOT public.is_balance_admin_member() THEN
    RAISE EXCEPTION 'admin_only' USING ERRCODE = '42501';
  END IF;
END;
$function$;
REVOKE ALL ON FUNCTION private.require_admin_code_member()
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.admin_code_locked_response(p_until timestamptz)
RETURNS void LANGUAGE plpgsql SET search_path = ''
AS $function$
DECLARE
  v_retry integer := greatest(1,ceil(extract(epoch FROM
    (p_until - clock_timestamp())))::integer);
BEGIN
  -- Do NOT RAISE PT429: an exception rolls back the failed-attempt counter and
  -- the lock itself. Override the HTTP status while committing the denial.
  PERFORM set_config('response.status', '429', true);
  PERFORM set_config('response.headers',
    jsonb_build_array(jsonb_build_object('Retry-After',v_retry::text))::text,true);
END;
$function$;
REVOKE ALL ON FUNCTION private.admin_code_locked_response(timestamptz)
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.verify_admin_access_code(p_code text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  v_record private.admin_access_codes%ROWTYPE;
  v_now timestamptz;
  v_next_attempt integer;
  v_session_id uuid;
  v_lock_until timestamptz;
BEGIN
  PERFORM private.require_admin_code_member();
  v_session_id := nullif(auth.jwt() ->> 'session_id','')::uuid;
  IF v_session_id IS NULL THEN RETURN false; END IF;

  SELECT * INTO v_record FROM private.admin_access_codes
    WHERE user_id=auth.uid() FOR UPDATE;
  IF NOT FOUND THEN RETURN false; END IF;
  v_now := clock_timestamp();
  IF v_record.locked_until > v_now THEN
    PERFORM private.admin_code_locked_response(v_record.locked_until);
    RETURN false;
  END IF;

  IF p_code ~ '^[0-9]{6}$'
     AND extensions.crypt(p_code,v_record.code_hash)=v_record.code_hash THEN
    UPDATE private.admin_access_codes
      SET failed_attempts=0, locked_until=NULL,
          grant_until=v_now+interval '15 minutes',
          grant_session_id=v_session_id, updated_at=v_now
      WHERE user_id=auth.uid();
    RETURN true;
  END IF;

  -- A completed lockout starts a fresh five-attempt window. Concurrent calls
  -- are serialized by the row lock, across sessions and both code endpoints.
  v_next_attempt := v_record.failed_attempts+1;
  v_lock_until := CASE WHEN v_next_attempt>=5
    THEN v_now+interval '15 minutes' ELSE NULL END;
  UPDATE private.admin_access_codes
    SET failed_attempts=CASE WHEN v_next_attempt>=5 THEN 0 ELSE v_next_attempt END,
        locked_until=v_lock_until, grant_until=NULL, grant_session_id=NULL,
        updated_at=v_now
    WHERE user_id=auth.uid();
  IF v_lock_until IS NOT NULL THEN
    PERFORM private.admin_code_locked_response(v_lock_until);
  END IF;
  RETURN false;
END;
$function$;
REVOKE ALL ON FUNCTION private.verify_admin_access_code(text)
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.admin_verify_access_code(p_code text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  PERFORM private.require_admin_code_member();
  RETURN private.verify_admin_access_code(p_code);
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_enroll_access_code(p_code text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE v_session_id uuid;
BEGIN
  PERFORM private.require_admin_code_member();
  v_session_id := nullif(auth.jwt() ->> 'session_id','')::uuid;
  IF v_session_id IS NULL OR p_code IS NULL OR p_code !~ '^[0-9]{6}$' THEN
    RETURN false;
  END IF;
  -- Avoid bcrypt work and never reset an existing code or its lockout.
  IF EXISTS (SELECT 1 FROM private.admin_access_codes WHERE user_id=auth.uid()) THEN
    RETURN false;
  END IF;
  INSERT INTO private.admin_access_codes(
    user_id,code_hash,failed_attempts,grant_until,grant_session_id)
  VALUES(auth.uid(),extensions.crypt(p_code,extensions.gen_salt('bf',12)),0,
    clock_timestamp()+interval '15 minutes',v_session_id)
  ON CONFLICT(user_id) DO NOTHING;
  IF NOT FOUND THEN RETURN false; END IF;
  PERFORM private.record_admin_action(
    auth.uid(),'admin_access_code_enrolled','{}'::jsonb);
  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_change_access_code(
  p_current_code text,p_new_code text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE v_session_id uuid;
BEGIN
  PERFORM private.require_admin_code_member();
  v_session_id := nullif(auth.jwt() ->> 'session_id','')::uuid;
  IF v_session_id IS NULL OR p_new_code IS NULL OR p_new_code !~ '^[0-9]{6}$' THEN
    RETURN false;
  END IF;
  IF NOT private.verify_admin_access_code(p_current_code) THEN RETURN false; END IF;
  UPDATE private.admin_access_codes
    SET code_hash=extensions.crypt(p_new_code,extensions.gen_salt('bf',12)),
        failed_attempts=0,locked_until=NULL,
        grant_until=clock_timestamp()+interval '15 minutes',
        grant_session_id=v_session_id,updated_at=clock_timestamp()
    WHERE user_id=auth.uid();
  PERFORM private.record_admin_action(
    auth.uid(),'admin_access_code_changed','{}'::jsonb);
  RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION public.admin_verify_access_code(text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_enroll_access_code(text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_change_access_code(text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_verify_access_code(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_enroll_access_code(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_change_access_code(text,text) TO authenticated;
NOTIFY pgrst, 'reload schema';
COMMIT;
