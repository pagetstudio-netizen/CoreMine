BEGIN;

DROP FUNCTION IF EXISTS public.admin_create_bonus_code(bigint, integer, text);
DROP FUNCTION IF EXISTS public.admin_list_bonus_codes();
DROP FUNCTION IF EXISTS public.admin_delete_bonus_code(uuid);
DROP FUNCTION IF EXISTS public.redeem_bonus_code(text);
DROP FUNCTION IF EXISTS private.require_bonus_admin();
DROP FUNCTION IF EXISTS private.bonus_redeem_error(text, integer);

NOTIFY pgrst, 'reload schema';
COMMIT;
