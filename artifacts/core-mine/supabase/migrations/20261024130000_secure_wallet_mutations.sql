-- Server-authoritative wallet earning, purchases, and account initialization.
-- Client table writes are revoked separately after the app uses these RPCs.

ALTER TABLE public."user"
  ADD COLUMN IF NOT EXISTS bonus_claimed_on date;
UPDATE public."user"
SET bonus_claimed_on = current_date
WHERE "bonus_reçu" IS TRUE
  AND bonus_claimed_on IS NULL;

ALTER TABLE public.auto_user
  ADD COLUMN IF NOT EXISTS auto_id bigint REFERENCES public.auto(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS request_id uuid,
  ADD COLUMN IF NOT EXISTS request_version smallint NOT NULL DEFAULT 1;

ALTER TABLE public.produit_user
  ADD COLUMN IF NOT EXISTS produit_id bigint REFERENCES public."Produits"(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS request_id uuid,
  ADD COLUMN IF NOT EXISTS request_version smallint NOT NULL DEFAULT 1;

ALTER TABLE public.bonus_user
  ADD COLUMN IF NOT EXISTS source_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL;

CREATE UNIQUE INDEX IF NOT EXISTS user_code_invitation_unique
  ON public."user"(code_invitation)
  WHERE code_invitation IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS auto_user_request_id_unique
  ON public.auto_user(request_id)
  WHERE request_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS produit_user_request_id_unique
  ON public.produit_user(request_id)
  WHERE request_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS bonus_user_source_user_unique
  ON public.bonus_user(source_user_id)
  WHERE source_user_id IS NOT NULL;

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

  SELECT auth_user.email
  INTO v_email
  FROM auth.users AS auth_user
  WHERE auth_user.id = v_user_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'auth_user_not_found' USING ERRCODE = 'P0002';
  END IF;

  IF v_referral_code IS NOT NULL THEN
    SELECT profile.id
    INTO v_sponsor_id
    FROM public."user" AS profile
    WHERE profile.code_invitation = v_referral_code
    LIMIT 1;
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

CREATE OR REPLACE FUNCTION public.claim_daily_bonus(p_amount integer)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_current_day integer;
  v_reward integer;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;

  SELECT bonus.jours::integer
  INTO v_current_day
  FROM public.bonus_jour AS bonus
  ORDER BY bonus.created_at DESC, bonus.id DESC
  LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'daily_reward_unavailable' USING ERRCODE = 'P0002';
  END IF;

  v_current_day := greatest(1, least(7, v_current_day));
  v_reward := CASE v_current_day
    WHEN 1 THEN 10
    WHEN 2 THEN 20
    WHEN 3 THEN 50
    WHEN 4 THEN 80
    WHEN 5 THEN 150
    WHEN 6 THEN 200
    ELSE 500
  END;
  IF p_amount IS DISTINCT FROM v_reward THEN
    RAISE EXCEPTION 'daily_reward_amount_mismatch' USING ERRCODE = '22023';
  END IF;

  UPDATE public."user" AS profile
  SET solde = coalesce(profile.solde, 0) + v_reward,
      "bonus_reçu" = true,
      bonus_claimed_on = current_date
  WHERE profile.id = v_user_id
    AND profile.bonus_claimed_on IS DISTINCT FROM current_date;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'daily_reward_already_claimed' USING ERRCODE = 'P0001';
  END IF;

  RETURN v_reward;
END;
$function$;

CREATE OR REPLACE FUNCTION public.spin_lottery()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_points bigint;
  v_roll integer;
  v_reward integer;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;

  SELECT coalesce(profile.point_lotterie, 0)
  INTO v_points
  FROM public."user" AS profile
  WHERE profile.id = v_user_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'profile_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF v_points < 1 THEN
    RAISE EXCEPTION 'not_enough_lottery_points' USING ERRCODE = 'P0001';
  END IF;

  v_roll := floor(random() * 100)::integer;
  v_reward := CASE
    WHEN v_roll < 35 THEN 500
    WHEN v_roll < 45 THEN 2500
    WHEN v_roll < 65 THEN 1500
    WHEN v_roll < 95 THEN 800
    ELSE 4000
  END;

  UPDATE public."user" AS profile
  SET solde = coalesce(profile.solde, 0) + v_reward,
      point_lotterie = v_points - 1
  WHERE profile.id = v_user_id;

  RETURN v_reward;
END;
$function$;

CREATE OR REPLACE FUNCTION public.purchase_auto_investment(
  p_request_id uuid,
  p_auto_id bigint,
  p_amount integer
)
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_existing public.auto_user%ROWTYPE;
  v_plan public.auto%ROWTYPE;
  v_balance real;
  v_total_return real;
  v_profit real;
  v_num bigint;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  IF p_request_id IS NULL OR p_auto_id IS NULL OR p_amount IS NULL OR p_amount <= 0 THEN
    RAISE EXCEPTION 'invalid_investment_request' USING ERRCODE = '22023';
  END IF;

  SELECT position.*
  INTO v_existing
  FROM public.auto_user AS position
  WHERE position.request_id = p_request_id
    AND position.id = v_user_id::text;
  IF FOUND THEN
    IF v_existing.auto_id IS DISTINCT FROM p_auto_id
       OR v_existing.montant IS DISTINCT FROM p_amount THEN
      RAISE EXCEPTION 'request_id_reused_with_different_data'
        USING ERRCODE = '22023';
    END IF;
    RETURN v_existing.num;
  END IF;

  SELECT plan.*
  INTO v_plan
  FROM public.auto AS plan
  WHERE plan.id = p_auto_id
    AND plan.disponibilite IS TRUE
  FOR SHARE;
  IF NOT FOUND OR v_plan.rendement IS NULL OR v_plan.jours IS NULL OR v_plan.jours <= 0 THEN
    RAISE EXCEPTION 'investment_plan_unavailable' USING ERRCODE = 'P0002';
  END IF;

  SELECT profile.solde
  INTO v_balance
  FROM public."user" AS profile
  WHERE profile.id = v_user_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'profile_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF coalesce(v_balance, 0) < p_amount THEN
    RAISE EXCEPTION 'solde_insuffisant' USING ERRCODE = 'P0001';
  END IF;

  v_total_return := p_amount * v_plan.rendement;
  v_profit := v_total_return - p_amount;
  UPDATE public."user" AS profile
  SET solde = coalesce(profile.solde, 0) - p_amount,
      valeur_minage = coalesce(profile.valeur_minage, 0) + p_amount
  WHERE profile.id = v_user_id;

  INSERT INTO public.auto_user (
    id, auto_id, nom, montant, retour, cycle, expires_at,
    statut_actif, statut_expire, benef, request_id, request_version
  )
  VALUES (
    v_user_id::text, v_plan.id, v_plan.nom, p_amount, v_total_return,
    v_plan.jours, now() + make_interval(days => v_plan.jours),
    true, false, v_profit, p_request_id, 2
  )
  RETURNING num INTO v_num;

  RETURN v_num;
END;
$function$;

CREATE OR REPLACE FUNCTION public.settle_auto_investment(p_num bigint)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_position public.auto_user%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;

  SELECT position.*
  INTO v_position
  FROM public.auto_user AS position
  WHERE position.num = p_num
    AND position.id = v_user_id::text
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'investment_position_not_found' USING ERRCODE = 'P0002';
  END IF;
  IF v_position.statut_expire IS TRUE THEN
    RETURN true;
  END IF;
  IF v_position.expires_at IS NULL OR v_position.expires_at > now() THEN
    RAISE EXCEPTION 'investment_not_matured' USING ERRCODE = 'P0001';
  END IF;
  IF coalesce(v_position.montant, 0) <= 0 THEN
    RAISE EXCEPTION 'invalid_investment_principal' USING ERRCODE = '22023';
  END IF;

  UPDATE public."user" AS profile
  SET solde = coalesce(profile.solde, 0) + v_position.montant,
      revenu_minage = coalesce(profile.revenu_minage, 0)
        + coalesce(v_position.benef, 0),
      tt_revenucumule = coalesce(profile.tt_revenucumule, 0)
        + coalesce(v_position.benef, 0)
  WHERE profile.id = v_user_id;

  UPDATE public.auto_user
  SET statut_actif = false,
      statut_expire = true
  WHERE num = p_num;

  RETURN true;
END;
$function$;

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
    v_product.temps, v_product.taux, false, now() + interval '1 day',
    p_request_id, 2
  )
  RETURNING num INTO v_num;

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
  v_profile public."user"%ROWTYPE;
  v_reward real;
  v_referral_code text;
  v_sponsor_id uuid;
  v_next_referral_code text;
  v_share real;
  v_level integer;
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

  SELECT profile.*
  INTO v_profile
  FROM public."user" AS profile
  WHERE profile.id = v_user_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'profile_not_found' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public."user" AS profile
  SET solde = coalesce(profile.solde, 0) + v_reward,
      tt_revenu = coalesce(profile.tt_revenu, 0) + v_reward,
      revenu_auj = coalesce(profile.revenu_auj, 0) + v_reward,
      revenu_hash = coalesce(profile.revenu_hash, 0) + v_reward,
      tt_revenucumule = coalesce(profile.tt_revenucumule, 0) + v_reward
  WHERE profile.id = v_user_id;

  IF v_position.temps <= 1 THEN
    DELETE FROM public.produit_user WHERE num = p_num;
  ELSE
    UPDATE public.produit_user
    SET collecte = false,
        expires_at = v_position.expires_at + interval '1 day',
        temps = v_position.temps - 1
    WHERE num = p_num;
  END IF;

  v_referral_code := v_profile.code_parrain;
  FOR v_level IN 1..3 LOOP
    EXIT WHEN v_referral_code IS NULL OR btrim(v_referral_code) = '';

    SELECT sponsor.id, sponsor.code_parrain
    INTO v_sponsor_id, v_next_referral_code
    FROM public."user" AS sponsor
    WHERE sponsor.code_invitation = btrim(v_referral_code)
      AND sponsor.id <> v_user_id
    ORDER BY sponsor.created_at
    LIMIT 1
    FOR UPDATE;
    EXIT WHEN NOT FOUND;

    v_share := v_reward * CASE v_level
      WHEN 1 THEN 0.20
      WHEN 2 THEN 0.03
      ELSE 0.02
    END;

    IF v_level = 1 THEN
      UPDATE public."user" AS sponsor
      SET solde = coalesce(sponsor.solde, 0) + v_share,
          benef_lv1 = coalesce(sponsor.benef_lv1, 0) + v_share,
          "TT_benefice" = coalesce(sponsor."TT_benefice", 0) + v_share,
          tt_revenucumule = coalesce(sponsor.tt_revenucumule, 0) + v_share,
          revenu_auj = coalesce(sponsor.revenu_auj, 0) + v_share
      WHERE sponsor.id = v_sponsor_id;
    ELSIF v_level = 2 THEN
      UPDATE public."user" AS sponsor
      SET solde = coalesce(sponsor.solde, 0) + v_share,
          benef_lv2 = coalesce(sponsor.benef_lv2, 0) + v_share,
          "TT_benefice" = coalesce(sponsor."TT_benefice", 0) + v_share,
          tt_revenucumule = coalesce(sponsor.tt_revenucumule, 0) + v_share,
          revenu_auj = coalesce(sponsor.revenu_auj, 0) + v_share
      WHERE sponsor.id = v_sponsor_id;
    ELSE
      UPDATE public."user" AS sponsor
      SET solde = coalesce(sponsor.solde, 0) + v_share,
          benef_lv3 = coalesce(sponsor.benef_lv3, 0) + v_share,
          "TT_benefice" = coalesce(sponsor."TT_benefice", 0) + v_share,
          tt_revenucumule = coalesce(sponsor.tt_revenucumule, 0) + v_share,
          revenu_auj = coalesce(sponsor.revenu_auj, 0) + v_share
      WHERE sponsor.id = v_sponsor_id;
    END IF;

    v_referral_code := v_next_referral_code;
  END LOOP;

  RETURN v_reward;
END;
$function$;

CREATE OR REPLACE FUNCTION public.activate_cm_reward(p_num bigint)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_reward public.gains_cm%ROWTYPE;
  v_profile public."user"%ROWTYPE;
  v_referral_count bigint;
  v_expected_rate double precision;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;

  SELECT gain.*
  INTO v_reward
  FROM public.gains_cm AS gain
  WHERE gain.num = p_num
    AND gain.id = v_user_id::text
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'cm_reward_not_found' USING ERRCODE = 'P0002';
  END IF;

  SELECT profile.*
  INTO v_profile
  FROM public."user" AS profile
  WHERE profile.id = v_user_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'profile_not_found' USING ERRCODE = 'P0002';
  END IF;

  v_expected_rate := CASE v_reward.niv_cmF
    WHEN 1 THEN 0.05
    WHEN 2 THEN 0.10
    WHEN 3 THEN 0.20
    WHEN 4 THEN 0.50
    WHEN 5 THEN 1.00
    ELSE NULL
  END;
  IF v_expected_rate IS NULL
     OR v_reward.taux IS DISTINCT FROM v_expected_rate
     OR v_reward.qts_F IS NULL THEN
    RAISE EXCEPTION 'invalid_cm_reward' USING ERRCODE = '22023';
  END IF;

  SELECT count(*)
  INTO v_referral_count
  FROM public."user" AS invitee
  WHERE invitee.code_parrain = v_profile.code_invitation;
  IF v_referral_count < v_reward.qts_F THEN
    RAISE EXCEPTION 'cm_referral_threshold_not_met' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.produit_user AS position
  SET revenu = position.revenu * (1 + v_expected_rate)
  WHERE position.id = v_user_id::text
    AND position.revenu IS NOT NULL;
  UPDATE public."user" AS profile
  SET niveau_cm = v_reward.niv_cmF
  WHERE profile.id = v_user_id;
  DELETE FROM public.gains_cm WHERE num = p_num;

  RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION public.initialize_profile(text, text, text, text)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.claim_daily_bonus(integer)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.spin_lottery()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.purchase_auto_investment(uuid, bigint, integer)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.settle_auto_investment(bigint)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.purchase_product(uuid, bigint)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.claim_product_income(bigint)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.activate_cm_reward(bigint)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.initialize_profile(text, text, text, text)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.claim_daily_bonus(integer)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.spin_lottery()
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.purchase_auto_investment(uuid, bigint, integer)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.settle_auto_investment(bigint)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.purchase_product(uuid, bigint)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.claim_product_income(bigint)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.activate_cm_reward(bigint)
  TO authenticated;
