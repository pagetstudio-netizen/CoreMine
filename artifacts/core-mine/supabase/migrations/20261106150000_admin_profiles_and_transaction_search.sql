BEGIN;

-- One-time, explicitly authorized reconciliation of already-declared admins.
-- Future membership still changes only through admin_change_user_role.
INSERT INTO private.balance_admins (user_id)
SELECT profile.id
FROM public."user" AS profile
JOIN auth.users AS account ON account.id = profile.id
WHERE profile.role = 'admin'
  AND profile.is_banned IS NOT TRUE
  AND (account.banned_until IS NULL OR account.banned_until <= now())
ON CONFLICT (user_id) DO NOTHING;

CREATE OR REPLACE FUNCTION public.admin_get_user_profile(p_user_id uuid)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF NOT public.is_balance_admin() THEN
    RAISE EXCEPTION 'admin_only' USING ERRCODE = '42501';
  END IF;
  SELECT jsonb_build_object(
    'profile', to_jsonb(profile),
    'account', (
      SELECT jsonb_build_object(
        'last_sign_in_at', account.last_sign_in_at,
        'email_confirmed_at', account.email_confirmed_at,
        'banned_until', account.banned_until
      ) FROM auth.users AS account WHERE account.id = p_user_id
    ),
    'bankcard', (
      SELECT jsonb_build_object(
        'nom_client', card.nom_client,
        'numero', card.numero,
        'methode', card.methode
      ) FROM public.bankcard AS card WHERE card.id = p_user_id
    )
  ) INTO v_result
  FROM public."user" AS profile WHERE profile.id = p_user_id;
  IF v_result IS NULL THEN
    RAISE EXCEPTION 'user_not_found' USING ERRCODE = 'P0002';
  END IF;
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_search_recharges(
  p_status text DEFAULT 'pending', p_search text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  v_search text := nullif(lower(btrim(p_search)), '');
  v_result jsonb;
BEGIN
  IF NOT public.is_balance_admin() THEN
    RAISE EXCEPTION 'admin_only' USING ERRCODE = '42501';
  END IF;
  IF p_status IS NULL OR p_status NOT IN ('pending','approved','rejected')
     OR char_length(v_search) > 200 THEN
    RAISE EXCEPTION 'invalid_search' USING ERRCODE = '22023';
  END IF;
  SELECT coalesce(jsonb_agg(to_jsonb(result)
    ORDER BY result.created_at DESC NULLS LAST, result.num DESC), '[]'::jsonb)
  INTO v_result FROM (
    SELECT request.*
    FROM public.recharge AS request
    LEFT JOIN public."user" AS profile ON profile.id::text = request.id
    WHERE (
      (p_status='pending' AND request.traitement IS TRUE
        AND request.termine IS FALSE AND request.rejete IS FALSE)
      OR (p_status='approved' AND request.termine IS TRUE)
      OR (p_status='rejected' AND request.rejete IS TRUE)
    ) AND (
      v_search IS NULL
      OR strpos(lower(coalesce(request.id,'')), v_search) > 0
      OR strpos(lower(coalesce(profile.email,'')), v_search) > 0
      OR strpos(lower(coalesce(profile.whatsapp,'')), v_search) > 0
      OR strpos(lower(coalesce(profile.telephone,'')), v_search) > 0
      OR strpos(lower(coalesce(request.numero_compte,'')), v_search) > 0
      OR request.num::text = v_search
    )
    ORDER BY request.created_at DESC NULLS LAST, request.num DESC
    LIMIT 250
  ) AS result;
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_search_withdrawals(
  p_status text DEFAULT 'pending', p_search text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  v_search text := nullif(lower(btrim(p_search)), '');
  v_result jsonb;
BEGIN
  IF NOT public.is_balance_admin() THEN
    RAISE EXCEPTION 'admin_only' USING ERRCODE = '42501';
  END IF;
  IF p_status IS NULL OR p_status NOT IN ('pending','approved','rejected')
     OR char_length(v_search) > 200 THEN
    RAISE EXCEPTION 'invalid_search' USING ERRCODE = '22023';
  END IF;
  SELECT coalesce(jsonb_agg(to_jsonb(result)
    ORDER BY result.created_at DESC NULLS LAST, result.num DESC), '[]'::jsonb)
  INTO v_result FROM (
    SELECT request.*
    FROM public.retrait AS request
    LEFT JOIN public."user" AS profile ON profile.id::text = request.id
    WHERE (
      (p_status='pending' AND request.traitement IS TRUE
        AND request.termine IS FALSE AND request.rejete IS FALSE)
      OR (p_status='approved' AND request.termine IS TRUE)
      OR (p_status='rejected' AND request.rejete IS TRUE)
    ) AND (
      v_search IS NULL
      OR strpos(lower(coalesce(request.id,'')), v_search) > 0
      OR strpos(lower(coalesce(profile.email,'')), v_search) > 0
      OR strpos(lower(coalesce(profile.whatsapp,'')), v_search) > 0
      OR strpos(lower(coalesce(profile.telephone,'')), v_search) > 0
      OR strpos(lower(coalesce(request.adresse,'')), v_search) > 0
      OR request.num::text = v_search
    )
    ORDER BY request.created_at DESC NULLS LAST, request.num DESC
    LIMIT 250
  ) AS result;
  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.admin_get_user_profile(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_search_recharges(text, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_search_withdrawals(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_get_user_profile(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_search_recharges(text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_search_withdrawals(text, text) TO authenticated;

COMMIT;
