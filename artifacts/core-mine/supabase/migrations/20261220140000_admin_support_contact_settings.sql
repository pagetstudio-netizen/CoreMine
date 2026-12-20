ALTER TABLE public.service
  ADD COLUMN IF NOT EXISTS support_enabled boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS support_platform text NOT NULL DEFAULT 'telegram',
  ADD COLUMN IF NOT EXISTS support_url text;
