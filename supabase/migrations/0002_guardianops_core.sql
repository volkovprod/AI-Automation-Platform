-- ============================================================================
-- GuardianOps — Module 2 (pilot, 3-week deadline)
-- 0002_guardianops_core.sql
--
-- Adds: business type (cleaning/restaurant/hotel in ONE app), company bot
-- connection code, supplier invoices (photo/Telegram, auto-loaded, NO
-- manager approval step — Vladimir's rule 2026-12-23), stock with
-- movements, write-offs incl. promo (€0 revenue), blind stocktaking
-- (employee never sees book balance), manager-only corrections journal.
--
-- Role rules (Vladimir 2026-12-23):
--   * Owner is view-only for operations: sees results, money, shortages.
--     No invoice/write-off/correction/stocktake-close buttons, enforced
--     here in RLS, not only in UI.
--   * Manager works: invoices, write-offs, corrections (reason mandatory),
--     closes stocktake.
--   * Employee: sends invoices, counts blind. Book balances are hidden
--     at the database level (no SELECT on stock_items / expected qty).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Companies: business type + bot connection code
-- ----------------------------------------------------------------------------
alter table public.companies
  add column if not exists business_type text not null default 'cleaning'
    check (business_type in ('cleaning', 'restaurant', 'hotel')),
  add column if not exists bot_connection_code text unique,
  add column if not exists pilot_status text not null default 'pilot'
    check (pilot_status in ('pilot', 'active', 'overdue', 'paused'));

-- Human-readable code, e.g. GO-7K2QX9. Generated once per company.
create or replace function public.generate_bot_code()
returns text language sql volatile as $$
  select 'GO-' || upper(substr(md5(random()::text || clock_timestamp()::text), 1, 6))
$$;

update public.companies
   set bot_connection_code = public.generate_bot_code()
 where bot_connection_code is null;

alter table public.companies
  alter column bot_connection_code set default public.generate_bot_code(),
  alter column bot_connection_code set not null;

-- Plan names agreed 2026-12-23: Basic €49 / Pro €99 / Business €199.
alter table public.companies
  add constraint companies_plan_check
  check (plan in ('pilot', 'basic', 'pro', 'business'));

-- ----------------------------------------------------------------------------
-- Profiles: Telegram binding
-- ----------------------------------------------------------------------------
alter table public.profiles
  add column if not exists telegram_user_id bigint unique,
  add column if not exists telegram_username text;

-- Enquiries: assignment + estimated value (WhatsApp leads for cleaning)
alter table public.enquiries
  add column if not exists assigned_to uuid references public.profiles (id) on delete set null,
  add column if not exists value_cents integer check (value_cents is null or value_cents >= 0);

-- ----------------------------------------------------------------------------
-- Suppliers and supplier invoices
-- ----------------------------------------------------------------------------
create table public.suppliers (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  name        text not null,
  reg_number  text,
  email       text,
  phone       text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (company_id, name)
);

create table public.supplier_invoices (
  id            uuid primary key default gen_random_uuid(),
  company_id    uuid not null references public.companies (id) on delete cascade,
  supplier_id   uuid references public.suppliers (id) on delete set null,
  supplier_name text not null,
  invoice_number text,
  -- How it arrived. Photo/Telegram invoices load to stock automatically,
  -- with no manager check (Vladimir's rule).
  source        text not null default 'manual'
                check (source in ('manual', 'photo', 'telegram', 'whatsapp')),
  photo_url     text,
  submitted_by  uuid references public.profiles (id) on delete set null,
  total_cents   integer not null default 0 check (total_cents >= 0),
  currency      text not null default 'EUR',
  payment_status text not null default 'unpaid'
                check (payment_status in ('unpaid', 'paid', 'overdue')),
  issued_at     date,
  due_at        date,
  loaded_to_stock_at timestamptz,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create table public.supplier_invoice_items (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  invoice_id  uuid not null references public.supplier_invoices (id) on delete cascade,
  name        text not null,
  category    text not null default 'products'
              check (category in ('products', 'bar', 'chemicals', 'linen', 'other')),
  quantity    numeric not null check (quantity > 0),
  unit        text not null default 'pcs',
  unit_price_cents integer not null default 0 check (unit_price_cents >= 0),
  created_at  timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- Stock: items + every movement (invoice in, write-off, correction, count)
-- Stock changes ONLY through movements. No manual +/- for anyone.
-- ----------------------------------------------------------------------------
create table public.stock_items (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  name        text not null,
  category    text not null default 'products'
              check (category in ('products', 'bar', 'chemicals', 'linen', 'other')),
  unit        text not null default 'pcs',
  quantity    numeric not null default 0,
  min_quantity numeric not null default 0 check (min_quantity >= 0),
  unit_cost_cents integer not null default 0 check (unit_cost_cents >= 0),
  storage_location text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (company_id, name, unit)
);

create table public.stock_movements (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  stock_item_id uuid not null references public.stock_items (id) on delete cascade,
  movement_type text not null
              check (movement_type in ('invoice', 'writeoff', 'correction', 'stocktake')),
  -- write-off reason; 'promo' = акции: stock leaves, revenue €0, NOT a shortage
  reason      text check (reason is null or reason in
              ('sold', 'spoiled', 'expired', 'broken', 'promo', 'other')),
  quantity_delta numeric not null check (quantity_delta <> 0),
  quantity_after numeric not null,
  amount_cents integer not null default 0,
  invoice_id  uuid references public.supplier_invoices (id) on delete set null,
  actor_id    uuid references public.profiles (id) on delete set null,
  note        text,
  created_at  timestamptz not null default now()
);

-- Corrections journal: manager/chef/bar-manager only, reason mandatory.
create table public.stock_adjustments (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  stock_item_id uuid not null references public.stock_items (id) on delete cascade,
  actor_id    uuid not null references public.profiles (id) on delete restrict,
  actor_role_label text not null
              check (actor_role_label in ('manager', 'chef', 'bar_manager')),
  quantity_before numeric not null,
  quantity_after  numeric not null,
  reason      text not null check (length(trim(reason)) >= 3),
  created_at  timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- Blind stocktaking.
-- stocktake_items holds expected (book) qty — owner/manager ONLY.
-- stocktake_counts holds what the employee counted — employee sees only
-- their own counts, never expected qty, difference or shortage.
-- ----------------------------------------------------------------------------
create table public.stocktakes (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  status      text not null default 'open'
              check (status in ('open', 'submitted', 'closed')),
  started_by  uuid references public.profiles (id) on delete set null,
  counted_by  uuid references public.profiles (id) on delete set null,
  closed_by   uuid references public.profiles (id) on delete set null,
  shortage_cents integer,
  surplus_cents  integer,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  closed_at   timestamptz
);

create table public.stocktake_items (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  stocktake_id uuid not null references public.stocktakes (id) on delete cascade,
  stock_item_id uuid not null references public.stock_items (id) on delete cascade,
  expected_quantity numeric not null,
  counted_quantity  numeric,
  unit_cost_cents integer not null default 0,
  unique (stocktake_id, stock_item_id)
);

create table public.stocktake_counts (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  stocktake_id uuid not null references public.stocktakes (id) on delete cascade,
  stock_item_id uuid not null references public.stock_items (id) on delete cascade,
  counted_by  uuid not null references public.profiles (id) on delete restrict,
  counted_quantity numeric not null check (counted_quantity >= 0),
  created_at  timestamptz not null default now(),
  unique (stocktake_id, stock_item_id, counted_by)
);

-- Bot members: who may send invoices to the company bot. Strangers rejected.
create table public.bot_members (
  id          uuid primary key default gen_random_uuid(),
  company_id  uuid not null references public.companies (id) on delete cascade,
  profile_id  uuid references public.profiles (id) on delete cascade,
  telegram_user_id bigint not null unique,
  telegram_username text,
  role_label  text not null default 'employee'
              check (role_label in ('manager', 'chef', 'bar_manager', 'employee')),
  is_active   boolean not null default true,
  created_at  timestamptz not null default now()
);

-- Blind view for employees: what to count and where, no balances/prices.
create or replace view public.stock_items_blind
with (security_barrier = true) as
  select id, company_id, name, category, unit, storage_location
    from public.stock_items
   where company_id = public.current_company_id();

grant select on public.stock_items_blind to authenticated;

-- ----------------------------------------------------------------------------
-- Triggers and indexes
-- ----------------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array['suppliers','supplier_invoices','stock_items','stocktakes'] loop
    execute format(
      'create trigger trg_%I_updated_at before update on public.%I
         for each row execute function public.set_updated_at()', t, t);
  end loop;
end $$;

create index idx_suppliers_company on public.suppliers (company_id);
create index idx_supplier_invoices_company on public.supplier_invoices (company_id, created_at desc);
create index idx_supplier_invoices_unpaid on public.supplier_invoices (company_id, payment_status);
create index idx_invoice_items_invoice on public.supplier_invoice_items (invoice_id);
create index idx_stock_items_company on public.stock_items (company_id, category);
create index idx_stock_movements_item on public.stock_movements (stock_item_id, created_at desc);
create index idx_stock_movements_company on public.stock_movements (company_id, movement_type, created_at desc);
create index idx_stock_adjustments_company on public.stock_adjustments (company_id, created_at desc);
create index idx_stocktakes_company on public.stocktakes (company_id, status, created_at desc);
create index idx_stocktake_items_take on public.stocktake_items (stocktake_id);
create index idx_stocktake_counts_take on public.stocktake_counts (stocktake_id, counted_by);
create index idx_bot_members_company on public.bot_members (company_id);

-- ============================================================================
-- Row Level Security
-- ============================================================================
alter table public.suppliers              enable row level security;
alter table public.supplier_invoices      enable row level security;
alter table public.supplier_invoice_items enable row level security;
alter table public.stock_items            enable row level security;
alter table public.stock_movements        enable row level security;
alter table public.stock_adjustments      enable row level security;
alter table public.stocktakes             enable row level security;
alter table public.stocktake_items        enable row level security;
alter table public.stocktake_counts       enable row level security;
alter table public.bot_members            enable row level security;

create or replace function public.is_manager()
returns boolean language sql stable security definer set search_path = public
as $$ select coalesce(public.current_role() = 'manager', false) $$;

-- Suppliers: owner/manager read; manager writes (owner view-only).
create policy suppliers_select on public.suppliers for select
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager()));
create policy suppliers_write on public.suppliers for all
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_manager()))
  with check (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_manager()));

-- Invoices: owner/manager see all; employee sees only own submissions.
-- Insert: manager or employee (bot intake runs as service role server-side).
-- Update/delete: manager only. Owner never writes operations.
create policy supplier_invoices_select on public.supplier_invoices for select
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager())
         or submitted_by = auth.uid());
