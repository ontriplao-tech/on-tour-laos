-- VAYGO supplier inventory and rate calendars.
-- Apply to the connected Supabase project.

begin;
create table if not exists public.hotel_room_types (
 id uuid primary key default gen_random_uuid(),
 product_id uuid not null references public.products(id) on delete cascade,
 name text not null, description text,
 max_occupancy integer not null default 2 check(max_occupancy between 1 and 20),
 base_price numeric(12,2) not null default 0 check(base_price>=0),
 currency char(3) not null default 'USD',
 total_rooms integer not null default 1 check(total_rooms>=0),
 is_active boolean not null default true,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index if not exists hotel_room_types_product_idx on public.hotel_room_types(product_id);
create table if not exists public.hotel_room_inventory (
 id uuid primary key default gen_random_uuid(),
 room_type_id uuid not null references public.hotel_room_types(id) on delete cascade,
 stay_date date not null, available_rooms integer not null check(available_rooms>=0),
 price_override numeric(12,2) check(price_override is null or price_override>=0),
 is_closed boolean not null default false, min_stay integer not null default 1 check(min_stay between 1 and 30),
 updated_at timestamptz not null default now(), unique(room_type_id,stay_date)
);
create index if not exists hotel_room_inventory_date_idx on public.hotel_room_inventory(stay_date,room_type_id);
create table if not exists public.provider_availability (
 id uuid primary key default gen_random_uuid(),
 product_id uuid not null references public.products(id) on delete cascade,
 service_date date not null, available_units integer not null check(available_units>=0),
 price_override numeric(12,2) check(price_override is null or price_override>=0),
 is_closed boolean not null default false, note text,
 updated_at timestamptz not null default now(), unique(product_id,service_date)
);
create index if not exists provider_availability_date_idx on public.provider_availability(service_date,product_id);
alter table public.hotel_room_types enable row level security;
alter table public.hotel_room_inventory enable row level security;
alter table public.provider_availability enable row level security;
grant select,insert,update,delete on public.hotel_room_types,public.hotel_room_inventory,public.provider_availability to authenticated;

drop policy if exists "Hotel partners manage own room types" on public.hotel_room_types;
create policy "Hotel partners manage own room types" on public.hotel_room_types for all to authenticated
using (exists(select 1 from public.products p join public.partner_members pm on pm.partner_id=p.partner_id join public.partner_accounts pa on pa.id=pm.partner_id where p.id=hotel_room_types.product_id and p.type='stay' and pm.user_id=(select auth.uid()) and pm.is_active and pa.status='active' and pa.partner_type='hotel'))
with check (exists(select 1 from public.products p join public.partner_members pm on pm.partner_id=p.partner_id join public.partner_accounts pa on pa.id=pm.partner_id where p.id=hotel_room_types.product_id and p.type='stay' and p.partner_id=pm.partner_id and pm.user_id=(select auth.uid()) and pm.is_active and pa.status='active' and pa.partner_type='hotel'));
drop policy if exists "Hotel partners manage own room inventory" on public.hotel_room_inventory;
create policy "Hotel partners manage own room inventory" on public.hotel_room_inventory for all to authenticated
using (exists(select 1 from public.hotel_room_types rt join public.products p on p.id=rt.product_id join public.partner_members pm on pm.partner_id=p.partner_id join public.partner_accounts pa on pa.id=pm.partner_id where rt.id=hotel_room_inventory.room_type_id and pm.user_id=(select auth.uid()) and pm.is_active and pa.status='active' and pa.partner_type='hotel'))
with check (exists(select 1 from public.hotel_room_types rt join public.products p on p.id=rt.product_id join public.partner_members pm on pm.partner_id=p.partner_id join public.partner_accounts pa on pa.id=pm.partner_id where rt.id=hotel_room_inventory.room_type_id and pm.user_id=(select auth.uid()) and pm.is_active and pa.status='active' and pa.partner_type='hotel'));
drop policy if exists "Providers manage own availability" on public.provider_availability;
create policy "Providers manage own availability" on public.provider_availability for all to authenticated
using (exists(select 1 from public.products p join public.partner_members pm on pm.partner_id=p.partner_id join public.partner_accounts pa on pa.id=pm.partner_id where p.id=provider_availability.product_id and p.type in ('tour','transfer','car_rental') and pm.user_id=(select auth.uid()) and pm.is_active and pa.status='active' and pa.partner_type='service_provider'))
with check (exists(select 1 from public.products p join public.partner_members pm on pm.partner_id=p.partner_id join public.partner_accounts pa on pa.id=pm.partner_id where p.id=provider_availability.product_id and p.partner_id=pm.partner_id and p.type in ('tour','transfer','car_rental') and pm.user_id=(select auth.uid()) and pm.is_active and pa.status='active' and pa.partner_type='service_provider'));

drop policy if exists "Admins manage hotel room types" on public.hotel_room_types;
create policy "Admins manage hotel room types" on public.hotel_room_types for all to authenticated
using (exists(select 1 from public.user_roles ur where ur.user_id=(select auth.uid()) and ur.role in ('admin','staff')))
with check (exists(select 1 from public.user_roles ur where ur.user_id=(select auth.uid()) and ur.role in ('admin','staff')));
drop policy if exists "Admins manage hotel room inventory" on public.hotel_room_inventory;
create policy "Admins manage hotel room inventory" on public.hotel_room_inventory for all to authenticated
using (exists(select 1 from public.user_roles ur where ur.user_id=(select auth.uid()) and ur.role in ('admin','staff')))
with check (exists(select 1 from public.user_roles ur where ur.user_id=(select auth.uid()) and ur.role in ('admin','staff')));
drop policy if exists "Admins manage provider availability" on public.provider_availability;
create policy "Admins manage provider availability" on public.provider_availability for all to authenticated
using (exists(select 1 from public.user_roles ur where ur.user_id=(select auth.uid()) and ur.role in ('admin','staff')))
with check (exists(select 1 from public.user_roles ur where ur.user_id=(select auth.uid()) and ur.role in ('admin','staff')));
commit;