import { requireRole } from "@/lib/auth/require-role";
import { RoleShell } from "@/components/dashboard/role-shell";
import { createClient } from "@/lib/supabase/server";
import { createCustomer } from "@/lib/data/actions";

export default async function Page() {
  const profile = await requireRole(["owner", "manager"]);
  const supabase = await createClient();
  const { data: customers } = await supabase
    .from("customers")
    .select("id, name, email, phone, notes, created_at")
    .order("created_at", { ascending: false })
    .limit(200);

  return (
    <RoleShell title="Клиенты" profile={profile}>
      <form action={createCustomer} className="grid gap-3 rounded-2xl border border-slate-200 bg-white p-5 sm:grid-cols-2">
        <input name="name" required placeholder="Название / имя" className="rounded-lg border px-3 py-2" />
        <input name="phone" placeholder="Телефон" className="rounded-lg border px-3 py-2" />
        <input name="email" type="email" placeholder="Email" className="rounded-lg border px-3 py-2" />
        <input name="notes" placeholder="Заметка" className="rounded-lg border px-3 py-2" />
        <button className="rounded-lg bg-brand px-4 py-2 font-medium text-white sm:col-span-2">
          Добавить клиента
        </button>
      </form>
      <div className="overflow-x-auto rounded-2xl border border-slate-200 bg-white">
        <table className="w-full text-left text-sm">
          <thead className="bg-slate-50 text-slate-500">
            <tr><th className="px-4 py-3">Клиент</th><th className="px-4 py-3">Телефон</th><th className="px-4 py-3">Email</th><th className="px-4 py-3">Заметка</th></tr>
          </thead>
          <tbody>
            {(customers ?? []).map((c) => (
              <tr key={c.id} className="border-t">
                <td className="px-4 py-3 font-medium">{c.name}</td>
                <td className="px-4 py-3">{c.phone ?? "—"}</td>
                <td className="px-4 py-3">{c.email ?? "—"}</td>
                <td className="px-4 py-3 text-slate-500">{c.notes ?? ""}</td>
              </tr>
            ))}
            {!customers?.length && (
              <tr><td className="px-4 py-6 text-slate-500" colSpan={4}>Клиентов пока нет.</td></tr>
            )}
          </tbody>
        </table>
      </div>
    </RoleShell>
  );
}
