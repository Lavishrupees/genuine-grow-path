export type AdminSearchableUser = {
  id: string;
  name: string;
  email: string;
};

export function matchesAdminUserSearch(user: AdminSearchableUser, query: string) {
  const normalizedQuery = query.trim().toLowerCase();
  if (!normalizedQuery) return true;
  return [user.name, user.email, user.id].some((value) =>
    value.toLowerCase().includes(normalizedQuery),
  );
}

export function getAccountDeletionBlockReason(
  activeInvestmentCount: number,
  unsettledTransactionCount: number,
  balance: number,
) {
  if (activeInvestmentCount > 0) return "This account has an active investment and cannot be deleted yet.";
  if (unsettledTransactionCount > 0) return "This account has an unsettled transaction and cannot be deleted yet.";
  if (balance !== 0) return "This account has a non-zero cash balance and cannot be deleted yet.";
  return null;
}

export function getAdminAccountStatusLabel(status: string) {
  return status === "suspended" ? "Suspended" : "Active";
}