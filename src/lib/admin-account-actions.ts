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