import { redirect } from "next/navigation";
import { getCurrentProfile, homePathForRole } from "@/lib/auth/profile";

/** Sends the signed-in user to the home screen of their role. */
export default async function DashboardPage() {
  const profile = await getCurrentProfile();
  if (!profile) redirect("/login");
  redirect(homePathForRole(profile.role));
}
