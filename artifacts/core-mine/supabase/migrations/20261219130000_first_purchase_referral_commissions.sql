BEGIN;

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
  v_has_purchased boolean;
  v_has_previous_position boolean;
  v_is_first_purchase boolean;
  v_has_completed_deposit boolean := false;
  v_num bigint;
  v_referral_id uuid;
  v_next_referral_id uuid;
  v_level integer;
  v_share real;
  v_today date := (now() AT TIME ZONE 'Africa/Lagos')::date;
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

  SELECT profile.solde,
         coalesce(profile.has_purchased_product, false),
         EXISTS (
           SELECT 1
           FROM public.produit_user AS previous
           WHERE previous.id = v_user_id::text
             AND NOT EXISTS (
               SELECT 1
               FROM private.admin_action_log AS action
               WHERE action.target_id = v_user_id
                 AND action.action = 'product_assigned'
                 AND action.details ->> 'position_num' = previous.num::text
             )
         )
  INTO v_balance, v_has_purchased, v_has_previous_position
  FROM public."user" AS profile
  WHERE profile.id = v_user_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'profile_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF coalesce(v_balance, 0) < v_product.montant THEN
    RAISE EXCEPTION 'solde_insuffisant' USING ERRCODE = 'P0001';
  END IF;

  v_is_first_purchase :=
    NOT v_has_purchased
    AND NOT v_has_previous_position;

  IF v_is_first_purchase THEN
    SELECT EXISTS (
      SELECT 1
      FROM public.recharge AS deposit
      WHERE deposit.id = v_user_id::text
        AND deposit.termine IS TRUE
        AND deposit.rejete IS NOT TRUE
    )
    INTO v_has_completed_deposit;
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
    v_product.temps, v_product.taux, false, now() + interval '1 day',
    p_request_id, 2
  )
  RETURNING num INTO v_num;

  UPDATE public."user" AS profile
  SET has_purchased_product = true
  WHERE profile.id = v_user_id;

  IF v_is_first_purchase AND v_has_completed_deposit THEN
    SELECT profile.parrain_id
    INTO v_referral_id
    FROM public."user" AS profile
    WHERE profile.id = v_user_id;

    FOR v_level IN 1..3 LOOP
      EXIT WHEN v_referral_id IS NULL OR v_referral_id = v_user_id;

      SELECT sponsor.parrain_id
      INTO v_next_referral_id
      FROM public."user" AS sponsor
      WHERE sponsor.id = v_referral_id
      FOR UPDATE;
      EXIT WHEN NOT FOUND;

      v_share := round(
        v_product.montant *
        CASE v_level
          WHEN 1 THEN 0.20
          WHEN 2 THEN 0.03
          ELSE 0.02
        END
      )::real;

      IF v_share > 0 AND v_level = 1 THEN
        UPDATE public."user" AS sponsor
        SET solde = coalesce(sponsor.solde, 0) + v_share,
            benef_lv1 = coalesce(sponsor.benef_lv1, 0) + v_share,
            "TT_benefice" = coalesce(sponsor."TT_benefice", 0) + v_share,
            tt_revenucumule = coalesce(sponsor.tt_revenucumule, 0) + v_share,
            revenu_auj = CASE
              WHEN sponsor.revenu_auj_jour = v_today
                THEN coalesce(sponsor.revenu_auj, 0)
              ELSE 0
            END + v_share,
            revenu_auj_jour = v_today
        WHERE sponsor.id = v_referral_id;
      ELSIF v_share > 0 AND v_level = 2 THEN
        UPDATE public."user" AS sponsor
        SET solde = coalesce(sponsor.solde, 0) + v_share,
            benef_lv2 = coalesce(sponsor.benef_lv2, 0) + v_share,
            "TT_benefice" = coalesce(sponsor."TT_benefice", 0) + v_share,
            tt_revenucumule = coalesce(sponsor.tt_revenucumule, 0) + v_share,
            revenu_auj = CASE
              WHEN sponsor.revenu_auj_jour = v_today
                THEN coalesce(sponsor.revenu_auj, 0)
              ELSE 0
            END + v_share,
            revenu_auj_jour = v_today
        WHERE sponsor.id = v_referral_id;
      ELSIF v_share > 0 THEN
        UPDATE public."user" AS sponsor
        SET solde = coalesce(sponsor.solde, 0) + v_share,
            benef_lv3 = coalesce(sponsor.benef_lv3, 0) + v_share,
            "TT_benefice" = coalesce(sponsor."TT_benefice", 0) + v_share,
            tt_revenucumule = coalesce(sponsor.tt_revenucumule, 0) + v_share,
            revenu_auj = CASE
              WHEN sponsor.revenu_auj_jour = v_today
                THEN coalesce(sponsor.revenu_auj, 0)
              ELSE 0
            END + v_share,
            revenu_auj_jour = v_today
        WHERE sponsor.id = v_referral_id;
      END IF;

      v_referral_id := v_next_referral_id;
    END LOOP;
  END IF;

  RETURN v_num;
END;
$function$;

CREATE OR REPLACE FUNCTION public.claim_product_income(p_num bigint)
RETURNS real
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_position public.produit_user%ROWTYPE;
  v_reward real;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;

  SELECT position.*
  INTO v_position
  FROM public.produit_user AS position
  WHERE position.num = p_num
    AND position.id = v_user_id::text
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'product_position_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF v_position.expires_at IS NULL OR v_position.expires_at > now() THEN
    RAISE EXCEPTION 'product_income_not_due' USING ERRCODE = 'P0001';
  END IF;
  IF coalesce(v_position.temps, 0) <= 0
     OR coalesce(v_position.revenu, 0) <= 0 THEN
    RAISE EXCEPTION 'invalid_product_income' USING ERRCODE = '22023';
  END IF;
  v_reward := v_position.revenu;

  UPDATE public."user" AS profile
  SET solde = coalesce(profile.solde, 0) + v_reward,
      tt_revenu = coalesce(profile.tt_revenu, 0) + v_reward,
      revenu_auj = coalesce(profile.revenu_auj, 0) + v_reward,
      revenu_hash = coalesce(profile.revenu_hash, 0) + v_reward,
      tt_revenucumule = coalesce(profile.tt_revenucumule, 0) + v_reward
  WHERE profile.id = v_user_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'profile_not_found' USING ERRCODE = 'P0002';
  END IF;

  IF v_position.temps <= 1 THEN
    DELETE FROM public.produit_user WHERE num = p_num;
  ELSE
    UPDATE public.produit_user
    SET collecte = false,
        expires_at = v_position.expires_at + interval '1 day',
        temps = v_position.temps - 1
    WHERE num = p_num;
  END IF;

  RETURN v_reward;
END;
$function$;

DO $migration$
DECLARE
  definition text := pg_get_functiondef(
    'public.initialize_profile(text,text,text,text)'::regprocedure
  );
  signup_bonus_block text := $bonus$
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
$bonus$;
BEGIN
  IF position(signup_bonus_block IN definition) = 0 THEN
    RAISE EXCEPTION
      'Unexpected initialize_profile definition; review signup referral bonus removal';
  END IF;
  EXECUTE replace(definition, signup_bonus_block, '');
END;
$migration$;

NOTIFY pgrst, 'reload schema';
COMMIT;
