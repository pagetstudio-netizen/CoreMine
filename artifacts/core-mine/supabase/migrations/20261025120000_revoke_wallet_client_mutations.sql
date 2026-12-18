-- Sensitive wallet state is changed only by authenticated SECURITY DEFINER RPCs.
-- Keep existing SELECT grants and row-level policies intact.
REVOKE INSERT, UPDATE, DELETE ON TABLE
  public."user",
  public.auto_user,
  public.produit_user,
  public.gains_cm,
  public.bonus_user
FROM PUBLIC, anon, authenticated;
