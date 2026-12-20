-- Remove the fixed-term investment module and all of its stored positions.
-- This forward migration keeps existing migration history immutable.
DO $$
DECLARE
  scheduled_job record;
BEGIN
  IF to_regclass('cron.job') IS NOT NULL THEN
    FOR scheduled_job IN
      SELECT jobid FROM cron.job
      WHERE jobname = 'core-mine-settle-mature-investments'
    LOOP
      PERFORM cron.unschedule(scheduled_job.jobid);
    END LOOP;
  END IF;
END;
$$;

DROP FUNCTION IF EXISTS public.settle_mature_auto_investments();
DROP FUNCTION IF EXISTS public.settle_auto_investment(bigint);
DROP FUNCTION IF EXISTS public.purchase_auto_investment(uuid, bigint, integer);

DROP TABLE IF EXISTS public.auto_user CASCADE;
DROP TABLE IF EXISTS public.auto CASCADE;
