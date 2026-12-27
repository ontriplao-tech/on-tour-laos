-- VAYGO operations upgrade: provider cost snapshots and booking audit history
-- Run once in Supabase SQL Editor. Safe to re-run.
alter table public.products
  add column if not exists cost_price numeric(12,2) not null default 0
  check (cost_price >= 0);

alter table public.booking_items
  add column if not exists unit_cost numeric(12,2) not null default 0
  check (unit_cost >= 0);

-- Existing booking items receive zero as an unknown historical cost.
-- New bookings snapshot the provider cost at booking time via create_booking RPC.

create or replace function public.log_booking_status_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if old.status is distinct from new.status
     or old.payment_status is distinct from new.payment_status then
    insert into public.audit_logs(actor_id, action, entity, entity_id, metadata)
    values (
      auth.uid(),
      'booking_status_changed',
      'booking',
      new.id::text,
      jsonb_build_object(
        'booking_reference', new.booking_reference,
        'old_status', old.status,
        'new_status', new.status,
        'old_payment_status', old.payment_status,
        'new_payment_status', new.payment_status
      )
    );
  end if;
  return new;
end;
$$;

drop trigger if exists booking_status_audit on public.bookings;
create trigger booking_status_audit
after update of status, payment_status on public.bookings
for each row execute function public.log_booking_status_change();

grant select on public.audit_logs to authenticated;


-- Replace the booking RPC so each new booking records the provider cost snapshot.
-- VAYGO booking request RPC (run once in Supabase SQL Editor)
-- Creates pending booking requests using database-owned product prices.
-- Direct client inserts are disabled so customers cannot forge paid/confirmed bookings.
revoke insert on public.bookings, public.booking_items from anon, authenticated;
create or replace function public.create_booking(
  p_items jsonb,
  p_customer_name text,
  p_customer_email text,
  p_customer_phone text default null,
  p_travel_start date default null,
  p_travel_end date default null,
  p_travelers integer default 1,
  p_notes text default null
)
returns public.bookings
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_user uuid := auth.uid();
  v_booking public.bookings;
  v_item jsonb;
  v_product public.products;
  v_qty integer;
  v_subtotal numeric(12,2) := 0;
  v_currency char(3) := null;
begin
  if v_user is null then raise exception 'Sign in is required to request a booking'; end if;
  if coalesce(trim(p_customer_name),'') = '' then raise exception 'Customer name is required'; end if;
  if coalesce(trim(p_customer_email),'') = '' then raise exception 'Customer email is required'; end if;
  if p_travelers is null or p_travelers < 1 or p_travelers > 30 then raise exception 'Traveler count must be between 1 and 30'; end if;
  if p_travel_start is not null and p_travel_end is not null and p_travel_end < p_travel_start then raise exception 'End date cannot be before start date'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) < 1 or jsonb_array_length(p_items) > 10 then raise exception 'Select between 1 and 10 products'; end if;

  for v_item in select value from jsonb_array_elements(p_items)
  loop
    v_qty := coalesce((v_item->>'quantity')::integer,1);
    if v_qty < 1 or v_qty > 20 then raise exception 'Quantity must be between 1 and 20'; end if;
    select * into v_product from public.products
      where id = (v_item->>'product_id')::uuid and is_published = true
      for share;
    if not found then raise exception 'A selected listing is no longer available'; end if;
    if v_currency is null then v_currency := v_product.currency;
    elsif v_currency <> v_product.currency then raise exception 'A single booking request must use one currency'; end if;
    v_subtotal := v_subtotal + (v_product.price * v_qty);
  end loop;

  insert into public.bookings(user_id,customer_name,customer_email,customer_phone,status,payment_status,currency,subtotal,fees,total,travel_start,travel_end,travelers,notes)
  values(v_user,trim(p_customer_name),trim(p_customer_email),nullif(trim(p_customer_phone),''),'pending','unpaid',coalesce(v_currency,'USD'),v_subtotal,0,v_subtotal,p_travel_start,p_travel_end,p_travelers,nullif(trim(p_notes),'' ))
  returning * into v_booking;

  for v_item in select value from jsonb_array_elements(p_items)
  loop
    v_qty := coalesce((v_item->>'quantity')::integer,1);
    select * into v_product from public.products where id = (v_item->>'product_id')::uuid and is_published = true;
    insert into public.booking_items(booking_id,product_id,product_title_snapshot,product_type,quantity,unit_price,unit_cost,currency,details)
    values(v_booking.id,v_product.id,v_product.title,v_product.type,v_qty,v_product.price,v_product.cost_price,v_product.currency,'{}'::jsonb);
  end loop;
  return v_booking;
end;
$$;
revoke all on function public.create_booking(jsonb,text,text,text,date,date,integer,text) from public;
grant execute on function public.create_booking(jsonb,text,text,text,date,date,integer,text) to authenticated;
