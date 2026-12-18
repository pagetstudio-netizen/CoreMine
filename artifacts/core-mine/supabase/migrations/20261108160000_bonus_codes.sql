BEGIN;
CREATE TABLE private.bonus_codes(
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  code text NOT NULL UNIQUE CHECK(code ~ '^[A-Z0-9-]{8,32}$'),
  amount bigint NOT NULL CHECK(amount BETWEEN 1 AND 1000000000),
  max_activations integer NOT NULL CHECK(max_activations BETWEEN 1 AND 1000000),
  activation_count integer NOT NULL DEFAULT 0 CHECK(activation_count>=0),
  active boolean NOT NULL DEFAULT true,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  deleted_at timestamptz,
  CHECK(activation_count<=max_activations)
);
CREATE TABLE private.bonus_code_redemptions(
  code_id uuid NOT NULL REFERENCES private.bonus_codes(id),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  amount bigint NOT NULL CHECK(amount>0),
  redeemed_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY(code_id,user_id)
);
CREATE TABLE private.bonus_redemption_attempts(
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  window_started timestamptz NOT NULL,
  attempts integer NOT NULL CHECK(attempts BETWEEN 1 AND 11)
);
ALTER TABLE private.bonus_codes ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.bonus_code_redemptions ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.bonus_redemption_attempts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.bonus_codes,private.bonus_code_redemptions,
  private.bonus_redemption_attempts FROM PUBLIC,anon,authenticated;

CREATE FUNCTION private.require_bonus_admin()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
  PERFORM public.require_active_session();
  IF NOT public.is_balance_admin() THEN
    RAISE EXCEPTION 'admin_only' USING ERRCODE='42501';
  END IF;
END;
$$;
REVOKE ALL ON FUNCTION private.require_bonus_admin() FROM PUBLIC,anon,authenticated;

