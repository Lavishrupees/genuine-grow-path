CREATE OR REPLACE FUNCTION public.is_account_active()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = auth.uid() AND account_status = 'active'
  );
$function$;

REVOKE ALL ON FUNCTION public.is_account_active() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_account_active() TO authenticated;

CREATE POLICY "active account access gate" ON public.profiles
  AS RESTRICTIVE FOR ALL TO authenticated
  USING (public.is_admin() OR id = auth.uid())
  WITH CHECK (public.is_admin() OR id = auth.uid());

CREATE POLICY "active account access gate" ON public.portfolios
  AS RESTRICTIVE FOR ALL TO authenticated
  USING (public.is_admin() OR public.is_account_active())
  WITH CHECK (public.is_admin() OR public.is_account_active());

CREATE POLICY "active account access gate" ON public.investments
  AS RESTRICTIVE FOR ALL TO authenticated
  USING (public.is_admin() OR public.is_account_active())
  WITH CHECK (public.is_admin() OR public.is_account_active());

CREATE POLICY "active account access gate" ON public.transactions
  AS RESTRICTIVE FOR ALL TO authenticated
  USING (public.is_admin() OR public.is_account_active())
  WITH CHECK (public.is_admin() OR public.is_account_active());

CREATE POLICY "active account access gate" ON public.user_roles
  AS RESTRICTIVE FOR ALL TO authenticated
  USING (public.is_admin() OR public.is_account_active())
  WITH CHECK (public.is_admin() OR public.is_account_active());

CREATE POLICY "active account access gate" ON public.chat_conversations
  AS RESTRICTIVE FOR ALL TO authenticated
  USING (public.is_admin() OR public.is_account_active())
  WITH CHECK (public.is_admin() OR public.is_account_active());

CREATE POLICY "active account access gate" ON public.chat_messages
  AS RESTRICTIVE FOR ALL TO authenticated
  USING (public.is_admin() OR public.is_account_active())
  WITH CHECK (public.is_admin() OR public.is_account_active());