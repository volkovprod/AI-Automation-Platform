import { requireRole } from "@/lib/auth/require-role";
import { RoleShell } from "@/components/dashboard/role-shell";

export default async function Page() {
  const profile = await requireRole(["owner"]);
  return (
    <RoleShell title="Owner dashboard" profile={profile}>
      <p className="text-slate-600">Revenue, expenses, profit, losses, missed leads and AI recommendations arrive in Module 2 (Week 2).</p>
    </RoleShell>
  );
}
