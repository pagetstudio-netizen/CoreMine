BEGIN;

ALTER TABLE public."user"
  ADD COLUMN IF NOT EXISTS has_purchased_product boolean NOT NULL DEFAULT false;

-- Keep eligibility after the final product position expires and is removed.
-- Prefer evidence of user-owned positions; when only the aggregate remains,
-- avoid treating an admin-assigned position as a purchase.
UPDATE public."user" AS profile
SET has_purchased_product = true
WHERE profile.has_purchased_product IS NOT TRUE
  AND (
    (
      coalesce(profile.tt_machine, 0) > 0
      AND NOT EXISTS (
        SELECT 1
        FROM private.admin_action_log AS action
        WHERE action.target_id = profile.id
          AND action.action = 'product_assigned'
      )
    )
    OR EXISTS (
      SELECT 1
      FROM public.produit_user AS position
      WHERE position.id = profile.id::text
        AND NOT EXISTS (
          SELECT 1
          FROM private.admin_action_log AS action
          WHERE action.target_id = profile.id
            AND action.action = 'product_assigned'
            AND action.details ->> 'position_num' = position.num::text
        )
    )
  );

CREATE OR REPLACE FUNCTION public.can_current_user_invite()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public."user" AS profile
    WHERE profile.id = auth.uid()
      AND profile.has_purchased_product IS TRUE
  );
$function$;
REVOKE ALL ON FUNCTION public.can_current_user_invite()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.can_current_user_invite()
  TO authenticated;

CREATE OR REPLACE FUNCTION public.is_valid_invitation_code(p_code text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT nullif(btrim(p_code), '') IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public."user" AS profile
      WHERE profile.code_invitation = btrim(p_code)
        AND profile.has_purchased_product IS TRUE
    );
