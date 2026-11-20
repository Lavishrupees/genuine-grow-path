import { describe, expect, test } from "bun:test";
import { getAccountDeletionBlockReason, getAdminAccountStatusLabel, matchesAdminUserSearch } from "./admin-account-actions";

const user = {
  id: "5c96f5ea-0aaf-41e0-a207-55e84a08ee62",
  name: "Katrina James",
  email: "katrina@example.com",
};

describe("admin account search", () => {
  test("finds users by name without case sensitivity", () => {
    expect(matchesAdminUserSearch(user, "KATRINA")).toBe(true);
  });

  test("finds users by email", () => {
    expect(matchesAdminUserSearch(user, "katrina@example.com")).toBe(true);
  });

  test("finds users by account ID", () => {
    expect(matchesAdminUserSearch(user, "5c96f5ea-0aaf")).toBe(true);
  });
});

describe("account deletion safeguards", () => {
  test("blocks deletion while any active investment remains", () => {
    expect(getAccountDeletionBlockReason(1, 0)).toBe(
      "This account has an active investment and cannot be deleted yet.",
    );
  });

  test("blocks deletion while any transaction is unsettled", () => {
    expect(getAccountDeletionBlockReason(0, 1)).toBe(
      "This account has an unsettled transaction and cannot be deleted yet.",
    );
  });

  test("allows deletion when no investments or transactions are unsettled", () => {
    expect(getAccountDeletionBlockReason(0, 0)).toBeNull();
  });
});

describe("account status display", () => {
  test("shows suspended status for a suspended account", () => {
    expect(getAdminAccountStatusLabel("suspended")).toBe("Suspended");
  });

  test("defaults other account statuses to Active", () => {
    expect(getAdminAccountStatusLabel("active")).toBe("Active");
  });
});