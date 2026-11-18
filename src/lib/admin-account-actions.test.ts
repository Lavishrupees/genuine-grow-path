import { describe, expect, test } from "bun:test";
import { matchesAdminUserSearch } from "./admin-account-actions";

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