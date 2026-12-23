-- ============================================================================
-- AI Business Automation Platform — Module 1
-- 0001_init.sql: schema, roles, tenant isolation (RLS)
--
-- Rules from the blueprint:
--   * Every business table carries company_id — the tenant isolation key.
--   * RLS is enabled on EVERY table. A user of company A cannot read or
--     write company B data, even with a direct query.
--   * Roles: platform_admin (agency), owner, manager, employee.
--     Employees see only their own assigned jobs/tasks/reports.
--   * Financial figures are computed from orders/payments/expenses/
--     material_usage — never stored "by eye", never invented by AI.
--
-- Apply: Supabase Dashboard -> SQL Editor -> paste this file -> Run,
-- or with the Supabase CLI: supabase db push
-- ============================================================================

create extension if not exists pgcrypto;

-- ----------------------------------------------------------------------------
-- Helper: updated_at trigger
-- ----------------------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- ----------------------------------------------------------------------------
-- Companies and users
-- ----------------------------------------------------------------------------
create table public.companies (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,
  country     text not null default 'LV',
  timezone    text not null default 'Europe/Riga',
  plan        text not null default 'pilot',
  ai_monthly_limit_cents integer not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  -- null only for platform_admin (agency staff, not tied to one company)
  company_id  uuid references public.companies (id) on delete cascade,
  role        text not null check (role in ('platform_admin', 'owner', 'manager', 'employee')),
  full_name   text,
  email       text,
  phone       text,
  hourly_rate_cents integer check (hourly_rate_cents is null or hourly_rate_cents >= 0),
  is_active   boolean not null default true,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  check (role = 'platform_admin' or company_id is not null)
);

