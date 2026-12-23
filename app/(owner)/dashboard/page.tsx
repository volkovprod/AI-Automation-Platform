import Link from "next/link";
import { requireRole } from "@/lib/auth/require-role";
import { RoleShell } from "@/components/dashboard/role-shell";
import { getDashboardData, eur } from "@/lib/data/dashboard";

function Card({ label, value, hint }: { label: string; value: string; hint?: string }) {
  return (
    <section className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
      <p className="text-sm text-slate-500">{label}</p>
      <p className="mt-1 text-3xl font-bold">{value}</p>
      {hint ? <p className="mt-1 text-sm text-slate-500">{hint}</p> : null}
    </section>
  );
}

export default async function Page() {
  const profile = await requireRole(["owner"]);
  const d = profile.company_id ? await getDashboardData(profile.company_id) : null;
  return (
    <RoleShell title="GuardianOps — владелец" profile={profile}>
      {!d ? (
        <p className="text-slate-600">Профиль не привязан к компании.</p>
      ) : (
        <>
          <p className="text-sm text-slate-500">
            Тип бизнеса: {d.businessType} · код подключения бота:{" "}
            <strong>{d.botCode ?? "—"}</strong> · цифры за 30 дней, только из
            реальных данных компании. Владелец смотрит результаты — работают
            менеджер и сотрудники.
          </p>
          <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
            <Card label="Выручка" value={eur(d.revenueCents)} />
            <Card label="Расходы" value={eur(d.expensesCents)} />
            <Card label="Прибыль" value={eur(d.profitCents)} />
            <Card
              label="Новые заявки"
              value={String(d.newEnquiries)}
              hint={d.missedEnquiries ? `без ответа дольше суток: ${d.missedEnquiries}` : "пропущенных нет"}
            />
            <Card
              label="Неоплаченные накладные"
              value={eur(d.unpaidInvoicesCents)}
              hint={`накладных: ${d.unpaidInvoices}`}
            />
            <Card
              label="Списания"
              value={eur(d.writeoffCents)}
              hint={`из них акции (выручка €0): ${eur(d.promoWriteoffCents)}`}
            />
            <Card
              label="Недостача, последняя инвентаризация"
              value={d.lastShortageCents === null ? "—" : eur(d.lastShortageCents)}
            />
            <Card
              label="Заканчивается на складе"
              value={String(d.lowStock.length)}
              hint={d.lowStock.slice(0, 3).map((s) => `${s.name} ${s.quantity} ${s.unit}`).join(", ") || "всё выше минимума"}
            />
          </div>
          <nav className="flex gap-4 text-sm font-medium text-brand-dark underline">
            <Link href="/customers">Клиенты</Link>
            <Link href="/enquiries">Заявки</Link>
            <Link href="/guardian">Guardian</Link>
            <Link href="/finance">Финансы</Link>
          </nav>
        </>
      )}
    </RoleShell>
  );
}
