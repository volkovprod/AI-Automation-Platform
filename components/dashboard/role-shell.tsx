import type { Profile } from "@/lib/auth/profile";

export function RoleShell({ title, profile, children }: {
  title: string;
  profile: Profile;
  children: React.ReactNode;
}) {
  return (
    <main className="mx-auto flex min-h-screen max-w-5xl flex-col gap-6 px-6 py-10">
      <header className="flex items-center justify-between">
        <h1 className="text-3xl font-bold">{title}</h1>
        <p className="text-sm text-slate-500">{profile.full_name ?? profile.email} · {profile.role}</p>
      </header>
      {children}
    </main>
  );
}
