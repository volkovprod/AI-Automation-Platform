"use server";

import { revalidatePath } from "next/cache";
import { z } from "zod";
import { createClient } from "@/lib/supabase/server";
import { getCurrentProfile } from "@/lib/auth/profile";

/**
 * Server actions for Module 2 screens. Every action re-checks the profile
 * server-side; RLS in Postgres is the final boundary (owner is view-only
 * for operations, employees never see book balances).
 */

async function requireCompany() {
  const profile = await getCurrentProfile();
  if (!profile?.company_id) throw new Error("No company profile");
  return profile;
}

const customerSchema = z.object({
  name: z.string().trim().min(1).max(200),
  email: z.string().trim().email().optional().or(z.literal("")),
  phone: z.string().trim().max(40).optional().or(z.literal("")),
  notes: z.string().trim().max(1000).optional().or(z.literal("")),
});

export async function createCustomer(formData: FormData) {
  const profile = await requireCompany();
  const parsed = customerSchema.parse(Object.fromEntries(formData));
  const supabase = await createClient();
  const { error } = await supabase.from("customers").insert({
    company_id: profile.company_id,
    name: parsed.name,
    email: parsed.email || null,
    phone: parsed.phone || null,
    notes: parsed.notes || null,
  });
  if (error) throw new Error(error.message);
  revalidatePath("/customers");
}

const enquiryStatusSchema = z.object({
  id: z.string().uuid(),
  status: z.enum(["new", "classified", "replied", "converted", "lost"]),
});

export async function setEnquiryStatus(formData: FormData) {
  await requireCompany();
  const parsed = enquiryStatusSchema.parse(Object.fromEntries(formData));
  const supabase = await createClient();
  const patch: Record<string, unknown> = { status: parsed.status };
  if (parsed.status === "replied") patch.first_response_at = new Date().toISOString();
  const { error } = await supabase.from("enquiries").update(patch).eq("id", parsed.id);
  if (error) throw new Error(error.message);
  revalidatePath("/enquiries");
  revalidatePath("/dashboard");
}

const enquirySchema = z.object({
  contact_name: z.string().trim().max(200).optional().or(z.literal("")),
  contact_phone: z.string().trim().max(40).optional().or(z.literal("")),
  message: z.string().trim().min(1).max(2000),
  source: z.enum(["website_form", "whatsapp", "telegram", "phone", "email", "manual"]),
});

export async function createEnquiry(formData: FormData) {
  const profile = await requireCompany();
  const parsed = enquirySchema.parse(Object.fromEntries(formData));
  const supabase = await createClient();
  const { error } = await supabase.from("enquiries").insert({
    company_id: profile.company_id,
    contact_name: parsed.contact_name || null,
    contact_phone: parsed.contact_phone || null,
    message: parsed.message,
    source: parsed.source,
  });
  if (error) throw new Error(error.message);
  revalidatePath("/enquiries");
}