-- ----------------------------------------------------------------------------
-- Customers, locations, enquiries
-- ----------------------------------------------------------------------------
create table public.customers (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  name        text not null,
  email       text,
  phone       text,
  notes       text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.locations (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  customer_id uuid not null references public.customers (id) on delete cascade,
  name        text,
  address     text not null,
  city        text,
  access_notes text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.enquiries (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  customer_id uuid references public.customers (id) on delete set null,
  source      text not null default 'website_form',
  contact_name text,
  contact_email text,
  contact_phone text,
  message     text,
  status      text not null default 'new'
              check (status in ('new', 'classified', 'replied', 'converted', 'lost')),
  ai_classification text,
  ai_reply_draft text,
  first_response_at timestamptz,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- Orders, jobs, assignments, checklists, reports (cleaning module)
-- ----------------------------------------------------------------------------
create table public.orders (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  customer_id uuid not null references public.customers (id) on delete restrict,
  location_id uuid references public.locations (id) on delete set null,
  enquiry_id  uuid references public.enquiries (id) on delete set null,
  title       text not null,
  status      text not null default 'draft'
              check (status in ('draft', 'confirmed', 'in_progress', 'done', 'cancelled')),
  price_cents integer not null check (price_cents >= 0),
  currency    text not null default 'EUR',
  scheduled_at timestamptz,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.jobs (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  order_id    uuid not null references public.orders (id) on delete cascade,
  location_id uuid references public.locations (id) on delete set null,
  starts_at   timestamptz not null,
  ends_at     timestamptz,
  status      text not null default 'scheduled'
              check (status in ('scheduled', 'in_progress', 'done', 'cancelled', 'problem')),
  instructions text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  check (ends_at is null or ends_at > starts_at)
);

create table public.job_assignments (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  job_id      uuid not null references public.jobs (id) on delete cascade,
  employee_id uuid not null references public.profiles (id) on delete cascade,
  created_at  timestamptz not null default now(),
  unique (job_id, employee_id)
);

create table public.checklists (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  job_id      uuid references public.jobs (id) on delete cascade,
  name        text not null,
  is_template boolean not null default false,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.checklist_items (
  id           uuid primary key default gen_random_uuid(),
  company_id   uuid not null references public.companies (id) on delete cascade,
  checklist_id uuid not null references public.checklists (id) on delete cascade,
  label        text not null,
  sort_order   integer not null default 0,
  is_done      boolean not null default false,
  done_by      uuid references public.profiles (id) on delete set null,
  done_at      timestamptz,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

create table public.job_reports (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  job_id      uuid not null references public.jobs (id) on delete cascade,
  employee_id uuid not null references public.profiles (id) on delete restrict,
  report_text text,
  problem_text text,
  photo_urls  text[] not null default '{}',
  worked_minutes integer check (worked_minutes is null or worked_minutes >= 0),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- Materials (usage on a job only — inventory is NOT the main product)
-- ----------------------------------------------------------------------------
create table public.materials (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  name        text not null,
  unit        text not null default 'pcs',
  unit_cost_cents integer not null default 0 check (unit_cost_cents >= 0),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.material_usage (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  job_id      uuid not null references public.jobs (id) on delete cascade,
  material_id uuid not null references public.materials (id) on delete restrict,
  quantity    numeric not null check (quantity > 0),
  created_at  timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- Money: expenses and payments (source data for all finance calculations)
-- ----------------------------------------------------------------------------
create table public.expenses (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  category    text not null,
  description text,
  amount_cents integer not null check (amount_cents >= 0),
  currency    text not null default 'EUR',
  spent_at    date not null default current_date,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.payments (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  order_id    uuid references public.orders (id) on delete set null,
  customer_id uuid references public.customers (id) on delete set null,
  amount_cents integer not null check (amount_cents >= 0),
  currency    text not null default 'EUR',
  paid_at     date not null default current_date,
  method      text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- Tasks, automations, AI recommendations
-- ----------------------------------------------------------------------------
create table public.tasks (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  title       text not null,
  description text,
  status      text not null default 'open'
              check (status in ('open', 'in_progress', 'done', 'cancelled')),
  assignee_id uuid references public.profiles (id) on delete set null,
  due_at      timestamptz,
  source      text not null default 'manual' check (source in ('manual', 'automation', 'ai')),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.automations (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  name        text not null,
  trigger_event text not null,
  action_type text not null,
  config      jsonb not null default '{}'::jsonb,
  requires_human_approval boolean not null default true,
  is_enabled  boolean not null default false,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.automation_runs (
  id            uuid primary key default gen_random_uuid(),
  company_id    uuid not null references public.companies (id) on delete cascade,
  automation_id uuid not null references public.automations (id) on delete cascade,
  status        text not null default 'pending_approval'
                check (status in ('pending_approval', 'approved', 'rejected', 'done', 'failed')),
  payload       jsonb not null default '{}'::jsonb,
  approved_by   uuid references public.profiles (id) on delete set null,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create table public.ai_recommendations (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  title       text not null,
  body        text not null,
  -- The figures the conclusion is based on; AI must cite its data.
  supporting_data jsonb not null default '{}'::jsonb,
  status      text not null default 'proposed'
              check (status in ('proposed', 'accepted', 'rejected', 'done')),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- Audit log and integrations
-- ----------------------------------------------------------------------------
create table public.audit_log (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid references public.companies (id) on delete cascade,
  actor_id    uuid references public.profiles (id) on delete set null,
  action      text not null,
  entity_type text,
  entity_id   uuid,
  details     jsonb not null default '{}'::jsonb,
  created_at  timestamptz not null default now()
);

create table public.integrations (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  provider    text not null, -- email, google_calendar, google_sheets, website_form, crm, n8n
  status      text not null default 'disconnected'
              check (status in ('disconnected', 'connected', 'error')),
  -- Non-secret settings only. Secrets live in server env vars / vault.
  config      jsonb not null default '{}'::jsonb,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (company_id, provider)
);

-- ----------------------------------------------------------------------------
-- updated_at triggers
-- ----------------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array[
    'companies','profiles','customers','locations','enquiries','orders','jobs',
    'checklists','checklist_items','job_reports','materials','expenses',
    'payments','tasks','automations','automation_runs','ai_recommendations',
    'integrations'
  ] loop
    execute format(
      'create trigger trg_%I_updated_at before update on public.%I
         for each row execute function public.set_updated_at()', t, t);
  end loop;
end $$;

-- ----------------------------------------------------------------------------
-- Indexes
-- ----------------------------------------------------------------------------
create index idx_profiles_company on public.profiles (company_id);
create index idx_customers_company on public.customers (company_id);
create index idx_locations_company on public.locations (company_id);
create index idx_locations_customer on public.locations (customer_id);
create index idx_enquiries_company_status on public.enquiries (company_id, status, created_at desc);
create index idx_orders_company_status on public.orders (company_id, status, scheduled_at);
create index idx_orders_customer on public.orders (customer_id);
create index idx_jobs_company_starts on public.jobs (company_id, starts_at);
create index idx_jobs_order on public.jobs (order_id);
create index idx_job_assignments_employee on public.job_assignments (employee_id);
create index idx_job_assignments_job on public.job_assignments (job_id);
create index idx_checklists_job on public.checklists (job_id);
create index idx_checklist_items_checklist on public.checklist_items (checklist_id, sort_order);
create index idx_job_reports_job on public.job_reports (job_id);
create index idx_material_usage_job on public.material_usage (job_id);
create index idx_expenses_company_date on public.expenses (company_id, spent_at);
create index idx_payments_company_date on public.payments (company_id, paid_at);
create index idx_tasks_company_status on public.tasks (company_id, status, due_at);
create index idx_tasks_assignee on public.tasks (assignee_id);
create index idx_automation_runs_company_status on public.automation_runs (company_id, status);
create index idx_ai_recommendations_company_status on public.ai_recommendations (company_id, status);
create index idx_audit_log_company_date on public.audit_log (company_id, created_at desc);
create index idx_integrations_company on public.integrations (company_id);

-- ============================================================================
-- Row Level Security
-- ============================================================================
alter table public.companies        enable row level security;
alter table public.profiles         enable row level security;
alter table public.customers        enable row level security;
alter table public.locations        enable row level security;
alter table public.enquiries        enable row level security;
alter table public.orders           enable row level security;
alter table public.jobs             enable row level security;
alter table public.job_assignments  enable row level security;
alter table public.checklists       enable row level security;
alter table public.checklist_items  enable row level security;
alter table public.job_reports      enable row level security;
alter table public.materials        enable row level security;
alter table public.material_usage   enable row level security;
alter table public.expenses         enable row level security;
alter table public.payments         enable row level security;
alter table public.tasks            enable row level security;
alter table public.automations      enable row level security;
alter table public.automation_runs  enable row level security;
alter table public.ai_recommendations enable row level security;
alter table public.audit_log        enable row level security;
alter table public.integrations     enable row level security;

-- Identity helpers. SECURITY DEFINER so policies can read profiles
-- without recursing into profiles' own RLS.
create or replace function public.current_company_id()
returns uuid
language sql stable security definer set search_path = public
as $$ select company_id from public.profiles where id = auth.uid() $$;

create or replace function public.current_role()
returns text
language sql stable security definer set search_path = public
as $$ select role from public.profiles where id = auth.uid() $$;

create or replace function public.is_platform_admin()
returns boolean
language sql stable security definer set search_path = public
as $$ select coalesce(public.current_role() = 'platform_admin', false) $$;

create or replace function public.is_owner_or_manager()
returns boolean
language sql stable security definer set search_path = public
as $$ select coalesce(public.current_role() in ('owner', 'manager'), false) $$;

-- Companies: members read their own company; only owner/admin change it.
create policy companies_select on public.companies for select
  using (public.is_platform_admin() or id = public.current_company_id());
create policy companies_write on public.companies for all
  using (public.is_platform_admin()
         or (id = public.current_company_id() and public.current_role() = 'owner'))
  with check (public.is_platform_admin()
         or (id = public.current_company_id() and public.current_role() = 'owner'));

-- Profiles: see yourself and your company colleagues; owner/manager manage
-- company profiles; nobody can move a profile to another company.
create policy profiles_select on public.profiles for select
  using (public.is_platform_admin()
         or id = auth.uid()
         or company_id = public.current_company_id());
create policy profiles_insert on public.profiles for insert
  with check (public.is_platform_admin()
              or (company_id = public.current_company_id() and public.is_owner_or_manager()));
create policy profiles_update on public.profiles for update
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager()))
  with check (public.is_platform_admin()
              or (company_id = public.current_company_id() and public.is_owner_or_manager()));
create policy profiles_delete on public.profiles for delete
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.current_role() = 'owner'));

-- Standard business tables: owner/manager full access inside their company.
-- Employees get NO access here (enquiries, money, automations, AI, audit...).
do $$
declare t text;
begin
  foreach t in array array[
    'enquiries','orders','materials','material_usage','expenses','payments',
    'automations','automation_runs','ai_recommendations','integrations'
  ] loop
    execute format(
      'create policy %I_tenant_all on public.%I for all
         using (public.is_platform_admin()
                or (company_id = public.current_company_id() and public.is_owner_or_manager()))
         with check (public.is_platform_admin()
                or (company_id = public.current_company_id() and public.is_owner_or_manager()))',
      t, t);
  end loop;
end $$;

-- Customers and locations: employees may READ (they need the address),
-- only owner/manager write.
create policy customers_select on public.customers for select
  using (public.is_platform_admin() or company_id = public.current_company_id());
create policy customers_write on public.customers for all
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager()))
  with check (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager()));

create policy locations_select on public.locations for select
  using (public.is_platform_admin() or company_id = public.current_company_id());
create policy locations_write on public.locations for all
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager()))
  with check (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager()));

-- Jobs: owner/manager everything; employee only jobs assigned to them,
-- and may update status of those jobs.
create policy jobs_select on public.jobs for select
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager())
         or exists (select 1 from public.job_assignments ja
                    where ja.job_id = jobs.id and ja.employee_id = auth.uid()));
create policy jobs_insert on public.jobs for insert
  with check (public.is_platform_admin()
              or (company_id = public.current_company_id() and public.is_owner_or_manager()));
create policy jobs_update on public.jobs for update
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager())
         or exists (select 1 from public.job_assignments ja
                    where ja.job_id = jobs.id and ja.employee_id = auth.uid()))
  with check (public.is_platform_admin()
              or company_id = public.current_company_id());
create policy jobs_delete on public.jobs for delete
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager()));

