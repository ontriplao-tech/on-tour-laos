-- VAYGO customer-facing dated availability, pricing, and inventory holds
-- Apply after supplier_inventory_calendar.sql and partner_booking_response_workflow.sql.
create table if not exists public.booking_inventory_holds (
 id uuid primary key default gen_random_uuid(),
 booking_item_id uuid not null references public.booking_items(id) on delete cascade,
 room_inventory_id uuid references public.hotel_room_inventory(id),
 provider_availability_id uuid references public.provider_availability(id),
 quantity integer not null check(quantity>0),
 state text not null default 'held' check(state in ('held','released')),
 created_at timestamptz not null default now(), released_at timestamptz,
 check ((room_inventory_id is not null)::int + (provider_availability_id is not null)::int = 1)
);
create index if not exists booking_inventory_holds_item_state_idx on public.booking_inventory_holds(booking_item_id,state);
create index if not exists booking_inventory_holds_room_inventory_idx on public.booking_inventory_holds(room_inventory_id) where room_inventory_id is not null;
create index if not exists booking_inventory_holds_provider_availability_idx on public.booking_inventory_holds(provider_availability_id) where provider_availability_id is not null;
create index if not exists booking_items_product_id_idx on public.booking_items(product_id);
create index if not exists partner_booking_responses_responded_by_idx on public.partner_booking_responses(responded_by);
create index if not exists payment_submissions_bank_account_idx on public.payment_submissions(bank_account_id);
create index if not exists payment_submissions_reviewed_by_idx on public.payment_submissions(reviewed_by);
create index if not exists payment_transactions_booking_id_idx on public.payment_transactions(booking_id);
grant select on public.hotel_room_types,public.hotel_room_inventory,public.provider_availability to anon,authenticated;
alter table public.booking_inventory_holds enable row level security;
revoke all on public.booking_inventory_holds from anon,authenticated;
grant select on public.booking_inventory_holds to authenticated;
drop policy if exists "Admin and staff read inventory holds" on public.booking_inventory_holds;
create policy "Admin and staff read inventory holds" on public.booking_inventory_holds for select to authenticated
using (exists(select 1 from public.user_roles ur where ur.user_id=(select auth.uid()) and ur.role in ('admin','staff')));
drop policy if exists "Public read active room types" on public.hotel_room_types;
create policy "Public read active room types" on public.hotel_room_types for select to anon,authenticated
using (is_active=true and exists(select 1 from public.products p where p.id=product_id and p.is_published=true));
drop policy if exists "Public read room inventory" on public.hotel_room_inventory;
create policy "Public read room inventory" on public.hotel_room_inventory for select to anon,authenticated
using (exists(select 1 from public.hotel_room_types rt join public.products p on p.id=rt.product_id where rt.id=room_type_id and rt.is_active=true and p.is_published=true));
drop policy if exists "Public read provider availability" on public.provider_availability;
create policy "Public read provider availability" on public.provider_availability for select to anon,authenticated
using (exists(select 1 from public.products p where p.id=product_id and p.is_published=true));
CREATE OR REPLACE FUNCTION public.create_booking(p_items jsonb, p_customer_name text, p_customer_email text, p_customer_phone text DEFAULT NULL::text, p_travel_start date DEFAULT NULL::date, p_travel_end date DEFAULT NULL::date, p_travelers integer DEFAULT 1, p_notes text DEFAULT NULL::text)
 RETURNS bookings
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 v_user uuid := auth.uid();
 v_booking public.bookings;
 v_item jsonb;
 v_product public.products;
 v_qty integer;
 v_subtotal numeric(12,2):=0;
 v_currency char(3):=null;
 v_room public.hotel_room_types;
 v_day date;
 v_inv public.hotel_room_inventory;
 v_provider public.provider_availability;
 v_price numeric(12,2);
 v_nights integer;
 v_item_id uuid;
 v_room_id uuid;
