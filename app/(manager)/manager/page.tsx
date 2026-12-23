import { requireRole } from "@/lib/auth/require-role";
import { RoleShell } from "@/components/dashboard/role-shell";

export default async function Page() {
  const profile = await requireRole(["manager"]);
  return (
    <RoleShell title="Manager dashboard" profile={profile}>
      <p className="text-slate-600">Enquiries, customers, orders, schedule and employees arrive in Weeks 2-3.</p>
    </RoleShell>
  );
}