-- Assignments: owner/manager manage; employee reads own assignments.
create policy job_assignments_select on public.job_assignments for select
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager())
         or employee_id = auth.uid());
create policy job_assignments_write on public.job_assignments for all
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager()))
  with check (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager()));

-- Checklists: owner/manager everything; assigned employee reads the
-- checklist of their job and ticks items.
create policy checklists_select on public.checklists for select
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager())
         or exists (select 1 from public.job_assignments ja
                    where ja.job_id = checklists.job_id and ja.employee_id = auth.uid()));
create policy checklists_write on public.checklists for all
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager()))
  with check (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager()));

create policy checklist_items_select on public.checklist_items for select
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager())
         or exists (select 1 from public.checklists c
                    join public.job_assignments ja on ja.job_id = c.job_id
                    where c.id = checklist_items.checklist_id
                      and ja.employee_id = auth.uid()));
create policy checklist_items_insert on public.checklist_items for insert
  with check (public.is_platform_admin()
              or (company_id = public.current_company_id() and public.is_owner_or_manager()));
create policy checklist_items_update on public.checklist_items for update
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager())
         or exists (select 1 from public.checklists c
                    join public.job_assignments ja on ja.job_id = c.job_id
                    where c.id = checklist_items.checklist_id
                      and ja.employee_id = auth.uid()))
  with check (public.is_platform_admin()
              or company_id = public.current_company_id());
