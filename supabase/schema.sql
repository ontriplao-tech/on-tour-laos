-- VAYGO initial production schema for Supabase (PostgreSQL)
-- Run in Supabase SQL Editor after creating a project.
create extension if not exists pgcrypto;

create type public.booking_status as enum ('draft','pending','confirmed','cancelled','completed','refunded');
create type public.payment_status as enum ('unpaid','pending','paid','failed','refunded');
create type public.product_type as enum ('stay','flight','tour','transfer','car_rental','package');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  phone text,
  preferred_language text not null default 'en',
  preferred_currency text not null default 'USD',
  created_at timestamptz not null default now()
);

create table public.user_roles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'customer' check (role in ('customer','staff','admin')),
  created_at timestamptz not null default now()
);

create table public.destinations (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  country text not null,
  country_code char(2),
  slug text unique not null,
  description text,
  image_url text,
  is_published boolean not null default false,
  created_at timestamptz not null default now()
);

create table public.products (
  id uuid primary key default gen_random_uuid(),
  type public.product_type not null,
  destination_id uuid references public.destinations(id) on delete set null,
  title text not null,
  slug text unique not null,
  description text,
  provider_name text,
  location text,
  price numeric(12,2) not null default 0 check (price >= 0),
  currency char(3) not null default 'USD',
  inventory_count integer check (inventory_count is null or inventory_count >= 0),
  image_urls text[] not null default '{}',
  attributes jsonb not null default '{}'::jsonb,
  is_published boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.bookings (
  id uuid primary key default gen_random_uuid(),
  booking_reference text unique not null default ('VYG-' || upper(substr(encode(gen_random_bytes(6),'hex'),1,10))),
  user_id uuid references auth.users(id) on delete set null,
  customer_name text not null,
  customer_email text not null,
  customer_phone text,
  status public.booking_status not null default 'pending',
  payment_status public.payment_status not null default 'unpaid',
  currency char(3) not null default 'USD',
  subtotal numeric(12,2) not null check (subtotal >= 0),
  fees numeric(12,2) not null default 0 check (fees >= 0),
  total numeric(12,2) not null check (total >= 0),
  travel_start date,
  travel_end date,
  travelers integer not null default 1 check (travelers > 0),
  notes text,
  created_at timestamptz not null default now()
);

create table public.booking_items (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null references public.bookings(id) on delete cascade,
  product_id uuid references public.products(id) on delete set null,
  product_title_snapshot text not null,
  product_type public.product_type not null,
  quantity integer not null default 1 check (quantity > 0),
  unit_price numeric(12,2) not null check (unit_price >= 0),
  currency char(3) not null default 'USD',
  details jsonb not null default '{}'::jsonb
);

create table public.payment_transactions (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null references public.bookings(id) on delete restrict,
  provider text not null,
  provider_reference text,
  status public.payment_status not null default 'pending',
  amount numeric(12,2) not null check (amount >= 0),
  currency char(3) not null default 'USD',
  created_at timestamptz not null default now()
);

create table public.audit_logs (
  id bigint generated always as identity primary key,
  actor_id uuid references auth.users(id) on delete set null,
  action text not null,
  entity text not null,
  entity_id text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index products_public_type_idx on public.products(type, is_published);
create index products_destination_idx on public.products(destination_id);
create index bookings_user_created_idx on public.bookings(user_id, created_at desc);
create index bookings_status_created_idx on public.bookings(status, created_at desc);
create index booking_items_booking_idx on public.booking_items(booking_id);

-- Role lookup is SECURITY DEFINER to avoid recursive RLS on user_roles.
create or replace function public.current_app_role()
returns text language sql stable security definer set search_path = public
as $$ select role from public.user_roles where user_id = auth.uid() limit 1 $$;

alter table public.profiles enable row level security;
alter table public.user_roles enable row level security;
alter table public.destinations enable row level security;
alter table public.products enable row level security;
alter table public.bookings enable row level security;
alter table public.booking_items enable row level security;
alter table public.payment_transactions enable row level security;
alter table public.audit_logs enable row level security;

create policy "Users read own profile" on public.profiles for select to authenticated using (id = auth.uid() or public.current_app_role() in ('staff','admin'));
create policy "Users update own profile" on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());
create policy "Admins manage profiles" on public.profiles for all to authenticated using (public.current_app_role() = 'admin') with check (public.current_app_role() = 'admin');

create policy "Users read own role" on public.user_roles for select to authenticated using (user_id = auth.uid() or public.current_app_role() = 'admin');
create policy "Admins manage roles" on public.user_roles for all to authenticated using (public.current_app_role() = 'admin') with check (public.current_app_role() = 'admin');

create policy "Public read published destinations" on public.destinations for select using (is_published = true);
create policy "Staff manage destinations" on public.destinations for all to authenticated using (public.current_app_role() in ('staff','admin')) with check (public.current_app_role() in ('staff','admin'));

create policy "Public read published products" on public.products for select using (is_published = true);
create policy "Staff manage products" on public.products for all to authenticated using (public.current_app_role() in ('staff','admin')) with check (public.current_app_role() in ('staff','admin'));

create policy "Customers read own bookings" on public.bookings for select to authenticated using (user_id = auth.uid() or public.current_app_role() in ('staff','admin'));
create policy "Customers create own bookings" on public.bookings for insert to authenticated with check (user_id = auth.uid());
create policy "Staff manage bookings" on public.bookings for all to authenticated using (public.current_app_role() in ('staff','admin')) with check (public.current_app_role() in ('staff','admin'));

create policy "Read own booking items" on public.booking_items for select to authenticated using (
  exists (select 1 from public.bookings b where b.id = booking_id and (b.user_id = auth.uid() or public.current_app_role() in ('staff','admin')))
);
create policy "Staff manage booking items" on public.booking_items for all to authenticated using (public.current_app_role() in ('staff','admin')) with check (public.current_app_role() in ('staff','admin'));

create policy "Read own payment transactions" on public.payment_transactions for select to authenticated using (
  exists (select 1 from public.bookings b where b.id = booking_id and (b.user_id = auth.uid() or public.current_app_role() in ('staff','admin')))
);
create policy "Staff manage payment transactions" on public.payment_transactions for all to authenticated using (public.current_app_role() in ('staff','admin')) with check (public.current_app_role() in ('staff','admin'));

create policy "Admins read audit logs" on public.audit_logs for select to authenticated using (public.current_app_role() = 'admin');
create policy "Authenticated insert audit logs" on public.audit_logs for insert to authenticated with check (actor_id = auth.uid() and public.current_app_role() in ('staff','admin'));

-- Create a profile and customer role for each newly registered auth user.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
  insert into public.profiles(id, full_name) values (new.id, coalesce(new.raw_user_meta_data->>'full_name',''));
  insert into public.user_roles(user_id, role) values (new.id, 'customer');
  return new;
end;
$$;
create trigger on_auth_user_created after insert on auth.users
for each row execute procedure public.handle_new_user();

-- IMPORTANT: promote the first trusted account manually in the Supabase SQL editor:
-- update public.user_roles set role='admin' where user_id='YOUR_AUTH_USER_UUID';
