-- VAYGO manual bank transfer payments
create table if not exists public.bank_accounts (
  id uuid primary key default gen_random_uuid(),
  bank_name text not null,
  account_name text not null,
  account_number text not null,
  currency char(3) not null default 'USD',
  qr_image_url text,
  instructions text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists public.payment_submissions (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null references public.bookings(id) on delete restrict,
  user_id uuid not null references auth.users(id) on delete restrict,
  bank_account_id uuid references public.bank_accounts(id) on delete set null,
  amount numeric(12,2) not null check (amount > 0),
  currency char(3) not null,
  transfer_reference text,
  proof_url text,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  submitted_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id)
);
create index if not exists payment_submissions_booking_idx on public.payment_submissions(booking_id,submitted_at desc);
alter table public.bank_accounts enable row level security;
alter table public.payment_submissions enable row level security;
drop policy if exists "Customers view active bank accounts" on public.bank_accounts;
create policy "Customers view active bank accounts" on public.bank_accounts for select to authenticated using (is_active = true or public.current_app_role() = 'admin');
drop policy if exists "Admins manage bank accounts" on public.bank_accounts;
create policy "Admins manage bank accounts" on public.bank_accounts for all to authenticated using (public.current_app_role() = 'admin') with check (public.current_app_role() = 'admin');
drop policy if exists "Customers read own payment submissions" on public.payment_submissions;
create policy "Customers read own payment submissions" on public.payment_submissions for select to authenticated using (user_id = auth.uid() or public.current_app_role() = 'admin');
drop policy if exists "Customers submit own payment proof" on public.payment_submissions;
create policy "Customers submit own payment proof" on public.payment_submissions for insert to authenticated with check (
 user_id = auth.uid() and status = 'pending'
 and exists (select 1 from public.bookings b where b.id = booking_id and b.user_id = auth.uid())
);
drop policy if exists "Admins review payment submissions" on public.payment_submissions;
create policy "Admins review payment submissions" on public.payment_submissions for update to authenticated using (public.current_app_role() = 'admin') with check (public.current_app_role() = 'admin');
create or replace function public.sync_manual_payment_status()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_booking public.bookings;
begin
  if new.status is distinct from old.status then
    -- A reviewed decision is final. This prevents an approved transfer from
    -- being changed later and silently downgrading a paid booking.
    if old.status in ('approved','rejected') then
      raise exception 'A reviewed payment submission cannot be changed';
    end if;

    select * into v_booking
    from public.bookings
    where id = new.booking_id
    for update;

    if not found then
      raise exception 'Booking not found';
    end if;

    if new.status = 'approved' then
      if v_booking.status in ('cancelled','completed','refunded')
         or v_booking.payment_status in ('paid','refunded') then
        raise exception 'This booking cannot accept payment approval';
      end if;
      update public.bookings
      set payment_status = 'paid'
      where id = new.booking_id;
    elsif new.status = 'rejected' then
      update public.bookings
      set payment_status = 'failed'
      where id = new.booking_id
        and payment_status not in ('paid','refunded');
    else
      raise exception 'Invalid payment review transition';
    end if;

    new.reviewed_at := now();
    new.reviewed_by := auth.uid();
  end if;
  return new;
end;
$;
revoke all on function public.sync_manual_payment_status() from public, anon, authenticated;
drop trigger if exists manual_payment_status_sync on public.payment_submissions;
create trigger manual_payment_status_sync before update of status on public.payment_submissions
for each row execute function public.sync_manual_payment_status();

-- Mark the booking as awaiting payment as soon as a customer submits a transfer.
create or replace function public.mark_manual_payment_pending()
returns trigger language plpgsql security definer set search_path=public
as $$
begin
 update public.bookings set payment_status='pending' where id=new.booking_id;
 return new;
end;
$;
revoke all on function public.mark_manual_payment_pending() from public, anon, authenticated;
drop trigger if exists manual_payment_pending_on_insert on public.payment_submissions;
create trigger manual_payment_pending_on_insert after insert on public.payment_submissions
for each row execute function public.mark_manual_payment_pending();
grant select, insert, update, delete on public.bank_accounts to authenticated;
grant select,insert on public.payment_submissions to authenticated;
grant update on public.payment_submissions to authenticated;


