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

CREATE OR REPLACE FUNCTION public.admin_finish_account_action(_action_id uuid, _actor_user_id uuid, _succeeded boolean, _error_message text DEFAULT NULL)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'app_private'
AS $function$
DECLARE
  _action text;
  _target_id uuid;
BEGIN
  IF _actor_user_id IS NULL OR NOT public.has_role(_actor_user_id, 'admin'::app_role) THEN RAISE EXCEPTION 'forbidden'; END IF;
  SELECT action, target_user_id INTO _action, _target_id
  FROM public.admin_account_actions
  WHERE id = _action_id AND actor_user_id = _actor_user_id AND outcome = 'pending'
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Action record not found or already completed'; END IF;

  IF _succeeded AND _action IN ('suspend', 'reactivate') THEN
    UPDATE public.profiles
    SET account_status = CASE WHEN _action = 'suspend' THEN 'suspended' ELSE 'active' END
    WHERE id = _target_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'Account no longer exists'; END IF;
  END IF;

  UPDATE public.admin_account_actions
  SET outcome = CASE WHEN _succeeded THEN 'completed' ELSE 'failed' END,
      details = CASE WHEN _succeeded THEN '{}'::jsonb ELSE jsonb_build_object('error', COALESCE(_error_message, 'Operation failed')) END,
      completed_at = now()
  WHERE id = _action_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.admin_begin_account_action(uuid, text, uuid, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.admin_finish_account_action(uuid, uuid, boolean, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_begin_account_action(uuid, text, uuid, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.admin_finish_account_action(uuid, uuid, boolean, text) TO service_role;