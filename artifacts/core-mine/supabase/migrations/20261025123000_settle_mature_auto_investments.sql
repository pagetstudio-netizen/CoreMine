-- Settle matured auto-investments independently of a user's device being open.
-- The per-user RPC remains available for immediate settlement initiated by the
-- signed-in user, while this batch function is reserved for the scheduled job.

CREATE OR REPLACE FUNCTION public.settle_mature_auto_investments()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_position public.auto_user%ROWTYPE;
  v_processed integer := 0;
BEGIN
  FOR v_position IN
    SELECT position.*
    FROM public.auto_user AS position
    WHERE position.statut_expire IS DISTINCT FROM TRUE
      AND position.expires_at IS NOT NULL
      AND position.expires_at <= now()
      AND coalesce(position.montant, 0) > 0
    ORDER BY position.expires_at, position.num
    FOR UPDATE SKIP LOCKED
  LOOP
    UPDATE public."user" AS profile
    SET solde = coalesce(profile.solde, 0) + v_position.montant,
        revenu_minage = coalesce(profile.revenu_minage, 0)
          + coalesce(v_position.benef, 0),
        tt_revenucumule = coalesce(profile.tt_revenucumule, 0)
          + coalesce(v_position.benef, 0)
    WHERE profile.id = v_position.id::uuid;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'profile_not_found_for_mature_investment'
        USING ERRCODE = 'P0002';
    END IF;

    UPDATE public.auto_user
    SET statut_actif = false,
        statut_expire = true
    WHERE num = v_position.num
      AND statut_expire IS DISTINCT FROM TRUE;

    v_processed := v_processed + 1;
  END LOOP;

  RETURN v_processed;
END;
$function$;

REVOKE ALL ON FUNCTION public.settle_mature_auto_investments()
  FROM PUBLIC, anon, authenticated;

CREATE EXTENSION IF NOT EXISTS pg_cron;

SELECT cron.unschedule(jobid)
FROM cron.job
WHERE jobname = 'core-mine-settle-mature-investments';

SELECT cron.schedule(
  'core-mine-settle-mature-investments',
  '* * * * *',
  'SELECT public.settle_mature_auto_investments();'
);