-- VAYGO QR image uploads (Supabase Storage)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('bank-qr', 'bank-qr', true, 5242880, array['image/png','image/jpeg','image/webp'])
on conflict (id) do update set public=excluded.public, file_size_limit=excluded.file_size_limit, allowed_mime_types=excluded.allowed_mime_types;

drop policy if exists "Public can view VAYGO bank QR images" on storage.objects;
create policy "Public can view VAYGO bank QR images" on storage.objects for select to public using (bucket_id='bank-qr');

drop policy if exists "Admins upload VAYGO bank QR images" on storage.objects;
create policy "Admins upload VAYGO bank QR images" on storage.objects for insert to authenticated with check (bucket_id='bank-qr' and public.current_app_role()='admin');

drop policy if exists "Admins update VAYGO bank QR images" on storage.objects;
create policy "Admins update VAYGO bank QR images" on storage.objects for update to authenticated using (bucket_id='bank-qr' and public.current_app_role()='admin') with check (bucket_id='bank-qr' and public.current_app_role()='admin');

drop policy if exists "Admins delete VAYGO bank QR images" on storage.objects;
create policy "Admins delete VAYGO bank QR images" on storage.objects for delete to authenticated using (bucket_id='bank-qr' and public.current_app_role()='admin');

 
-- Private customer payment-proof uploads. Apply this upgrade in Supabase SQL Editor.
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('payment-proofs','payment-proofs',false,5242880,array['image/png','image/jpeg','image/webp'])
on conflict (id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;
drop policy if exists "Customers upload own VAYGO payment proofs" on storage.objects;
create policy "Customers upload own VAYGO payment proofs" on storage.objects for insert to authenticated
with check (bucket_id='payment-proofs' and (storage.foldername(name))[1]=auth.uid()::text);
drop policy if exists "Customers read own VAYGO payment proofs" on storage.objects;
create policy "Customers read own VAYGO payment proofs" on storage.objects for select to authenticated
using (bucket_id='payment-proofs' and ((storage.foldername(name))[1]=auth.uid()::text or public.current_app_role()='admin'));
drop policy if exists "Customers delete own VAYGO payment proofs" on storage.objects;
create policy "Customers delete own VAYGO payment proofs" on storage.objects for delete to authenticated
using (bucket_id='payment-proofs' and (storage.foldername(name))[1]=auth.uid()::text);


-- Validate customer payment submissions against the actual booking on the server.
-- This prevents a customer from submitting a fabricated amount/currency or
-- attaching a payment to a booking they do not own.
create or replace function public.validate_manual_payment_submission()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_booking public.bookings;
begin
  if auth.uid() is null or new.user_id <> auth.uid() then
    raise exception 'You can only submit payment details for your own account';
  end if;

  select * into v_booking
  from public.bookings
  where id = new.booking_id
  for update;

  if not found or v_booking.user_id <> auth.uid() then
    raise exception 'Booking not found or not owned by this account';
  end if;

  if v_booking.status in ('cancelled','completed','refunded') then
    raise exception 'This booking is not accepting payment submissions';
  end if;

  if v_booking.payment_status in ('paid','refunded') then
    raise exception 'This booking is already paid or refunded';
  end if;

  if round(new.amount, 2) <> round(v_booking.total, 2)
     or upper(trim(new.currency)) <> upper(trim(v_booking.currency)) then
    raise exception 'Payment amount and currency must match the booking total';
  end if;

  if exists (
    select 1 from public.payment_submissions p
    where p.booking_id = new.booking_id and p.status = 'pending'
  ) then
    raise exception 'A payment submission is already awaiting review for this booking';
  end if;

  new.status := 'pending';
  return new;
end;
$;

drop trigger if exists validate_manual_payment_submission_before_insert on public.payment_submissions;
create trigger validate_manual_payment_submission_before_insert
before insert on public.payment_submissions
for each row execute function public.validate_manual_payment_submission();

-- A later duplicate submission must never downgrade an already-paid booking.
create or replace function public.mark_manual_payment_pending()
returns trigger language plpgsql security definer set search_path=public
as $$
begin
 update public.bookings
 set payment_status='pending'
 where id=new.booking_id and payment_status not in ('paid','refunded');
 return new;
end;
$$;
