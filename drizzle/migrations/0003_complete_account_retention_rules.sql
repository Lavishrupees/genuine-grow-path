CREATE OR REPLACE FUNCTION public.prepare_user_account_deletion()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
BEGIN
  UPDATE public.chat_conversations
  SET visitor_name = 'Deleted account',
      visitor_email = '',
      visitor_token = gen_random_uuid()
  WHERE user_id = OLD.id;

  UPDATE public.chat_messages
  SET user_id = NULL
  WHERE user_id = OLD.id;

  DELETE FROM public.portfolios WHERE user_id = OLD.id;
  RETURN OLD;
END;
$function$;

DROP POLICY "active account access gate" ON public.chat_conversations;
CREATE POLICY "active account access gate" ON public.chat_conversations
  AS RESTRICTIVE FOR ALL TO anon, authenticated
  USING (auth.uid() IS NULL OR public.is_admin() OR public.is_account_active())
  WITH CHECK (auth.uid() IS NULL OR public.is_admin() OR public.is_account_active());

DROP POLICY "active account access gate" ON public.chat_messages;
CREATE POLICY "active account access gate" ON public.chat_messages
  AS RESTRICTIVE FOR ALL TO anon, authenticated
  USING (auth.uid() IS NULL OR public.is_admin() OR public.is_account_active())
  WITH CHECK (auth.uid() IS NULL OR public.is_admin() OR public.is_account_active());