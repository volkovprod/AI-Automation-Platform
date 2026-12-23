import { createClient } from "@/lib/supabase/server";
import { isSupabaseConfigured } from "@/lib/supabase/config";

export type Role = "platform_admin" | "owner" | "manager" | "employee";

export interface Profile {
  id: string;
  company_id: string | null;
  role: Role;
  full_name: string | null;
  email: string | null;
  phone: string | null;
}

/** Current user's profile from the profiles table, or null when signed out. */
export async function getCurrentProfile(): Promise<Profile | null> {
  if (!isSupabaseConfigured()) return null;
  const supabase = await createClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) return null;
  const { data } = await supabase
    .from("profiles")
    .select("id, company_id, role, full_name, email, phone")
    .eq("id", user.id)
    .single();
  return (data as Profile | null) ?? null;
}

export function homePathForRole(role: Role): string {
  switch (role) {
    case "owner":
    case "platform_admin":
      return "/dashboard";
    case "manager":
      return "/manager";
    case "employee":
      return "/today";
  }
}
