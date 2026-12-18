BEGIN;
-- Counts only admin replies addressed to the caller, without marking them read.
CREATE OR REPLACE FUNCTION public.support_chat_unread_count()
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '28000';
  END IF;
  PERFORM public.require_active_session();
  RETURN (
    SELECT count(*) FROM public.support_chat_messages AS message
    WHERE message.user_id = auth.uid()
      AND message.sender_role = 'admin'
      AND message.is_read IS FALSE
  );
END;
$function$;
REVOKE ALL ON FUNCTION public.support_chat_unread_count() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.support_chat_unread_count() TO authenticated;
NOTIFY pgrst, 'reload schema';
COMMIT;