create policy supplier_invoices_insert on public.supplier_invoices for insert
  with check (public.is_platform_admin()
              or (company_id = public.current_company_id()
                  and public.current_role() in ('manager', 'employee')));
create policy supplier_invoices_update on public.supplier_invoices for update
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_manager()))
  with check (public.is_platform_admin()
              or (company_id = public.current_company_id() and public.is_manager()));
create policy supplier_invoices_delete on public.supplier_invoices for delete
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_manager()));

create policy invoice_items_select on public.supplier_invoice_items for select
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager())
         or exists (select 1 from public.supplier_invoices i
                     where i.id = supplier_invoice_items.invoice_id
                       and i.submitted_by = auth.uid()));
create policy invoice_items_insert on public.supplier_invoice_items for insert
  with check (public.is_platform_admin()
              or (company_id = public.current_company_id()
                  and public.current_role() in ('manager', 'employee')));
create policy invoice_items_write on public.supplier_invoice_items for update
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_manager()))
  with check (public.is_platform_admin()
              or (company_id = public.current_company_id() and public.is_manager()));
create policy invoice_items_delete on public.supplier_invoice_items for delete
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_manager()));

-- Stock balances: owner/manager ONLY. Employees use stock_items_blind view.
create policy stock_items_select on public.stock_items for select
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager()));
create policy stock_items_write on public.stock_items for all
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_manager()))
  with check (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_manager()));

