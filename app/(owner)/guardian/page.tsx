import { requireRole } from "@/lib/auth/require-role";
import { RoleShell } from "@/components/dashboard/role-shell";

export default async function Page() {
  const profile = await requireRole(["owner"]);
  return (
    <RoleShell title="Owner dashboard" profile={profile}>
      <p className="text-slate-600">AI Business Guardian arrives in Week 6. It will explain figures and cite the data behind every conclusion.</p>
    </RoleShell>
  );
}
