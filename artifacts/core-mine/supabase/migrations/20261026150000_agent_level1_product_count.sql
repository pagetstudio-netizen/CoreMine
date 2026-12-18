BEGIN;

CREATE OR REPLACE FUNCTION public.get_agent_level1_product_user_count()
RETURNS bigint
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT pg_catalog.count(DISTINCT referral.filleul_id)
  FROM public.parrainage AS referral
  JOIN public."user" AS referred_user
    ON referred_user.id = referral.filleul_id
  WHERE referral.parrain_id = auth.uid()
    AND referral.niveau = 1
    AND EXISTS (
      SELECT 1
      FROM public.produit_user AS position
      WHERE position.id = referral.filleul_id::text
        AND position.expires_at > pg_catalog.now()
    );
$function$;

REVOKE ALL ON FUNCTION public.get_agent_level1_product_user_count()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_agent_level1_product_user_count()
  TO authenticated;

COMMENT ON FUNCTION public.get_agent_level1_product_user_count() IS
  'Counts distinct level-one referrals with at least one active product for the authenticated user.';

COMMIT;
