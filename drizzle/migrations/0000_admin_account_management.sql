ALTER TABLE public.profiles
  ADD COLUMN account_status text NOT NULL DEFAULT 'active';

CREATE TABLE public.admin_account_actions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_user_id uuid NOT NULL,
  actor_email text NOT NULL,
  target_user_id uuid NOT NULL,
  target_email text NOT NULL,
  target_name text NOT NULL,
  action text NOT NULL,
  outcome text NOT NULL DEFAULT 'pending',
  details jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  completed_at timestamptz
);

GRANT SELECT ON public.admin_account_actions TO authenticated;
GRANT ALL ON public.admin_account_actions TO service_role;
ALTER TABLE public.admin_account_actions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "admins read account action history" ON public.admin_account_actions
  FOR SELECT TO authenticated USING (public.is_admin());

ALTER TABLE public.transactions DROP CONSTRAINT transactions_user_id_fkey;
ALTER TABLE public.investments DROP CONSTRAINT investments_user_id_fkey;
ALTER TABLE public.investments DROP CONSTRAINT investments_portfolio_id_fkey;
ALTER TABLE public.chat_messages DROP CONSTRAINT chat_messages_user_id_fkey;

CREATE OR REPLACE FUNCTION public.guard_profile_financials()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'app_private'
AS $function$
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_admin() THEN
    IF NEW.balance IS DISTINCT FROM OLD.balance
       OR NEW.invested IS DISTINCT FROM OLD.invested
       OR NEW.total_deposits IS DISTINCT FROM OLD.total_deposits
       OR NEW.total_withdrawals IS DISTINCT FROM OLD.total_withdrawals
       OR NEW.verified IS DISTINCT FROM OLD.verified
       OR NEW.account_status IS DISTINCT FROM OLD.account_status
       OR NEW.id IS DISTINCT FROM OLD.id THEN
      RAISE EXCEPTION 'Not allowed: account financial and access values are managed by Genuine Investment';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_begin_account_action(_target_user_id uuid, _action text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'app_private'
AS $function$
DECLARE
  _actor_id uuid := auth.uid();
  _actor_email text := COALESCE(auth.jwt()->>'email', '');
  _target_email text;
  _target_name text;
  _account_status text;
  _action_id uuid;
BEGIN
  IF _actor_id IS NULL OR NOT public.is_admin() THEN RAISE EXCEPTION 'forbidden'; END IF;
  IF _action NOT IN ('suspend', 'reactivate', 'delete') THEN RAISE EXCEPTION 'invalid action'; END IF;
  IF _target_user_id = _actor_id THEN RAISE EXCEPTION 'You cannot change or delete your own account'; END IF;
  IF EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = _target_user_id AND role = 'admin') THEN
    RAISE EXCEPTION 'Administrator accounts cannot be changed or deleted here';
  END IF;

  SELECT email, name, account_status INTO _target_email, _target_name, _account_status
  FROM public.profiles WHERE id = _target_user_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Account not found'; END IF;
  IF _action = 'suspend' AND _account_status = 'suspended' THEN RAISE EXCEPTION 'Account is already suspended'; END IF;
  IF _action = 'reactivate' AND _account_status <> 'suspended' THEN RAISE EXCEPTION 'Account is not suspended'; END IF;

  INSERT INTO public.admin_account_actions (actor_user_id, actor_email, target_user_id, target_email, target_name, action)
  VALUES (_actor_id, _actor_email, _target_user_id, COALESCE(_target_email, ''), COALESCE(_target_name, ''), _action)
  RETURNING id INTO _action_id;
  RETURN _action_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_finish_account_action(_action_id uuid, _succeeded boolean, _error_message text DEFAULT NULL)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'app_private'
AS $function$
DECLARE
  _action text;
  _target_id uuid;
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_admin() THEN RAISE EXCEPTION 'forbidden'; END IF;
  SELECT action, target_user_id INTO _action, _target_id
  FROM public.admin_account_actions
  WHERE id = _action_id AND actor_user_id = auth.uid() AND outcome = 'pending'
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

REVOKE ALL ON FUNCTION public.admin_begin_account_action(uuid, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_finish_account_action(uuid, boolean, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_begin_account_action(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_finish_account_action(uuid, boolean, text) TO authenticated;