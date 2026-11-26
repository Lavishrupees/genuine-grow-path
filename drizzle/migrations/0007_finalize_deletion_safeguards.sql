REVOKE ALL ON FUNCTION public.admin_begin_account_action(uuid, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.admin_finish_account_action(uuid, boolean, text) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.admin_begin_account_action(_target_user_id uuid, _action text, _actor_user_id uuid, _actor_email text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'app_private'
AS $function$
DECLARE
  _target_email text := '';
  _target_name text := '';
  _account_status text;
  _action_id uuid;
  _reason text;
BEGIN
  IF _actor_user_id IS NULL OR NOT public.has_role(_actor_user_id, 'admin'::app_role) THEN RAISE EXCEPTION 'forbidden'; END IF;
  IF _action NOT IN ('suspend', 'reactivate', 'delete') THEN RAISE EXCEPTION 'invalid action'; END IF;

  SELECT email, name, account_status INTO _target_email, _target_name, _account_status
  FROM public.profiles WHERE id = _target_user_id;

  IF NOT FOUND THEN
    _reason := 'Account not found';
  ELSIF _target_user_id = _actor_user_id THEN
    _reason := 'You cannot change or delete your own account';
  ELSIF EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = _target_user_id AND role = 'admin') THEN
    _reason := 'Administrator accounts cannot be changed or deleted here';
  ELSIF _action = 'suspend' AND _account_status = 'suspended' THEN
    _reason := 'Account is already suspended';
  ELSIF _action = 'reactivate' AND _account_status <> 'suspended' THEN
    _reason := 'Account is not suspended';
  ELSIF _action = 'delete' AND EXISTS (
    SELECT 1 FROM public.investments WHERE user_id = _target_user_id AND lower(status) = 'active'
  ) THEN
    _reason := 'This account has an active investment and cannot be deleted yet.';
  ELSIF _action = 'delete' AND EXISTS (
    SELECT 1 FROM public.transactions WHERE user_id = _target_user_id AND lower(status) IN ('pending', 'processing')
  ) THEN
    _reason := 'This account has an unsettled transaction and cannot be deleted yet.';
  ELSIF _action = 'delete' AND EXISTS (
    SELECT 1 FROM public.portfolios WHERE user_id = _target_user_id AND balance <> 0
  ) THEN
    _reason := 'This account has a non-zero cash balance and cannot be deleted yet.';
  END IF;

  INSERT INTO public.admin_account_actions (
    actor_user_id, actor_email, target_user_id, target_email, target_name,
    action, outcome, details, completed_at
  ) VALUES (
    _actor_user_id, COALESCE(_actor_email, ''), _target_user_id, COALESCE(_target_email, ''), COALESCE(_target_name, ''),
    _action,
    CASE WHEN _reason IS NULL THEN 'pending' ELSE 'failed' END,
    CASE WHEN _reason IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('error', _reason) END,
    CASE WHEN _reason IS NULL THEN NULL ELSE now() END
  )
  RETURNING id INTO _action_id;
  RETURN _action_id;
END;
$function$;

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