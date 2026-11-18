import { createServerFn } from "@tanstack/react-start";
import { z } from "zod";
import { requireSupabaseAuth } from "@/integrations/supabase/auth-middleware";

const accountActionSchema = z.object({
  targetUserId: z.string().uuid(),
  action: z.enum(["suspend", "reactivate", "delete"]),
});

export const manageUserAccount = createServerFn({ method: "POST" })
  .middleware([requireSupabaseAuth])
  .inputValidator((input: unknown) => accountActionSchema.parse(input))
  .handler(async ({ data, context }) => {
    const { data: actionId, error: beginError } = await context.supabase.rpc(
      "admin_begin_account_action",
      { _target_user_id: data.targetUserId, _action: data.action },
    );
    if (beginError || !actionId) {
      throw new Error(beginError?.message ?? "Could not record the account action.");
    }

    try {
      const { supabaseAdmin } = await import("@/integrations/supabase/client.server");

      if (data.action === "delete") {
        const { data: activeInvestments, error: investmentError } = await context.supabase
          .from("investments")
          .select("id")
          .eq("user_id", data.targetUserId)
          .eq("status", "Active")
          .limit(1);
        if (investmentError) throw new Error("Could not verify the account's investment status.");
        if (activeInvestments?.length) {
          throw new Error("This account has an active investment and cannot be deleted yet.");
        }

        const { data: unresolvedTransactions, error: transactionError } = await context.supabase
          .from("transactions")
          .select("id")
          .eq("user_id", data.targetUserId)
          .in("status", ["pending", "processing"])
          .limit(1);
        if (transactionError) throw new Error("Could not verify the account's transaction status.");
        if (unresolvedTransactions?.length) {
          throw new Error("This account has an unsettled transaction and cannot be deleted yet.");
        }

        const { error } = await supabaseAdmin.auth.admin.deleteUser(data.targetUserId, true);
        if (error) throw new Error("The account could not be permanently deleted.");
      } else {
        const { error } = await supabaseAdmin.auth.admin.updateUserById(data.targetUserId, {
          ban_duration: data.action === "suspend" ? "876000h" : "none",
        });
        if (error) throw new Error("The account access status could not be changed.");
      }

      const { error: finishError } = await context.supabase.rpc("admin_finish_account_action", {
        _action_id: actionId,
        _succeeded: true,
        _error_message: null,
      });
      if (finishError) {
        console.error("Account action audit completion failed", finishError);
        throw new Error("The account action was applied, but its activity record could not be completed.");
      }

      return { action: data.action, targetUserId: data.targetUserId };
    } catch (error) {
      const message = error instanceof Error ? error.message : "Account action failed.";
      const { error: auditError } = await context.supabase.rpc("admin_finish_account_action", {
        _action_id: actionId,
        _succeeded: false,
        _error_message: message,
      });
      if (auditError) console.error("Account action failure audit could not be completed", auditError);
      throw new Error(message);
    }
  });