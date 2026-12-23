import Link from "next/link";

export default function HomePage() {
  return (
    <main className="mx-auto flex min-h-screen max-w-3xl flex-col items-start justify-center gap-6 px-6">
      <p className="text-sm font-semibold uppercase tracking-wide text-brand">Module 1</p>
      <h1 className="text-4xl font-bold">AI Business Automation Platform</h1>
      <p className="text-lg text-slate-600">
        Owner dashboard, AI Business Guardian, manager workspace and employee
        mobile app for service companies. First industry: cleaning companies in Latvia.
      </p>
      <Link href="/login" className="rounded-lg bg-brand px-5 py-3 font-medium text-white hover:bg-brand-dark">
        Sign in
      </Link>
    </main>
  );
}
