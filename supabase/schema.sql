-- ============================================================================
-- Hisabill POS - Multi-Tenant Supabase PostgreSQL Schema, RLS & Atomic RPCs
-- Run this entire script once in Supabase Dashboard -> SQL Editor -> Run.
-- ============================================================================

create extension if not exists pgcrypto;

-- ----------------------------------------------------------------------------
-- 1. Shared updated_at trigger function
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
-- 2. Tables (All tenant data scoped by shop_id)
-- ----------------------------------------------------------------------------

-- Shops (1 row per business)
create table if not exists public.shops (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  address_line1 text not null default '',
  address_line2 text not null default '',
  phone_number text not null default '',
  upi_id text not null default '',
  footer_text text not null default 'Thank you, Visit again!',
  trn text not null default '',
  currency_code text not null default 'INR',
  tax_name text not null default 'Tax',
  vat_enabled boolean not null default false,
  vat_rate numeric(6,2) not null default 0,
  low_stock_threshold integer not null default 5,
  custom_categories jsonb not null default '[]'::jsonb,
  next_order_number integer not null default 1001,
  next_purchase_number integer not null default 1001,
  plan_status text not null default 'trial' check (plan_status in ('trial', 'active', 'paused')),
  trial_ends_at timestamptz not null default (now() + interval '14 days'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists trg_shops_updated_at on public.shops;
create trigger trg_shops_updated_at
before update on public.shops
for each row execute function public.set_updated_at();

-- Shop Members (links auth.users to shops with roles)
create table if not exists public.shop_members (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  display_name text not null default '',
  role text not null default 'owner' check (role in ('owner', 'cashier')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (shop_id, user_id)
);

-- Products
create table if not exists public.products (
  id text primary key,
  shop_id uuid not null references public.shops(id) on delete cascade,
  name text not null,
  barcode text not null default '',
  price numeric(12,3) not null default 0,
  stock integer not null default 0,
  purchase_price numeric(12,3),
  low_stock_threshold integer,
  category text,
  unit text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

drop trigger if exists trg_products_updated_at on public.products;
create trigger trg_products_updated_at
before update on public.products
for each row execute function public.set_updated_at();

-- Customers
create table if not exists public.customers (
  id text primary key,
  shop_id uuid not null references public.shops(id) on delete cascade,
  name text not null,
  phone text not null default '',
  balance numeric(12,3) not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

drop trigger if exists trg_customers_updated_at on public.customers;
create trigger trg_customers_updated_at
before update on public.customers
for each row execute function public.set_updated_at();

-- Sale Orders
create table if not exists public.sale_orders (
  id text primary key,
  shop_id uuid not null references public.shops(id) on delete cascade,
  order_number integer not null,
  total_amount numeric(12,3) not null,
  payment_method text not null,
  status text not null default 'completed' check (status in ('completed', 'cancelled')),
  subtotal numeric(12,3),
  vat_amount numeric(12,3),
  vat_rate numeric(6,2),
  tax_name text,
  customer_id text references public.customers(id) on delete set null,
  customer_name text,
  paid_amount numeric(12,3),
  credit_amount numeric(12,3),
  created_by uuid references auth.users(id) on delete set null,
  created_by_name text,
  device_platform text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists trg_sale_orders_updated_at on public.sale_orders;
create trigger trg_sale_orders_updated_at
before update on public.sale_orders
for each row execute function public.set_updated_at();

-- Sale Order Items
create table if not exists public.sale_order_items (
  id uuid primary key default gen_random_uuid(),
  order_id text not null references public.sale_orders(id) on delete cascade,
  shop_id uuid not null references public.shops(id) on delete cascade,
  product_id text not null,
  product_name text not null,
  barcode text not null default '',
  unit_price numeric(12,3) not null,
  quantity integer not null,
  total numeric(12,3) not null
);

-- Credit Payments Ledger
create table if not exists public.credit_payments (
  id text primary key,
  shop_id uuid not null references public.shops(id) on delete cascade,
  customer_id text not null references public.customers(id) on delete cascade,
  customer_name text not null,
  amount numeric(12,3) not null,
  type text not null check (type in ('credit_sale', 'payment_collected', 'credit_reversed')),
  payment_method text not null,
  order_number integer,
  note text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists trg_credit_payments_updated_at on public.credit_payments;
create trigger trg_credit_payments_updated_at
before update on public.credit_payments
for each row execute function public.set_updated_at();

-- Suppliers
create table if not exists public.suppliers (
  id text primary key,
  shop_id uuid not null references public.shops(id) on delete cascade,
  name text not null,
  phone text not null default '',
  balance numeric(12,3) not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

drop trigger if exists trg_suppliers_updated_at on public.suppliers;
create trigger trg_suppliers_updated_at
before update on public.suppliers
for each row execute function public.set_updated_at();

-- Purchase Orders
create table if not exists public.purchase_orders (
  id text primary key,
  shop_id uuid not null references public.shops(id) on delete cascade,
  purchase_number integer not null,
  total_amount numeric(12,3) not null,
  payment_method text not null,
  status text not null default 'completed' check (status in ('completed', 'cancelled')),
  supplier_id text references public.suppliers(id) on delete set null,
  supplier_name text,
  paid_amount numeric(12,3),
  credit_amount numeric(12,3),
  invoice_number text,
  note text,
  created_by uuid references auth.users(id) on delete set null,
  created_by_name text,
  device_platform text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists trg_purchase_orders_updated_at on public.purchase_orders;
create trigger trg_purchase_orders_updated_at
before update on public.purchase_orders
for each row execute function public.set_updated_at();

-- Purchase Order Items
create table if not exists public.purchase_order_items (
  id uuid primary key default gen_random_uuid(),
  purchase_id text not null references public.purchase_orders(id) on delete cascade,
  shop_id uuid not null references public.shops(id) on delete cascade,
  product_id text not null,
  product_name text not null,
  barcode text not null default '',
  unit_cost numeric(12,3) not null,
  selling_price numeric(12,3) not null,
  quantity integer not null,
  total numeric(12,3) not null
);

-- Supplier Payments Ledger
create table if not exists public.supplier_payments (
  id text primary key,
  shop_id uuid not null references public.shops(id) on delete cascade,
  supplier_id text not null references public.suppliers(id) on delete cascade,
  supplier_name text not null,
  amount numeric(12,3) not null,
  type text not null check (type in ('credit_purchase', 'payment_made', 'credit_reversed')),
  payment_method text not null,
  purchase_number integer,
  note text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists trg_supplier_payments_updated_at on public.supplier_payments;
create trigger trg_supplier_payments_updated_at
before update on public.supplier_payments
for each row execute function public.set_updated_at();

-- ----------------------------------------------------------------------------
-- 3. Performance Indexes (for 100+ shops & 1,000+ customers/products per shop)
-- ----------------------------------------------------------------------------
create index if not exists idx_shop_members_user on public.shop_members(user_id) where is_active = true;
create index if not exists idx_products_shop_updated on public.products(shop_id, updated_at);
create index if not exists idx_products_shop_barcode on public.products(shop_id, barcode) where deleted_at is null and barcode <> '';
create index if not exists idx_customers_shop_updated on public.customers(shop_id, updated_at);
create index if not exists idx_customers_shop_name on public.customers(shop_id, name) where deleted_at is null;
create index if not exists idx_sale_orders_shop_created on public.sale_orders(shop_id, created_at desc);
create index if not exists idx_sale_orders_shop_updated on public.sale_orders(shop_id, updated_at);
create index if not exists idx_sale_order_items_order on public.sale_order_items(order_id);
create index if not exists idx_credit_payments_shop_customer on public.credit_payments(shop_id, customer_id, created_at desc);
create index if not exists idx_suppliers_shop_updated on public.suppliers(shop_id, updated_at);
create index if not exists idx_suppliers_shop_name on public.suppliers(shop_id, name) where deleted_at is null;
create index if not exists idx_purchase_orders_shop_created on public.purchase_orders(shop_id, created_at desc);
create index if not exists idx_purchase_orders_shop_updated on public.purchase_orders(shop_id, updated_at);
create index if not exists idx_purchase_order_items_purchase on public.purchase_order_items(purchase_id);
create index if not exists idx_supplier_payments_shop_supplier on public.supplier_payments(shop_id, supplier_id, created_at desc);

-- ----------------------------------------------------------------------------
-- 4. Row-Level Security (Strict Shop Isolation)
-- ----------------------------------------------------------------------------
create or replace function public.is_shop_member(p_shop_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.shop_members sm
    where sm.shop_id = p_shop_id
      and sm.user_id = auth.uid()
      and sm.is_active = true
  );
$$;

alter table public.shops enable row level security;
alter table public.shop_members enable row level security;
alter table public.products enable row level security;
alter table public.customers enable row level security;
alter table public.sale_orders enable row level security;
alter table public.sale_order_items enable row level security;
alter table public.credit_payments enable row level security;
alter table public.suppliers enable row level security;
alter table public.purchase_orders enable row level security;
alter table public.purchase_order_items enable row level security;
alter table public.supplier_payments enable row level security;

-- Shops policies
drop policy if exists "shops_select_member" on public.shops;
create policy "shops_select_member" on public.shops
  for select using (public.is_shop_member(id));

drop policy if exists "shops_update_member" on public.shops;
create policy "shops_update_member" on public.shops
  for update using (public.is_shop_member(id))
  with check (public.is_shop_member(id));

-- Shop members policies
drop policy if exists "shop_members_select_self_or_shop" on public.shop_members;
create policy "shop_members_select_self_or_shop" on public.shop_members
  for select using (user_id = auth.uid() or public.is_shop_member(shop_id));

-- Products policies
drop policy if exists "products_all_member" on public.products;
create policy "products_all_member" on public.products
  for all using (public.is_shop_member(shop_id))
  with check (public.is_shop_member(shop_id));

-- Customers policies
drop policy if exists "customers_all_member" on public.customers;
create policy "customers_all_member" on public.customers
  for all using (public.is_shop_member(shop_id))
  with check (public.is_shop_member(shop_id));

-- Sale orders policies
drop policy if exists "sale_orders_all_member" on public.sale_orders;
create policy "sale_orders_all_member" on public.sale_orders
  for all using (public.is_shop_member(shop_id))
  with check (public.is_shop_member(shop_id));

-- Sale order items policies
drop policy if exists "sale_order_items_all_member" on public.sale_order_items;
create policy "sale_order_items_all_member" on public.sale_order_items
  for all using (public.is_shop_member(shop_id))
  with check (public.is_shop_member(shop_id));

-- Credit payments policies
drop policy if exists "credit_payments_all_member" on public.credit_payments;
create policy "credit_payments_all_member" on public.credit_payments
  for all using (public.is_shop_member(shop_id))
  with check (public.is_shop_member(shop_id));

-- Suppliers policies
drop policy if exists "suppliers_all_member" on public.suppliers;
create policy "suppliers_all_member" on public.suppliers
  for all using (public.is_shop_member(shop_id))
  with check (public.is_shop_member(shop_id));

-- Purchase orders policies
drop policy if exists "purchase_orders_all_member" on public.purchase_orders;
create policy "purchase_orders_all_member" on public.purchase_orders
  for all using (public.is_shop_member(shop_id))
  with check (public.is_shop_member(shop_id));

-- Purchase order items policies
drop policy if exists "purchase_order_items_all_member" on public.purchase_order_items;
create policy "purchase_order_items_all_member" on public.purchase_order_items
  for all using (public.is_shop_member(shop_id))
  with check (public.is_shop_member(shop_id));

-- Supplier payments policies
drop policy if exists "supplier_payments_all_member" on public.supplier_payments;
create policy "supplier_payments_all_member" on public.supplier_payments
  for all using (public.is_shop_member(shop_id))
  with check (public.is_shop_member(shop_id));

-- ----------------------------------------------------------------------------
-- 5. Atomic RPCs (Multi-Device Safe Billing, Stock & Credit)
-- ----------------------------------------------------------------------------

-- Create shop + owner membership on signup
create or replace function public.create_shop_and_membership(
  p_name text,
  p_owner_name text default '',
  p_phone text default '',
  p_address1 text default '',
  p_trn text default '',
  p_currency_code text default 'INR',
  p_tax_name text default 'Tax',
  p_vat_enabled boolean default false,
  p_vat_rate numeric default 0
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_shop_id uuid;
begin
  if v_uid is null then
    raise exception 'Not authenticated';
  end if;

  insert into public.shops (
    name,
    address_line1,
    phone_number,
    trn,
    currency_code,
    tax_name,
    vat_enabled,
    vat_rate
  )
  values (
    coalesce(nullif(trim(p_name), ''), 'My Store'),
    coalesce(trim(p_address1), ''),
    coalesce(trim(p_phone), ''),
    coalesce(trim(p_trn), ''),
    coalesce(nullif(trim(p_currency_code), ''), 'INR'),
    coalesce(nullif(trim(p_tax_name), ''), 'Tax'),
    coalesce(p_vat_enabled, false),
    coalesce(p_vat_rate, 0)
  )
  returning id into v_shop_id;

  insert into public.shop_members (shop_id, user_id, display_name, role)
  values (v_shop_id, v_uid, coalesce(trim(p_owner_name), ''), 'owner');

  return v_shop_id;
end;
$$;

-- Atomic checkout: inserts order + items, deducts product stock, updates customer credit
create or replace function public.create_sale_atomic(
  p_order_id text,
  p_shop_id uuid,
  p_order_number integer,
  p_created_at timestamptz,
  p_total_amount numeric,
  p_payment_method text,
  p_status text,
  p_subtotal numeric,
  p_vat_amount numeric,
  p_vat_rate numeric,
  p_tax_name text,
  p_customer_id text,
  p_customer_name text,
  p_paid_amount numeric,
  p_credit_amount numeric,
  p_created_by_name text,
  p_device_platform text,
  p_items jsonb
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_assigned_number integer;
  v_item jsonb;
  v_prod_id text;
  v_qty integer;
  v_new_balance numeric;
begin
  if v_uid is null or not public.is_shop_member(p_shop_id) then
    raise exception 'Unauthorized';
  end if;

  -- Idempotency check if order already synced
  select order_number into v_assigned_number
  from public.sale_orders
  where id = p_order_id and shop_id = p_shop_id;

  if found then
    return v_assigned_number;
  end if;

  -- Assign atomic per-shop order number if none or colliding
  update public.shops
  set next_order_number = greatest(next_order_number, coalesce(p_order_number, 1000)) + 1
  where id = p_shop_id
  returning next_order_number - 1 into v_assigned_number;

  insert into public.sale_orders (
    id, shop_id, order_number, created_at, total_amount, payment_method,
    status, subtotal, vat_amount, vat_rate, tax_name, customer_id,
    customer_name, paid_amount, credit_amount, created_by, created_by_name,
    device_platform
  )
  values (
    p_order_id, p_shop_id, v_assigned_number, coalesce(p_created_at, now()),
    p_total_amount, p_payment_method, coalesce(p_status, 'completed'),
    p_subtotal, p_vat_amount, p_vat_rate, p_tax_name,
    nullif(p_customer_id, ''), p_customer_name, p_paid_amount, p_credit_amount,
    v_uid, p_created_by_name, p_device_platform
  );

  for v_item in select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb))
  loop
    v_prod_id := v_item->>'product_id';
    v_qty := coalesce((v_item->>'quantity')::integer, 0);

    insert into public.sale_order_items (
      order_id, shop_id, product_id, product_name, barcode, unit_price, quantity, total
    )
    values (
      p_order_id,
      p_shop_id,
      v_prod_id,
      coalesce(v_item->>'product_name', ''),
      coalesce(v_item->>'barcode', ''),
      coalesce((v_item->>'unit_price')::numeric, 0),
      v_qty,
      coalesce((v_item->>'total')::numeric, 0)
    );

    if v_qty > 0 then
      update public.products
      set stock = greatest(0, stock - v_qty)
      where id = v_prod_id and shop_id = p_shop_id and stock > 0;
    end if;
  end loop;

  -- If credit sale, atomically add balance & insert ledger row
  if p_customer_id is not null and p_customer_id <> '' and coalesce(p_credit_amount, 0) > 0 then
    update public.customers
    set balance = round((balance + p_credit_amount)::numeric, 3)
    where id = p_customer_id and shop_id = p_shop_id
    returning balance into v_new_balance;

    insert into public.credit_payments (
      id, shop_id, customer_id, customer_name, amount, type, payment_method,
      order_number, note, created_by, created_at
    )
    values (
      p_order_id || '_credit',
      p_shop_id,
      p_customer_id,
      coalesce(p_customer_name, ''),
      p_credit_amount,
      'credit_sale',
      'Credit',
      v_assigned_number,
      'Bill #' || v_assigned_number,
      v_uid,
      coalesce(p_created_at, now())
    )
    on conflict (id) do nothing;
  end if;

  return v_assigned_number;
end;
$$;

-- Atomic credit adjustment (payment collection or manual adjustment)
create or replace function public.adjust_credit_atomic(
  p_payment_id text,
  p_shop_id uuid,
  p_customer_id text,
  p_delta numeric,
  p_type text,
  p_payment_method text,
  p_order_number integer default null,
  p_note text default null
)
returns numeric
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_customer_name text;
  v_next_balance numeric;
begin
  if v_uid is null or not public.is_shop_member(p_shop_id) then
    raise exception 'Unauthorized';
  end if;

  -- Idempotency check
  if exists (select 1 from public.credit_payments where id = p_payment_id) then
    select balance into v_next_balance
    from public.customers
    where id = p_customer_id and shop_id = p_shop_id;
    return coalesce(v_next_balance, 0);
  end if;

  update public.customers
  set balance = round(greatest(0, balance + p_delta)::numeric, 3)
  where id = p_customer_id and shop_id = p_shop_id
  returning name, balance into v_customer_name, v_next_balance;

  if not found then
    raise exception 'Customer not found';
  end if;

  insert into public.credit_payments (
    id, shop_id, customer_id, customer_name, amount, type, payment_method,
    order_number, note, created_by
  )
  values (
    p_payment_id, p_shop_id, p_customer_id, v_customer_name, abs(p_delta),
    p_type, p_payment_method, p_order_number, p_note, v_uid
  );

  return v_next_balance;
end;
$$;

-- Atomic stock adjustment
create or replace function public.adjust_product_stock_atomic(
  p_shop_id uuid,
  p_product_id text,
  p_delta integer
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_next_stock integer;
begin
  if auth.uid() is null or not public.is_shop_member(p_shop_id) then
    raise exception 'Unauthorized';
  end if;

  update public.products
  set stock = greatest(0, stock + p_delta)
  where id = p_product_id and shop_id = p_shop_id
  returning stock into v_next_stock;

  return coalesce(v_next_stock, 0);
end;
$$;

-- Atomic purchase order creation + supplier credit update
create or replace function public.create_purchase_atomic(
  p_purchase_id text,
  p_shop_id uuid,
  p_purchase_number integer,
  p_created_at timestamptz,
  p_total_amount numeric,
  p_payment_method text,
  p_status text,
  p_supplier_id text,
  p_supplier_name text,
  p_paid_amount numeric,
  p_credit_amount numeric,
  p_invoice_number text,
  p_note text,
  p_created_by_name text,
  p_device_platform text,
  p_items jsonb
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_assigned_number integer;
  v_item jsonb;
begin
  if v_uid is null or not public.is_shop_member(p_shop_id) then
    raise exception 'Unauthorized';
  end if;

  select purchase_number into v_assigned_number
  from public.purchase_orders
  where id = p_purchase_id and shop_id = p_shop_id;

  if found then
    return v_assigned_number;
  end if;

  update public.shops
  set next_purchase_number = greatest(coalesce(next_purchase_number, 1001), coalesce(p_purchase_number, 1000)) + 1
  where id = p_shop_id
  returning next_purchase_number - 1 into v_assigned_number;

  insert into public.purchase_orders (
    id, shop_id, purchase_number, created_at, total_amount, payment_method,
    status, supplier_id, supplier_name, paid_amount, credit_amount,
    invoice_number, note, created_by, created_by_name, device_platform
  )
  values (
    p_purchase_id, p_shop_id, v_assigned_number, coalesce(p_created_at, now()),
    p_total_amount, p_payment_method, coalesce(p_status, 'completed'),
    nullif(p_supplier_id, ''), p_supplier_name, p_paid_amount, p_credit_amount,
    p_invoice_number, p_note, v_uid, p_created_by_name, p_device_platform
  );

  for v_item in select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb))
  loop
    insert into public.purchase_order_items (
      purchase_id, shop_id, product_id, product_name, barcode,
      unit_cost, selling_price, quantity, total
    )
    values (
      p_purchase_id,
      p_shop_id,
      v_item->>'product_id',
      coalesce(v_item->>'product_name', ''),
      coalesce(v_item->>'barcode', ''),
      coalesce((v_item->>'unit_cost')::numeric, 0),
      coalesce((v_item->>'selling_price')::numeric, 0),
      coalesce((v_item->>'quantity')::integer, 0),
      coalesce((v_item->>'total')::numeric, 0)
    );
  end loop;

  if p_supplier_id is not null and p_supplier_id <> '' and coalesce(p_credit_amount, 0) > 0 then
    update public.suppliers
    set balance = round((balance + p_credit_amount)::numeric, 3)
    where id = p_supplier_id and shop_id = p_shop_id;

    insert into public.supplier_payments (
      id, shop_id, supplier_id, supplier_name, amount, type, payment_method,
      purchase_number, note, created_by, created_at
    )
    values (
      p_purchase_id || '_credit',
      p_shop_id,
      p_supplier_id,
      coalesce(p_supplier_name, ''),
      p_credit_amount,
      'credit_purchase',
      'Credit',
      v_assigned_number,
      'Purchase #' || v_assigned_number,
      v_uid,
      coalesce(p_created_at, now())
    )
    on conflict (id) do nothing;
  end if;

  return v_assigned_number;
end;
$$;

-- Atomic supplier credit adjustment (payment made or reversal)
create or replace function public.adjust_supplier_credit_atomic(
  p_payment_id text,
  p_shop_id uuid,
  p_supplier_id text,
  p_delta numeric,
  p_type text,
  p_payment_method text,
  p_purchase_number integer default null,
  p_note text default null
)
returns numeric
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_supplier_name text;
  v_next_balance numeric;
begin
  if v_uid is null or not public.is_shop_member(p_shop_id) then
    raise exception 'Unauthorized';
  end if;

  if exists (select 1 from public.supplier_payments where id = p_payment_id) then
    select balance into v_next_balance
    from public.suppliers
    where id = p_supplier_id and shop_id = p_shop_id;
    return coalesce(v_next_balance, 0);
  end if;

  update public.suppliers
  set balance = round(greatest(0, balance + p_delta)::numeric, 3)
  where id = p_supplier_id and shop_id = p_shop_id
  returning name, balance into v_supplier_name, v_next_balance;

  if not found then
    raise exception 'Supplier not found';
  end if;

  insert into public.supplier_payments (
    id, shop_id, supplier_id, supplier_name, amount, type, payment_method,
    purchase_number, note, created_by
  )
  values (
    p_payment_id, p_shop_id, p_supplier_id, v_supplier_name, abs(p_delta),
    p_type, p_payment_method, p_purchase_number, p_note, v_uid
  );

  return v_next_balance;
end;
$$;

-- ----------------------------------------------------------------------------
-- 6. Enable Realtime Publication for Multi-Device Sync
-- ----------------------------------------------------------------------------
do $$
begin
  alter publication supabase_realtime add table public.shops;
exception when duplicate_object then null;
end $$;
do $$
begin
  alter publication supabase_realtime add table public.products;
exception when duplicate_object then null;
end $$;
do $$
begin
  alter publication supabase_realtime add table public.customers;
exception when duplicate_object then null;
end $$;
do $$
begin
  alter publication supabase_realtime add table public.sale_orders;
exception when duplicate_object then null;
end $$;
do $$
begin
  alter publication supabase_realtime add table public.credit_payments;
exception when duplicate_object then null;
end $$;
do $$
begin
  alter publication supabase_realtime add table public.suppliers;
exception when duplicate_object then null;
end $$;
do $$
begin
  alter publication supabase_realtime add table public.purchase_orders;
exception when duplicate_object then null;
end $$;
do $$
begin
  alter publication supabase_realtime add table public.supplier_payments;
exception when duplicate_object then null;
end $$;
