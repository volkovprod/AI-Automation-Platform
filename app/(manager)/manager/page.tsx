import Link from "next/link";
import { requireRole } from "@/lib/auth/require-role";
import { RoleShell } from "@/components/dashboard/role-shell";

export default async function Page() {
  const profile = await requireRole(["manager"]);
  return (
    <RoleShell title="GuardianOps — менеджер" profile={profile}>
      <p className="text-slate-600">
        Рабочие функции у менеджера и сотрудников: заявки, клиенты, накладные,
        списания, корректировки с причиной, закрытие инвентаризации.
      </p>
      <nav className="flex gap-4 text-sm font-medium text-brand-dark underline">
        <Link href="/enquiries">Заявки</Link>
        <Link href="/customers">Клиенты</Link>
      </nav>
    </RoleShell>
  );
}