create policy checklist_items_delete on public.checklist_items for delete
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager()));

-- Job reports: employee creates/reads own reports for assigned jobs;
-- owner/manager read and manage all company reports.
create policy job_reports_select on public.job_reports for select
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager())
         or employee_id = auth.uid());
create policy job_reports_insert on public.job_reports for insert
  with check (public.is_platform_admin()
              or (company_id = public.current_company_id() and public.is_owner_or_manager())
              or (employee_id = auth.uid()
                  and company_id = public.current_company_id()
                  and exists (select 1 from public.job_assignments ja
                              where ja.job_id = job_reports.job_id
                                and ja.employee_id = auth.uid())));
create policy job_reports_update on public.job_reports for update
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager())
         or employee_id = auth.uid())
  with check (public.is_platform_admin()
              or company_id = public.current_company_id());
create policy job_reports_delete on public.job_reports for delete
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager()));

-- Tasks: owner/manager everything; employee reads/updates tasks assigned
-- to them.
create policy tasks_select on public.tasks for select
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager())
         or assignee_id = auth.uid());
create policy tasks_insert on public.tasks for insert
  with check (public.is_platform_admin()
              or (company_id = public.current_company_id() and public.is_owner_or_manager()));
create policy tasks_update on public.tasks for update
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager())
         or assignee_id = auth.uid())
  with check (public.is_platform_admin()
              or company_id = public.current_company_id());
create policy tasks_delete on public.tasks for delete
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager()));

-- Audit log: append-only for the company, readable by owner/admin.
-- No update/delete policies: rows cannot be changed through the API.
create policy audit_log_select on public.audit_log for select
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.current_role() = 'owner'));
create policy audit_log_insert on public.audit_log for insert
  with check (public.is_platform_admin()
              or (company_id = public.current_company_id() and actor_id = auth.uid()));

-- ============================================================================
-- First user setup (run manually after creating the auth user):
--
--   insert into public.companies (name) values ('Demo Cleaning SIA')
--   returning id;  -- copy the id
--
--   insert into public.profiles (id, company_id, role, full_name, email)
--   values ('<auth user uuid>', '<company uuid>', 'owner', 'Owner Name', 'owner@example.com');
-- ============================================================================
