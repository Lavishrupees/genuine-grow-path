import assert from "node:assert/strict";
import { test } from "node:test";
import { getAccountDeletionBlockReason, getAdminAccountStatusLabel, matchesAdminUserSearch } from "./admin-account-actions";

const user = {
  id: "5c96f5ea-0aaf-41e0-a207-55e84a08ee62",
  name: "Katrina James",
  email: "katrina@example.com",
};

test("search finds accounts by name, email, and account ID", () => {
  assert.equal(matchesAdminUserSearch(user, "KATRINA"), true);
  assert.equal(matchesAdminUserSearch(user, "katrina@example.com"), true);
  assert.equal(matchesAdminUserSearch(user, "5c96f5ea-0aaf"), true);
});

test("deletion is blocked while an active investment remains", () => {
  assert.equal(getAccountDeletionBlockReason(1, 0, 0), "This account has an active investment and cannot be deleted yet.");
});

test("deletion is blocked while a transaction is unsettled", () => {
  assert.equal(getAccountDeletionBlockReason(0, 1, 0), "This account has an unsettled transaction and cannot be deleted yet.");
});

test("deletion is blocked while a non-zero cash balance remains", () => {
  assert.equal(getAccountDeletionBlockReason(0, 0, 100), "This account has a non-zero cash balance and cannot be deleted yet.");
});

test("deletion is allowed only when the investment, transaction, and balance checks are clear", () => {
  assert.equal(getAccountDeletionBlockReason(0, 0, 0), null);
});

test("account status labels distinguish suspended accounts", () => {
  assert.equal(getAdminAccountStatusLabel("suspended"), "Suspended");
  assert.equal(getAdminAccountStatusLabel("active"), "Active");
});