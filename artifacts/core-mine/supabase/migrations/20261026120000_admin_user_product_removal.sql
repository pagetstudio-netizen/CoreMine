-- Secure administrator product listing and removal for user accounts.

CREATE OR REPLACE FUNCTION public.admin_list_user_products(p_user_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_products jsonb;
BEGIN
  IF NOT public.is_balance_admin() THEN
    RAISE EXCEPTION 'admin_only' USING ERRCODE = '42501';
  END IF;
  IF p_user_id IS NULL THEN
    RAISE EXCEPTION 'invalid_user_id' USING ERRCODE = '22023';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public."user" WHERE id = p_user_id) THEN
    RAISE EXCEPTION 'user_not_found' USING ERRCODE = 'P0002';
  END IF;

  SELECT coalesce(
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'num', position.num,
        'produit_id', position.produit_id,
        'nom', position.nom,
        'image', position.image,
        'montant', position.montant,
        'revenu', position.revenu,
        'periode', position.periode,
        'temps', position.temps,
        'taux', position.taux,
        'collecte', position.collecte,
        'expires_at', position.expires_at,
        'created_at', position.created_at
      )
      ORDER BY position.created_at DESC NULLS LAST, position.num DESC
    ),
    '[]'::jsonb
  )
  INTO v_products
  FROM public.produit_user AS position
  WHERE position.id = p_user_id::text;

  RETURN v_products;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_remove_user_product(
  p_user_id uuid,
  p_position_num bigint
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_position public.produit_user%ROWTYPE;
BEGIN
  IF NOT public.is_balance_admin() THEN
    RAISE EXCEPTION 'admin_only' USING ERRCODE = '42501';
  END IF;
  IF p_user_id IS NULL OR p_position_num IS NULL THEN
    RAISE EXCEPTION 'invalid_product_removal' USING ERRCODE = '22023';
  END IF;

  -- Lock the product before the profile, matching claim_product_income's order.
  SELECT position.*
  INTO v_position
  FROM public.produit_user AS position
  WHERE position.id = p_user_id::text
    AND position.num = p_position_num
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'product_position_not_found' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public."user" AS profile
  SET tt_machine = greatest(
    coalesce(profile.tt_machine, 0) - coalesce(v_position.montant, 0),
    0
  )
  WHERE profile.id = p_user_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'user_not_found' USING ERRCODE = 'P0002';
  END IF;

  DELETE FROM public.produit_user AS position
  WHERE position.id = p_user_id::text
    AND position.num = p_position_num;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'product_position_not_found' USING ERRCODE = 'P0002';
  END IF;

  PERFORM private.record_admin_action(
    p_user_id,
    'product_removed_without_refund',
    pg_catalog.jsonb_build_object(
      'product_id', v_position.produit_id,
      'product_name', v_position.nom,
      'position_num', v_position.num,
      'amount_removed', v_position.montant,
      'refund_amount', 0,
      'unclaimed_income_forfeited', true
    )
  );

  RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION public.admin_list_user_products(uuid)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.admin_remove_user_product(uuid, bigint)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.admin_list_user_products(uuid)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_remove_user_product(uuid, bigint)
  TO authenticated;