CREATE FUNCTION public.admin_create_bonus_code(
  p_amount bigint,p_max_activations integer,p_code text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_code text; v_row private.bonus_codes%ROWTYPE;
BEGIN
  PERFORM private.require_bonus_admin();
  IF p_amount IS NULL OR p_amount NOT BETWEEN 1 AND 1000000000
     OR p_max_activations IS NULL OR p_max_activations NOT BETWEEN 1 AND 1000000 THEN
    RAISE EXCEPTION 'invalid_bonus_configuration' USING ERRCODE='22023';
  END IF;
  v_code := coalesce(nullif(upper(btrim(p_code)),''),
    upper(encode(extensions.gen_random_bytes(8),'hex')));
  IF v_code !~ '^[A-Z0-9-]{8,32}$' THEN
    RAISE EXCEPTION 'invalid_bonus_code_format' USING ERRCODE='22023';
  END IF;
  BEGIN
    INSERT INTO private.bonus_codes(code,amount,max_activations,created_by)
      VALUES(v_code,p_amount,p_max_activations,auth.uid()) RETURNING * INTO v_row;
  EXCEPTION WHEN unique_violation THEN
    -- Deleted codes remain reserved so deletion cannot reset redemption history.
    RAISE EXCEPTION 'bonus_code_exists' USING ERRCODE='22023';
  END;
  PERFORM private.record_admin_action(auth.uid(),'bonus_code_created',
    jsonb_build_object('code_id',v_row.id,'amount',p_amount,
      'max_activations',p_max_activations));
  RETURN to_jsonb(v_row)-'created_by';
END;
$$;

CREATE FUNCTION public.admin_list_bonus_codes()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
  PERFORM private.require_bonus_admin();
  RETURN coalesce((SELECT jsonb_agg(to_jsonb(c)-'created_by'
      ORDER BY c.created_at DESC,c.id) FROM private.bonus_codes c
      WHERE c.active),'[]'::jsonb);
END;
$$;

CREATE FUNCTION public.admin_delete_bonus_code(p_code_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
  PERFORM private.require_bonus_admin();
  UPDATE private.bonus_codes SET active=false,deleted_at=clock_timestamp()
    WHERE id=p_code_id AND active;
  IF NOT FOUND THEN RETURN false; END IF;
  PERFORM private.record_admin_action(auth.uid(),'bonus_code_deleted',
    jsonb_build_object('code_id',p_code_id));
  RETURN true;
END;
$$;

CREATE FUNCTION private.bonus_redeem_error(p_message text,p_status integer DEFAULT 400)
RETURNS jsonb LANGUAGE plpgsql SET search_path=''
AS $$
BEGIN
  -- Return a normal SQL result with an error HTTP status, so attempt counters
  -- commit. Raising an exception here would undo brute-force protection.
  PERFORM set_config('response.status',p_status::text,true);
  RETURN jsonb_build_object('code',p_message,'message',p_message);
END;
$$;
REVOKE ALL ON FUNCTION private.bonus_redeem_error(text,integer)
  FROM PUBLIC,anon,authenticated;

CREATE FUNCTION public.redeem_bonus_code(p_code text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE
  v_user uuid := auth.uid();
  v_code private.bonus_codes%ROWTYPE;
  v_attempt private.bonus_redemption_attempts%ROWTYPE;
  v_before real; v_balance real; v_now timestamptz := clock_timestamp();
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE='28000';
  END IF;
  PERFORM public.require_active_session();
  IF EXISTS(SELECT 1 FROM auth.users WHERE id=v_user AND banned_until>now()) THEN
    RAISE EXCEPTION 'account_unavailable' USING ERRCODE='42501';
  END IF;
  INSERT INTO private.bonus_redemption_attempts(user_id,window_started,attempts)
    VALUES(v_user,v_now,1)
  ON CONFLICT(user_id) DO UPDATE SET
    window_started=CASE WHEN bonus_redemption_attempts.window_started
      <=v_now-interval '1 minute' THEN v_now
      ELSE bonus_redemption_attempts.window_started END,
    attempts=CASE WHEN bonus_redemption_attempts.window_started
      <=v_now-interval '1 minute' THEN 1
      ELSE least(bonus_redemption_attempts.attempts+1,11) END
  RETURNING * INTO v_attempt;
  IF v_attempt.attempts>10 THEN
    PERFORM set_config('response.headers',jsonb_build_array(jsonb_build_object(
      'Retry-After',greatest(1,ceil(extract(epoch FROM
        (v_attempt.window_started+interval '1 minute'-v_now))))::text))::text,true);
    RETURN private.bonus_redeem_error('too_many_bonus_attempts',429);
  END IF;
  IF p_code IS NULL OR upper(btrim(p_code)) !~ '^[A-Z0-9-]{8,32}$' THEN
    RETURN private.bonus_redeem_error('bonus_code_invalid');
  END IF;
  -- Serializes claims against the activation cap and code deletion.
  SELECT * INTO v_code FROM private.bonus_codes
    WHERE code=upper(btrim(p_code)) FOR UPDATE;
  IF NOT FOUND OR NOT v_code.active THEN
    RETURN private.bonus_redeem_error('bonus_code_invalid');
  END IF;
  IF EXISTS(SELECT 1 FROM private.bonus_code_redemptions
    WHERE code_id=v_code.id AND user_id=v_user) THEN
    RETURN private.bonus_redeem_error('bonus_code_already_used');
  END IF;
  IF v_code.activation_count>=v_code.max_activations THEN
    RETURN private.bonus_redeem_error('bonus_code_exhausted');
  END IF;
  SELECT solde INTO v_before FROM public."user" WHERE id=v_user FOR UPDATE;
  IF NOT FOUND THEN RETURN private.bonus_redeem_error('profile_not_found'); END IF;
  v_before := coalesce(v_before,0);
  v_balance := (v_before::double precision::numeric+v_code.amount)::real;
  -- The existing wallet is float4. Fail rather than silently rounding a credit.
  IF v_before::text IN ('NaN','Infinity','-Infinity')
     OR v_balance::double precision::numeric
          -v_before::double precision::numeric<>v_code.amount THEN
    RETURN private.bonus_redeem_error('balance_precision_limit');
  END IF;
  INSERT INTO private.bonus_code_redemptions(code_id,user_id,amount)
    VALUES(v_code.id,v_user,v_code.amount);
  UPDATE public."user" SET solde=v_balance WHERE id=v_user;
  UPDATE private.bonus_codes SET activation_count=activation_count+1 WHERE id=v_code.id;
  RETURN jsonb_build_object('amount',v_code.amount,'balance',v_balance);
END;
$$;
REVOKE ALL ON FUNCTION public.admin_create_bonus_code(bigint,integer,text),
  public.admin_list_bonus_codes(),public.admin_delete_bonus_code(uuid),
  public.redeem_bonus_code(text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.admin_create_bonus_code(bigint,integer,text),
  public.admin_list_bonus_codes(),public.admin_delete_bonus_code(uuid),
  public.redeem_bonus_code(text) TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