begin
 if v_user is null then raise exception 'Sign in is required to request a booking'; end if;
 if coalesce(trim(p_customer_name),'')='' then raise exception 'Customer name is required'; end if;
 if coalesce(trim(p_customer_email),'')='' then raise exception 'Customer email is required'; end if;
 if p_travelers is null or p_travelers<1 or p_travelers>30 then raise exception 'Traveler count must be between 1 and 30'; end if;
 if p_travel_start is not null and p_travel_end is not null and p_travel_end<=p_travel_start and exists(select 1 from jsonb_array_elements(p_items) x where x->>'room_type_id' is not null) then raise exception 'Hotel check-out must be after check-in'; end if;
 if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>10 then raise exception 'Select between 1 and 10 products'; end if;
 for v_item in select value from jsonb_array_elements(p_items) loop
   v_qty:=coalesce((v_item->>'quantity')::integer,1);
   if v_qty<1 or v_qty>20 then raise exception 'Quantity must be between 1 and 20'; end if;
   select * into v_product from public.products where id=(v_item->>'product_id')::uuid and is_published=true for share;
   if not found then raise exception 'A selected listing is no longer available'; end if;
   if v_product.type='flight' then raise exception 'Flight bookings are not offered by VAYGO'; end if;
   if v_currency is null then v_currency:=v_product.currency;
   elsif v_currency<>v_product.currency then raise exception 'A single booking request must use one currency'; end if;
   if v_product.type='stay' then
     if nullif(v_item->>'room_type_id','') is null then raise exception 'Choose a room type before requesting a hotel booking'; end if;
     if p_travel_start is null or p_travel_end is null or p_travel_end<=p_travel_start then raise exception 'Choose valid hotel check-in and check-out dates'; end if;
     select * into v_room from public.hotel_room_types where id=(v_item->>'room_type_id')::uuid and product_id=v_product.id and is_active=true for update;
     if not found then raise exception 'Selected room type is no longer available'; end if;
     if v_room.currency <> v_product.currency then raise exception 'Room currency must match the hotel listing currency'; end if; if p_travelers>v_room.max_occupancy*v_qty then raise exception 'Traveler count exceeds the selected room capacity'; end if;
     v_nights:=p_travel_end-p_travel_start;
     for v_day in select generate_series(p_travel_start,p_travel_end-1,interval '1 day')::date loop
       select * into v_inv from public.hotel_room_inventory where room_type_id=v_room.id and stay_date=v_day for update;
       if not found or v_inv.is_closed or v_inv.available_rooms<v_qty then raise exception 'Room inventory unavailable for %',v_day; end if;
       if v_nights<v_inv.min_stay then raise exception 'Minimum stay requirement is % nights for %',v_inv.min_stay,v_day; end if;
       v_price:=coalesce(v_inv.price_override,v_room.base_price);
       v_subtotal:=v_subtotal+(v_price*v_qty);
     end loop;
   elsif v_product.type in ('tour','transfer','car_rental') then
     if p_travel_start is null then raise exception 'Choose a service date'; end if;
     select * into v_provider from public.provider_availability where product_id=v_product.id and service_date=p_travel_start for update;
     if not found or v_provider.is_closed or v_provider.available_units<v_qty then raise exception 'Service is not available on the selected date'; end if;
     v_price:=coalesce(v_provider.price_override,v_product.price);
     v_subtotal:=v_subtotal+(v_price*v_qty);
   else
     if v_product.inventory_count is not null and v_qty>v_product.inventory_count then raise exception 'Requested quantity exceeds the currently listed inventory'; end if;
     v_subtotal:=v_subtotal+(v_product.price*v_qty);
   end if;
 end loop;
 insert into public.bookings(user_id,customer_name,customer_email,customer_phone,status,payment_status,currency,subtotal,fees,total,travel_start,travel_end,travelers,notes)
 values(v_user,trim(p_customer_name),trim(p_customer_email),nullif(trim(p_customer_phone),''),'pending','unpaid',coalesce(v_currency,'USD'),v_subtotal,0,v_subtotal,p_travel_start,p_travel_end,p_travelers,nullif(trim(p_notes),'')) returning * into v_booking;
 for v_item in select value from jsonb_array_elements(p_items) loop
   v_qty:=coalesce((v_item->>'quantity')::integer,1);
   select * into v_product from public.products where id=(v_item->>'product_id')::uuid and is_published=true;
   v_room_id:=nullif(v_item->>'room_type_id','')::uuid;
   if v_product.type='stay' then
     select * into v_room from public.hotel_room_types where id=v_room_id;
     select coalesce(sum(coalesce(i.price_override,v_room.base_price)),0) into v_price from public.hotel_room_inventory i where i.room_type_id=v_room.id and i.stay_date>=p_travel_start and i.stay_date<p_travel_end;
     insert into public.booking_items(booking_id,product_id,product_title_snapshot,product_type,quantity,unit_price,unit_cost,currency,details)
     values(v_booking.id,v_product.id,v_product.title,v_product.type,v_qty,v_price,0,v_product.currency,jsonb_build_object('room_type_id',v_room.id,'room_type_name',v_room.name,'check_in',p_travel_start,'check_out',p_travel_end,'nights',p_travel_end-p_travel_start)) returning id into v_item_id;
     for v_day in select generate_series(p_travel_start,p_travel_end-1,interval '1 day')::date loop
       update public.hotel_room_inventory set available_rooms=available_rooms-v_qty,updated_at=now()
       where room_type_id=v_room.id and stay_date=v_day and is_closed=false and available_rooms>=v_qty returning * into v_inv;
       if not found then raise exception 'Room inventory changed; please search again'; end if;
       insert into public.booking_inventory_holds(booking_item_id,room_inventory_id,quantity) values(v_item_id,v_inv.id,v_qty);
     end loop;
   elsif v_product.type in ('tour','transfer','car_rental') then
     v_price:=coalesce((select price_override from public.provider_availability where product_id=v_product.id and service_date=p_travel_start),v_product.price);
     insert into public.booking_items(booking_id,product_id,product_title_snapshot,product_type,quantity,unit_price,unit_cost,currency,details)
     values(v_booking.id,v_product.id,v_product.title,v_product.type,v_qty,v_price,0,v_product.currency,jsonb_build_object('service_date',p_travel_start)) returning id into v_item_id;
     update public.provider_availability set available_units=available_units-v_qty,updated_at=now()
     where product_id=v_product.id and service_date=p_travel_start and is_closed=false and available_units>=v_qty returning * into v_provider;
     if not found then raise exception 'Service inventory changed; please search again'; end if;
     insert into public.booking_inventory_holds(booking_item_id,provider_availability_id,quantity) values(v_item_id,v_provider.id,v_qty);
   else
     insert into public.booking_items(booking_id,product_id,product_title_snapshot,product_type,quantity,unit_price,unit_cost,currency,details)
     values(v_booking.id,v_product.id,v_product.title,v_product.type,v_qty,v_product.price,v_product.cost_price,v_product.currency,'{}'::jsonb);
   end if;
 end loop;
 return v_booking;
