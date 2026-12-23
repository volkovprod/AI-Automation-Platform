import { createClient } from "@/lib/supabase/server";

/** Money is stored in cents everywhere; format only at the edge. */
export function eur(cents: number): string {
  return new Intl.NumberFormat("lv-LV", {
    style: "currency",
    currency: "EUR",
  }).format(cents / 100);
}

export interface DashboardData {
  businessType: string;
  botCode: string | null;
  revenueCents: number;
  expensesCents: number;
  profitCents: number;
  newEnquiries: number;
  missedEnquiries: number;
  unpaidInvoices: number;
  unpaidInvoicesCents: number;
  lowStock: { name: string; quantity: number; unit: string }[];
  lastShortageCents: number | null;
  promoWriteoffCents: number;
  writeoffCents: number;
}

/**
 * Owner dashboard figures, computed ONLY from real rows (payments, expenses,
 * enquiries, invoices, stock, stocktakes, movements). Nothing invented.
 * RLS scopes every query to the signed-in user's company.
 */
export async function getDashboardData(companyId: string): Promise<DashboardData> {
  const supabase = await createClient();
  const since = new Date(Date.now() - 30 * 24 * 3600 * 1000)
    .toISOString()
    .slice(0, 10);
  const dayAgo = new Date(Date.now() - 24 * 3600 * 1000).toISOString();

  const [company, payments, expenses, enquiries, invoices, stock, takes, movements] =
    await Promise.all([
      supabase.from("companies").select("business_type, bot_connection_code").eq("id", companyId).single(),
      supabase.from("payments").select("amount_cents").gte("paid_at", since),
      supabase.from("expenses").select("amount_cents").gte("spent_at", since),
      supabase.from("enquiries").select("status, first_response_at, created_at"),
      supabase.from("supplier_invoices").select("total_cents, payment_status"),
      supabase.from("stock_items").select("name, quantity, min_quantity, unit"),
      supabase.from("stocktakes").select("shortage_cents, closed_at").eq("status", "closed")
        .order("closed_at", { ascending: false }).limit(1),
      supabase.from("stock_movements").select("reason, amount_cents")
        .eq("movement_type", "writeoff").gte("created_at", since),
    ]);

  const sum = (rows: { amount_cents: number }[] | null) =>
    (rows ?? []).reduce((a, r) => a + r.amount_cents, 0);
  const revenueCents = sum(payments.data);
  const expensesCents = sum(expenses.data);
  const enq = enquiries.data ?? [];
  const inv = (invoices.data ?? []).filter((i) => i.payment_status !== "paid");
  const mv = movements.data ?? [];

  return {
    businessType: company.data?.business_type ?? "cleaning",
    botCode: company.data?.bot_connection_code ?? null,
    revenueCents,
    expensesCents,
    profitCents: revenueCents - expensesCents,
    newEnquiries: enq.filter((e) => e.status === "new").length,
    missedEnquiries: enq.filter(
      (e) => e.status === "new" && !e.first_response_at && e.created_at < dayAgo
    ).length,
    unpaidInvoices: inv.length,
    unpaidInvoicesCents: inv.reduce((a, i) => a + i.total_cents, 0),
    lowStock: (stock.data ?? [])
      .filter((s) => Number(s.quantity) <= Number(s.min_quantity))
      .map((s) => ({ name: s.name, quantity: Number(s.quantity), unit: s.unit })),
    lastShortageCents: takes.data?.[0]?.shortage_cents ?? null,
    promoWriteoffCents: mv.filter((m) => m.reason === "promo")
      .reduce((a, m) => a + m.amount_cents, 0),
    writeoffCents: mv.reduce((a, m) => a + m.amount_cents, 0),
  };
}
