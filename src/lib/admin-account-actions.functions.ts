import { createServerFn } from "@tanstack/react-start";
import { z } from "zod";
import { requireSupabaseAuth } from "@/integrations/supabase/auth-middleware";
import { getAccountDeletionBlockReason } from "@/lib/admin-account-actions";

const accountActionSchema = z.object({
  targetUserId: z.string().uuid(),
  action: z.enum(["suspend", "reactivate", "delete"]),
});

export const manageUserAccount = createServerFn({ method: "POST" })
  .middleware([requireSupabaseAuth])
  .inputValidator((input: unknown) => accountActionSchema.parse(input))
  .handler(async ({ data, context }) => {
    const { data: isAdmin, error: roleError } = await context.supabase.rpc("is_admin");
    if (roleError || !isAdmin) throw new Error("Only authorized administrators can manage accounts.");

    const { supabaseAdmin } = await import("@/integrations/supabase/client.server");
    const actorEmail = typeof context.claims.email === "string" ? context.claims.email : "";
    const { data: actionId, error: beginError } = await supabaseAdmin.rpc(
      "admin_begin_account_action",
      {
        _target_user_id: data.targetUserId,
        _action: data.action,
        _actor_user_id: context.userId,
        _actor_email: actorEmail,
      },
    );
    if (beginError || !actionId) {
      throw new Error(beginError?.message ?? "Could not record the account action.");
    }

    const { data: actionRecord, error: actionRecordError } = await context.supabase
      .from("admin_account_actions")
      .select("outcome, details")
      .eq("id", actionId)
      .single();
    if (actionRecordError || !actionRecord) {
      throw new Error("The account action could not be verified.");
    }
    if (actionRecord.outcome === "failed") {
      const reason = actionRecord.details;
      const message = reason && typeof reason === "object" && "error" in reason && typeof reason.error === "string"
        ? reason.error
        : "This account action was refused.";
      throw new Error(message);
    }

    try {
      if (data.action === "delete") {
        const [investmentsResult, transactionsResult, portfolioResult] = await Promise.all([
          context.supabase.from("investments").select("id").eq("user_id", data.targetUserId).ilike("status", "active").limit(1),
          context.supabase.from("transactions").select("id").eq("user_id", data.targetUserId).in("status", ["pending", "processing", "Pending", "Processing"]).limit(1),
          context.supabase.from("portfolios").select("balance").eq("user_id", data.targetUserId).maybeSingle(),
        ]);
        const { data: activeInvestments, error: investmentError } = investmentsResult;
        if (investmentError) throw new Error("Could not verify the account's investment status.");
        const { data: unresolvedTransactions, error: transactionError } = transactionsResult;
        if (transactionError) throw new Error("Could not verify the account's transaction status.");
        if (portfolioResult.error) throw new Error("Could not verify the account's cash balance.");
        const deletionBlockReason = getAccountDeletionBlockReason(
          activeInvestments?.length ?? 0,
          unresolvedTransactions?.length ?? 0,
          Number(portfolioResult.data?.balance ?? 0),
        );
        if (deletionBlockReason) throw new Error(deletionBlockReason);

        const { error } = await supabaseAdmin.auth.admin.deleteUser(data.targetUserId);
        if (error) throw new Error("The account could not be permanently deleted.");
      } else {
        const { error } = await supabaseAdmin.auth.admin.updateUserById(data.targetUserId, {
          ban_duration: data.action === "suspend" ? "876000h" : "none",
        });
        if (error) throw new Error("The account access status could not be changed.");
      }

      const { error: finishError } = await supabaseAdmin.rpc("admin_finish_account_action", {
        _action_id: actionId,
        _actor_user_id: context.userId,
        _succeeded: true,
      });
      if (finishError) {
        console.error("Account action audit completion failed", finishError);
        throw new Error("The account action was applied, but its activity record could not be completed.");
      }

      return { action: data.action, targetUserId: data.targetUserId };
    } catch (error) {
      const message = error instanceof Error ? error.message : "Account action failed.";
      const { error: auditError } = await supabaseAdmin.rpc("admin_finish_account_action", {
        _action_id: actionId,
        _actor_user_id: context.userId,
        _succeeded: false,
        _error_message: message,
      });
      if (auditError) console.error("Account action failure audit could not be completed", auditError);
      throw new Error(message);
    }
  });