end;
$function$


CREATE OR REPLACE FUNCTION public.partner_respond_booking(p_booking_item_id uuid, p_decision text, p_note text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_partner_id uuid;
begin
 if (select auth.uid()) is null then raise exception 'Authentication required'; end if;
 if p_decision not in ('accepted','declined') then raise exception 'Decision must be accepted or declined'; end if;
 select p.partner_id into v_partner_id
 from public.booking_items bi join public.products p on p.id=bi.product_id
 join public.partner_members pm on pm.partner_id=p.partner_id
 join public.partner_accounts pa on pa.id=pm.partner_id
 where bi.id=p_booking_item_id and pm.user_id=(select auth.uid()) and pm.is_active=true and pa.status='active'
 for update of bi;
 if v_partner_id is null then raise exception 'Booking request not found or not assigned to your active partner account'; end if;
 if exists(select 1 from public.partner_booking_responses where booking_item_id=p_booking_item_id) then raise exception 'This booking request has already been answered'; end if;
 insert into public.partner_booking_responses(booking_item_id,partner_id,decision,note,responded_by)
 values(p_booking_item_id,v_partner_id,p_decision,nullif(left(trim(coalesce(p_note,'')),1000),''),(select auth.uid()));
 if p_decision='declined' then perform public.release_booking_item_inventory(p_booking_item_id); end if;
end;
$function$


CREATE OR REPLACE FUNCTION public.release_booking_item_inventory(p_booking_item_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare h record;
begin
  for h in select * from public.booking_inventory_holds where booking_item_id=p_booking_item_id and state='held' for update
  loop
    if h.room_inventory_id is not null then
      update public.hotel_room_inventory set available_rooms=available_rooms+h.quantity, updated_at=now() where id=h.room_inventory_id;
    elsif h.provider_availability_id is not null then
      update public.provider_availability set available_units=available_units+h.quantity, updated_at=now() where id=h.provider_availability_id;
    end if;
    update public.booking_inventory_holds set state='released',released_at=now() where id=h.id;
  end loop;
end $function$


CREATE OR REPLACE FUNCTION public.release_cancelled_booking_inventory()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare bi record;
begin
 if new.status='cancelled' and old.status is distinct from new.status then
   for bi in select id from public.booking_items where booking_id=new.id loop
     perform public.release_booking_item_inventory(bi.id);
   end loop;
 end if;
 return new;
end $function$

revoke all on function public.create_booking(jsonb,text,text,text,date,date,integer,text) from public,anon;
grant execute on function public.create_booking(jsonb,text,text,text,date,date,integer,text) to authenticated;
revoke all on function public.partner_respond_booking(uuid,text,text) from public,anon;
grant execute on function public.partner_respond_booking(uuid,text,text) to authenticated;
revoke all on function public.release_booking_item_inventory(uuid) from public,anon,authenticated;
revoke all on function public.release_cancelled_booking_inventory() from public,anon,authenticated;
drop trigger if exists trg_release_cancelled_booking_inventory on public.bookings;
create trigger trg_release_cancelled_booking_inventory after update of status on public.bookings
for each row execute function public.release_cancelled_booking_inventory();
