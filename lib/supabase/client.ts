import { createBrowserClient } from "@supabase/ssr";
import { requireSupabaseConfig } from "./config";

/** Browser Supabase client. RLS in the database enforces tenant isolation. */
export function createClient() {
  const { url, anonKey } = requireSupabaseConfig();
  return createBrowserClient(url, anonKey);
}
