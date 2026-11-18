ALTER TABLE public.portfolios DROP CONSTRAINT portfolios_user_id_fkey;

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

  RETURN OLD;
END;
$function$;

CREATE TRIGGER prepare_user_account_deletion
BEFORE DELETE ON auth.users
FOR EACH ROW
EXECUTE FUNCTION public.prepare_user_account_deletion();