import { redirect } from "next/navigation";
import { getCurrentProfile, homePathForRole, type Profile, type Role } from "./profile";

/**
 * Server-side route guard: signed-out users go to /login, users with the
 * wrong role go to their own home screen. Database RLS is the real
 * security boundary; this guard is for UX.
 */
export async function requireRole(allowed: Role[]): Promise<Profile> {
  const profile = await getCurrentProfile();
  if (!profile) redirect("/login");
  if (!allowed.includes(profile.role) && profile.role !== "platform_admin") {
    redirect(homePathForRole(profile.role));
  }
  return profile;
}
