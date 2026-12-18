-- Run inside BEGIN/ROLLBACK with core_mine.test_user_id set to the dedicated
-- account. Explicit negative IDs avoid advancing production sequences.
DO $test$
DECLARE
  v_user uuid := current_setting('core_mine.test_user_id')::uuid;
  v_session uuid := gen_random_uuid();
  v_id bigint := -9000000000000000000 + (random()*1000000)::bigint;
  v_baseline bigint;
  v_blocked boolean := false;
BEGIN
  INSERT INTO auth.sessions(id,user_id) VALUES (v_session,v_user);
  SELECT count(*) INTO v_baseline FROM public.support_chat_messages
    WHERE user_id=v_user AND sender_role='admin' AND is_read IS FALSE;
  INSERT INTO public.support_chat_messages
    (id,user_id,sender_id,sender_role,message,is_read)
  VALUES (v_id,v_user,v_user,'admin','Temporary unread fixture',false),
    (v_id+1,v_user,v_user,'admin','Temporary unread fixture',false),
    (v_id+2,v_user,v_user,'user','Temporary outgoing fixture',false),
    (v_id+3,v_user,v_user,'admin','Temporary read fixture',true);
  PERFORM set_config('request.jwt.claim.sub',v_user::text,true);
  PERFORM set_config('request.jwt.claims',jsonb_build_object(
    'sub',v_user,'role','authenticated','session_id',v_session)::text,true);
  SET LOCAL ROLE authenticated;
  IF public.support_chat_unread_count() <> v_baseline+2 THEN
    RAISE EXCEPTION 'Unread count includes outgoing or read messages';
  END IF;
  RESET ROLE;
  IF EXISTS (SELECT 1 FROM public.support_chat_messages
      WHERE id IN (v_id,v_id+1) AND is_read) THEN
    RAISE EXCEPTION 'Counting must not mark messages read';
  END IF;
  SET LOCAL ROLE authenticated;
  PERFORM public.support_chat_get_messages(NULL);
  IF public.support_chat_unread_count() <> 0 THEN
    RAISE EXCEPTION 'Opening conversation did not clear unread replies';
  END IF;
  RESET ROLE;
  IF (SELECT is_read FROM public.support_chat_messages WHERE id=v_id+2) THEN
    RAISE EXCEPTION 'User cannot mark their own outgoing message read';
  END IF;
  DELETE FROM auth.sessions WHERE id=v_session;
  SET LOCAL ROLE authenticated;
  BEGIN
    PERFORM public.support_chat_unread_count();
  EXCEPTION WHEN SQLSTATE 'PT401' THEN v_blocked := true;
  END;
  IF NOT v_blocked THEN RAISE EXCEPTION 'Revoked session counted messages'; END IF;
  SET LOCAL ROLE anon;
  v_blocked := false;
  BEGIN
    PERFORM public.support_chat_unread_count();
  EXCEPTION WHEN insufficient_privilege THEN v_blocked := true;
  END;
  IF NOT v_blocked THEN RAISE EXCEPTION 'Anonymous message count permitted'; END IF;
  RESET ROLE;
END;
$test$;
