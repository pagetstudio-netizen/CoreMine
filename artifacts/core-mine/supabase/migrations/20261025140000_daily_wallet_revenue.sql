-- Keep the daily wallet total accurate for every positive balance change.
-- The project uses GMT cron scheduling; 23:00 GMT is midnight in Africa/Lagos.

ALTER TABLE public."user"
  ADD COLUMN IF NOT EXISTS revenu_auj_jour date;

-- The previous counter had no date marker, so its value cannot be separated
-- into today's and prior days' credits. Start a clean daily total at rollout.
UPDATE public."user"
SET revenu_auj = 0,
    revenu_auj_jour = (pg_catalog.now() AT TIME ZONE 'Africa/Lagos')::date
WHERE revenu_auj_jour IS NULL;

COMMENT ON COLUMN public."user".revenu_auj_jour IS
  'Africa/Lagos calendar date for revenu_auj.';

CREATE OR REPLACE FUNCTION public.track_daily_wallet_revenue()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_today date := (pg_catalog.now() AT TIME ZONE 'Africa/Lagos')::date;
  v_daily_total real;
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.revenu_auj_jour := v_today;
    NEW.revenu_auj := greatest(coalesce(NEW.solde, 0), 0);
    RETURN NEW;
  END IF;

  v_daily_total := CASE
    WHEN OLD.revenu_auj_jour IS DISTINCT FROM v_today THEN 0
    ELSE coalesce(OLD.revenu_auj, 0)
  END;

  IF coalesce(NEW.solde, 0) > coalesce(OLD.solde, 0) THEN
    v_daily_total := v_daily_total
      + (coalesce(NEW.solde, 0) - coalesce(OLD.solde, 0));
  END IF;

  NEW.revenu_auj := v_daily_total;
  NEW.revenu_auj_jour := v_today;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.track_daily_wallet_revenue()
  FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_track_daily_wallet_revenue ON public."user";
CREATE TRIGGER trg_track_daily_wallet_revenue
  BEFORE INSERT OR UPDATE ON public."user"
  FOR EACH ROW
  EXECUTE FUNCTION public.track_daily_wallet_revenue();

CREATE OR REPLACE FUNCTION public.reset_daily_wallet_revenue()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_today date := (pg_catalog.now() AT TIME ZONE 'Africa/Lagos')::date;
  v_reset_count integer;
BEGIN
  UPDATE public."user" AS profile
  SET revenu_auj = 0,
      revenu_auj_jour = v_today
  WHERE profile.revenu_auj_jour IS DISTINCT FROM v_today;

  GET DIAGNOSTICS v_reset_count = ROW_COUNT;
  RETURN v_reset_count;
END;
$function$;

REVOKE ALL ON FUNCTION public.reset_daily_wallet_revenue()
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.claim_daily_bonus(p_amount integer)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_today date := (pg_catalog.now() AT TIME ZONE 'Africa/Lagos')::date;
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
      bonus_claimed_on = v_today
  WHERE profile.id = v_user_id
    AND profile.bonus_claimed_on IS DISTINCT FROM v_today;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'daily_reward_already_claimed' USING ERRCODE = 'P0001';
  END IF;

  RETURN v_reward;
END;
$function$;

REVOKE ALL ON FUNCTION public.claim_daily_bonus(integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.claim_daily_bonus(integer)
  TO authenticated;

SELECT cron.unschedule(jobid)
FROM cron.job
WHERE jobname = 'core-mine-reset-daily-wallet-revenue';

SELECT cron.schedule(
  'core-mine-reset-daily-wallet-revenue',
  '0 23 * * *',
  'SELECT public.reset_daily_wallet_revenue();'
);
