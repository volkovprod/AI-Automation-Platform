import { requireRole } from "@/lib/auth/require-role";
import { RoleShell } from "@/components/dashboard/role-shell";

export default async function Page() {
  const profile = await requireRole(["employee"]);
  return (
    <RoleShell title="Employee dashboard" profile={profile}>
      <p className="text-slate-600">Your jobs for today, checklists and reports arrive in Week 4 as a mobile-first PWA.</p>
    </RoleShell>
  );
}
