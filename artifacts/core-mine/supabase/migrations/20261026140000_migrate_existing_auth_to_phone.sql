BEGIN;

CREATE TEMP TABLE coremine_phone_auth_targets
ON COMMIT DROP
AS
SELECT
  profile.id,
  regexp_replace(coalesce(profile.whatsapp, ''), '[^0-9]', '', 'g')
    || '@gmail.com' AS target_email,
  'coremine-phone-migration-'
    || replace(profile.id::text, '-', '')
    || '@gmail.com' AS temporary_email
FROM public."user" AS profile
JOIN auth.users AS auth_user ON auth_user.id = profile.id
WHERE length(regexp_replace(coalesce(profile.whatsapp, ''), '[^0-9]', '', 'g'))
  BETWEEN 6 AND 15;

DO $migration$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM coremine_phone_auth_targets
    GROUP BY lower(target_email)
    HAVING count(*) > 1
  ) THEN
    RAISE EXCEPTION 'phone_auth_migration_duplicate_numbers';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM coremine_phone_auth_targets AS target
    JOIN auth.users AS existing_user
      ON lower(existing_user.email) = lower(target.target_email)
     AND existing_user.id <> target.id
    WHERE NOT EXISTS (
      SELECT 1
      FROM coremine_phone_auth_targets AS migrating_user
      WHERE migrating_user.id = existing_user.id
    )
  ) THEN
    RAISE EXCEPTION 'phone_auth_migration_email_collision';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM coremine_phone_auth_targets AS target
    JOIN auth.users AS auth_user ON auth_user.id = target.id
    WHERE nullif(btrim(auth_user.email_change), '') IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'phone_auth_migration_pending_email_change';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM coremine_phone_auth_targets AS target
    JOIN auth.users AS existing_user
      ON lower(existing_user.email) = lower(target.temporary_email)
     AND existing_user.id <> target.id
  ) THEN
    RAISE EXCEPTION 'phone_auth_migration_temporary_email_collision';
  END IF;
END;
$migration$;

UPDATE auth.users AS auth_user
SET email = target.temporary_email
FROM coremine_phone_auth_targets AS target
WHERE auth_user.id = target.id;

UPDATE auth.users AS auth_user
SET email = target.target_email
FROM coremine_phone_auth_targets AS target
WHERE auth_user.id = target.id;

UPDATE auth.identities AS identity
SET identity_data = jsonb_set(
  coalesce(identity.identity_data, '{}'::jsonb),
  '{email}',
  to_jsonb(target.target_email),
  true
)
FROM coremine_phone_auth_targets AS target
WHERE identity.user_id = target.id
  AND identity.provider = 'email';

UPDATE public."user" AS profile
SET email = target.target_email
FROM coremine_phone_auth_targets AS target
WHERE profile.id = target.id;

DO $verification$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM coremine_phone_auth_targets AS target
    JOIN auth.users AS auth_user ON auth_user.id = target.id
    JOIN public."user" AS profile ON profile.id = target.id
    WHERE lower(auth_user.email) <> lower(target.target_email)
       OR lower(coalesce(profile.email, '')) <> lower(target.target_email)
       OR EXISTS (
         SELECT 1
         FROM auth.identities AS identity
         WHERE identity.user_id = target.id
           AND identity.provider = 'email'
           AND lower(coalesce(identity.identity_data->>'email', ''))
             <> lower(target.target_email)
       )
  ) THEN
    RAISE EXCEPTION 'phone_auth_migration_verification_failed';
  END IF;
END;
$verification$;

COMMIT;