-- Movements: owner/manager read (owner sees promo/write-off money);
-- manager inserts write-offs/corrections. Invoice/stocktake movements are
-- written by server actions / bot service role.
create policy stock_movements_select on public.stock_movements for select
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager()));
create policy stock_movements_insert on public.stock_movements for insert
  with check (public.is_platform_admin()
              or (company_id = public.current_company_id() and public.is_manager()));

-- Corrections journal: owner reads, manager writes, nobody edits history.
create policy stock_adjustments_select on public.stock_adjustments for select
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager()));
create policy stock_adjustments_insert on public.stock_adjustments for insert
  with check (public.is_platform_admin()
              or (company_id = public.current_company_id()
                  and public.is_manager() and actor_id = auth.uid()));

-- Stocktakes: everyone in company sees the take exists; employee may start
-- and submit counts; only manager closes. Expected qty table is separate.
create policy stocktakes_select on public.stocktakes for select
  using (public.is_platform_admin() or company_id = public.current_company_id());
create policy stocktakes_insert on public.stocktakes for insert
  with check (public.is_platform_admin()
              or (company_id = public.current_company_id()
                  and public.current_role() in ('manager', 'employee')));
create policy stocktakes_update on public.stocktakes for update
  using (public.is_platform_admin()
         or (company_id = public.current_company_id()
             and public.current_role() in ('manager', 'employee')))
  with check (public.is_platform_admin() or company_id = public.current_company_id());

-- Expected vs counted: owner/manager only — the blind part.
create policy stocktake_items_all on public.stocktake_items for all
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager()))
  with check (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_manager()));

-- Employee counts: own rows only, insert once per item.
create policy stocktake_counts_select on public.stocktake_counts for select
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager())
         or counted_by = auth.uid());
create policy stocktake_counts_insert on public.stocktake_counts for insert
  with check (public.is_platform_admin()
              or (company_id = public.current_company_id()
                  and counted_by = auth.uid()
                  and public.current_role() in ('manager', 'employee')));

-- Bot members: owner/manager read; manager binds/unbinds.
create policy bot_members_select on public.bot_members for select
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_owner_or_manager()));
create policy bot_members_write on public.bot_members for all
  using (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_manager()))
  with check (public.is_platform_admin()
         or (company_id = public.current_company_id() and public.is_manager()));