$function$;
REVOKE ALL ON FUNCTION public.is_valid_invitation_code(text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.is_valid_invitation_code(text)
  TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.purchase_product(
  p_request_id uuid,
  p_product_id bigint
)
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_existing public.produit_user%ROWTYPE;
  v_product public."Produits"%ROWTYPE;
  v_balance real;
  v_num bigint;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  IF p_request_id IS NULL OR p_product_id IS NULL THEN
    RAISE EXCEPTION 'invalid_product_request' USING ERRCODE = '22023';
  END IF;

  SELECT position.*
  INTO v_existing
  FROM public.produit_user AS position
  WHERE position.request_id = p_request_id
    AND position.id = v_user_id::text;
  IF FOUND THEN
    IF v_existing.produit_id IS DISTINCT FROM p_product_id THEN
      RAISE EXCEPTION 'request_id_reused_with_different_data'
        USING ERRCODE = '22023';
    END IF;
    RETURN v_existing.num;
  END IF;

  SELECT product.*
  INTO v_product
  FROM public."Produits" AS product
  WHERE product.id = p_product_id
    AND product.disponibilite IS TRUE
  FOR SHARE;
  IF NOT FOUND OR coalesce(v_product.montant, 0) <= 0
     OR coalesce(v_product.temps, 0) <= 0
     OR v_product.revenus IS NULL THEN
    RAISE EXCEPTION 'product_unavailable' USING ERRCODE = 'P0002';
  END IF;

  SELECT profile.solde
  INTO v_balance
  FROM public."user" AS profile
  WHERE profile.id = v_user_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'profile_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF coalesce(v_balance, 0) < v_product.montant THEN
    RAISE EXCEPTION 'solde_insuffisant' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public."user" AS profile
  SET solde = coalesce(profile.solde, 0) - v_product.montant,
      tt_machine = coalesce(profile.tt_machine, 0) + v_product.montant
  WHERE profile.id = v_user_id;

  INSERT INTO public.produit_user (
    id, produit_id, nom, image, montant, revenu, periode, temps,
    taux, collecte, expires_at, request_id, request_version
  )
  VALUES (
    v_user_id::text, v_product.id, v_product.nom_produits, v_product.image,
    v_product.montant, v_product.revenus::real, v_product.periode,
    v_product.temps, v_product.taux, false, pg_catalog.now() + interval '1 day',
    p_request_id, 2
  )
  RETURNING num INTO v_num;

  UPDATE public."user" AS profile
  SET has_purchased_product = true
  WHERE profile.id = v_user_id;

  RETURN v_num;
END;
$function$;
REVOKE ALL ON FUNCTION public.purchase_product(uuid, bigint)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.purchase_product(uuid, bigint)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.initialize_profile(
  p_code_parrain text,
  p_pays text,
  p_whatsapp text,
  p_telephone text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_email text;
  v_invitation_code text;
  v_referral_code text := nullif(btrim(p_code_parrain), '');
  v_sponsor_id uuid;
  v_created boolean := false;
  v_bonus_num bigint;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  IF length(coalesce(p_pays, '')) > 100
     OR length(coalesce(p_whatsapp, '')) > 80
     OR length(coalesce(p_telephone, '')) > 80
     OR length(coalesce(v_referral_code, '')) > 80 THEN
    RAISE EXCEPTION 'profile_input_too_long' USING ERRCODE = '22023';
  END IF;

  IF EXISTS (SELECT 1 FROM public."user" WHERE id = v_user_id) THEN
    RETURN true;
  END IF;

  IF v_referral_code IS NULL THEN
    RAISE EXCEPTION 'invitation_code_required' USING ERRCODE = '22023';
  END IF;

  SELECT profile.id
  INTO v_sponsor_id
  FROM public."user" AS profile
  WHERE profile.code_invitation = v_referral_code
  LIMIT 1;
  IF v_sponsor_id IS NULL THEN
    RAISE EXCEPTION 'invalid_invitation_code' USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public."user" AS sponsor
    WHERE sponsor.id = v_sponsor_id
      AND sponsor.has_purchased_product IS TRUE
  ) THEN
    RAISE EXCEPTION 'inviter_has_not_purchased_product'
      USING ERRCODE = '22023';
  END IF;

  SELECT auth_user.email
  INTO v_email
  FROM auth.users AS auth_user
  WHERE auth_user.id = v_user_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'auth_user_not_found' USING ERRCODE = 'P0002';
  END IF;

  LOOP
    v_invitation_code :=
      '1' || lpad(floor(random() * 10000000000)::bigint::text, 10, '0');
    EXIT WHEN NOT EXISTS (
      SELECT 1
      FROM public."user" AS profile
      WHERE profile.code_invitation = v_invitation_code
    );
  END LOOP;

  INSERT INTO public."user" (
    id, email, code_invitation, code_parrain, parrain_id,
    pays, whatsapp, telephone,
    solde, tt_recharge, tt_retrait, tt_revenu, tt_machine, niveau_cm,
    revenu_auj, revenu_hash, valeur_produits, revenu_minage, valeur_minage,
    tt_revenucumule, solde_bonus, point_lotterie, "bonus_reçu",
    uv_lv1, uv_lv2, uv_lv3, tt_parrainage,
    benef_lv1, benef_lv2, benef_lv3, "TT_benefice"
  )
  VALUES (
    v_user_id, v_email, v_invitation_code, v_referral_code, v_sponsor_id,
    p_pays, p_whatsapp, p_telephone,
    0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0,
    0, 0, 0, false,
    0, 0, 0, 0,
    0, 0, 0, 0
  )
  ON CONFLICT (id) DO NOTHING
  RETURNING true INTO v_created;

  IF NOT coalesce(v_created, false) THEN
    RETURN true;
  END IF;

  INSERT INTO public.gains_cm (
    id, "niv_cmD", "niv_cmF", qts_D, qts_F, "Info", collecte, taux
  )
  VALUES
    (v_user_id::text, 0, 1, 0, 20, 'vous pouvez inviter 20 amis à s’inscrire pour augmenter le revenu d’une machine de 5%', false, 0.05),
    (v_user_id::text, 1, 2, 0, 50, 'vous pouvez inviter 50 amis à s’inscrire pour augmenter le revenu d’une machine de 10%', false, 0.10),
    (v_user_id::text, 2, 3, 0, 100, 'vous pouvez inviter 100 amis à s’inscrire pour augmenter le revenu d’une machine de 20%', false, 0.20),
    (v_user_id::text, 3, 4, 0, 200, 'vous pouvez inviter 200 amis à s’inscrire pour augmenter le revenu d’une machine de 50%', false, 0.50),
    (v_user_id::text, 4, 5, 0, 500, 'vous pouvez inviter 500 amis à s’inscrire pour augmenter le revenu d’une machine de 100%', false, 1.00);

  IF v_sponsor_id IS NOT NULL THEN
    INSERT INTO public.bonus_user (id, type_bonus, montant, source_user_id)
    VALUES (
      v_sponsor_id::text,
      'Récompense d''invitation d''amis',
      50,
      v_user_id
    )
    ON CONFLICT (source_user_id)
      WHERE source_user_id IS NOT NULL
      DO NOTHING
    RETURNING num INTO v_bonus_num;

    IF v_bonus_num IS NOT NULL THEN
      UPDATE public."user" AS sponsor
      SET solde_bonus = coalesce(sponsor.solde_bonus, 0) + 50
      WHERE sponsor.id = v_sponsor_id;
    END IF;
  END IF;

  RETURN true;
END;
$function$;
REVOKE ALL ON FUNCTION public.initialize_profile(text, text, text, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.initialize_profile(text, text, text, text)
  TO authenticated;

COMMIT;
