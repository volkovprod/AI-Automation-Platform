import { requireRole } from "@/lib/auth/require-role";
import { RoleShell } from "@/components/dashboard/role-shell";
import { createClient } from "@/lib/supabase/server";
import { createEnquiry, setEnquiryStatus, } from "@/lib/data/actions";
import { eur } from "@/lib/data/dashboard";

const STATUSES = ["new", "classified", "replied", "converted", "lost"] as const;

export default async function Page() {
  const profile = await requireRole(["owner", "manager"]);
  const supabase = await createClient();
  const { data: enquiries } = await supabase
    .from("enquiries")
    .select("id, source, contact_name, contact_phone, message, status, value_cents, first_response_at, created_at")
    .order("created_at", { ascending: false })
    .limit(200);

  return (
    <RoleShell title="Заявки" profile={profile}>
      <p className="text-sm text-slate-500">
        Заявки с сайта, WhatsApp и телефона в одном месте. Неотвеченные дольше
        суток видны владельцу на дашборде как пропущенные.
      </p>
      <form action={createEnquiry} className="grid gap-3 rounded-2xl border border-slate-200 bg-white p-5 sm:grid-cols-2">
        <input name="contact_name" placeholder="Имя клиента" className="rounded-lg border px-3 py-2" />
        <input name="contact_phone" placeholder="Телефон" className="rounded-lg border px-3 py-2" />
        <select name="source" className="rounded-lg border px-3 py-2" defaultValue="manual">
          <option value="manual">Вручную</option>
          <option value="whatsapp">WhatsApp</option>
          <option value="website_form">Форма сайта</option>
          <option value="phone">Телефон</option>
          <option value="telegram">Telegram</option>
          <option value="email">Email</option>
        </select>
        <input name="message" required placeholder="Что просит клиент" className="rounded-lg border px-3 py-2" />
        <button className="rounded-lg bg-brand px-4 py-2 font-medium text-white sm:col-span-2">
          Добавить заявку
        </button>
      </form>
      <div className="grid gap-3">
        {(enquiries ?? []).map((e) => (
          <section key={e.id} className="rounded-2xl border border-slate-200 bg-white p-5">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <p className="font-medium">
                {e.contact_name ?? "Без имени"}{" "}
                <span className="text-sm font-normal text-slate-500">
                  {e.contact_phone ?? ""} · {e.source} ·{" "}
                  {new Date(e.created_at).toLocaleString("lv-LV")}
                  {e.value_cents ? ` · ${eur(e.value_cents)}` : ""}
                </span>
              </p>
              <form action={setEnquiryStatus} className="flex gap-2">
                <input type="hidden" name="id" value={e.id} />
                <select name="status" defaultValue={e.status} className="rounded-lg border px-2 py-1 text-sm">
                  {STATUSES.map((s) => <option key={s} value={s}>{s}</option>)}
                </select>
                <button className="rounded-lg border px-3 py-1 text-sm font-medium">Сохранить</button>
              </form>
            </div>
            <p className="mt-2 text-slate-700">{e.message}</p>
          </section>
        ))}
        {!enquiries?.length && <p className="text-slate-500">Заявок пока нет.</p>}
      </div>
    </RoleShell>
  );
}
