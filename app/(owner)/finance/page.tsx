import { requireRole } from "@/lib/auth/require-role";
import { RoleShell } from "@/components/dashboard/role-shell";

export default async function Page() {
  const profile = await requireRole(["owner"]);
  return (
    <RoleShell title="Owner dashboard" profile={profile}>
      <p className="text-slate-600">Financial analytics arrive in Week 5. All figures will be calculated from company data only.</p>
    </RoleShell>
  );
}
