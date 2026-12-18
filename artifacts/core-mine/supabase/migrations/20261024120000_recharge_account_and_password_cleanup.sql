-- Remove legacy plaintext password storage. Supabase Auth remains the only
-- password store for the application.
ALTER TABLE public."user"
  DROP COLUMN IF EXISTS mot_passe;

-- Capture the account number used by the customer so manual deposit checks
-- can match a pending recharge to the payment source.
ALTER TABLE public.recharge
  ADD COLUMN IF NOT EXISTS numero_compte text;
