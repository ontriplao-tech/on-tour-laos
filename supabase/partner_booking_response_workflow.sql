-- VAYGO partner booking response workflow.
-- Applied to the connected Supabase project; safe to re-run.

create table if not exists public.partner_booking_responses (
  booking_item_id uuid primary key references public.booking_items(id) on delete cascade,
  partner_id uuid not null references public.partner_accounts(id) on delete cascade,
  decision text not null check (decision in ('accepted','declined')),
  note text,
  responded_by uuid not null references auth.users(id),
  responded_at timestamptz not null default now()
);
create index if not exists partner_booking_responses_partner_time_idx
  on public.partner_booking_responses(partner_id, responded_at desc);
alter table public.partner_booking_responses enable row level security;
revoke all on table public.partner_booking_responses from anon, authenticated;
grant select on table public.partner_booking_responses to authenticated;

drop policy if exists "Partners read their own booking responses" on public.partner_booking_responses;
create policy "Partners read their own booking responses"
  on public.partner_booking_responses for select to authenticated
  using (exists (
    select 1 from public.partner_members pm
    join public.partner_accounts pa on pa.id=pm.partner_id
    where pm.partner_id=partner_booking_responses.partner_id
      and pm.user_id=(select auth.uid()) and pm.is_active=true and pa.status='active'
  ));
drop policy if exists "Admins read partner booking responses" on public.partner_booking_responses;
create policy "Admins read partner booking responses"
  on public.partner_booking_responses for select to authenticated
  using (exists (
    select 1 from public.user_roles ur
    where ur.user_id=(select auth.uid()) and ur.role in ('admin','staff')
  ));

drop function if exists public.partner_booking_requests();
create function public.partner_booking_requests()
returns table(
  booking_item_id uuid, booking_reference text, service_title text, service_type text,
  customer_name text, travel_start date, travel_end date, quantity integer,
  booking_status text, requested_at timestamptz, partner_response text, partner_note text
)
language sql stable security definer set search_path = ''
as $function$
  select bi.id,b.booking_reference,bi.product_title_snapshot,bi.product_type::text,
         b.customer_name,b.travel_start,b.travel_end,bi.quantity,b.status::text,
         b.created_at,r.decision,r.note
  from public.booking_items bi
  join public.bookings b on b.id=bi.booking_id
  join public.products p on p.id=bi.product_id
  join public.partner_members pm on pm.partner_id=p.partner_id
  join public.partner_accounts pa on pa.id=pm.partner_id
  left join public.partner_booking_responses r on r.booking_item_id=bi.id and r.partner_id=pa.id
  where pm.user_id=(select auth.uid()) and pm.is_active=true and pa.status='active'
    and (select auth.uid()) is not null
  order by b.created_at desc;
$function$;

create or replace function public.partner_respond_booking(
  p_booking_item_id uuid,p_decision text,p_note text default null
) returns void
language plpgsql security definer set search_path = ''
as $function$
declare v_partner_id uuid;
begin
  if (select auth.uid()) is null then raise exception 'Authentication required'; end if;
  if p_decision not in ('accepted','declined') then raise exception 'Decision must be accepted or declined'; end if;
  select p.partner_id into v_partner_id
  from public.booking_items bi
  join public.products p on p.id=bi.product_id
  join public.partner_members pm on pm.partner_id=p.partner_id
  join public.partner_accounts pa on pa.id=pm.partner_id
  where bi.id=p_booking_item_id and pm.user_id=(select auth.uid())
    and pm.is_active=true and pa.status='active'
  for update of bi;
  if v_partner_id is null then raise exception 'Booking request not found or not assigned to your active partner account'; end if;
  if exists(select 1 from public.partner_booking_responses where booking_item_id=p_booking_item_id) then
    raise exception 'This booking request has already been answered';
  end if;
  insert into public.partner_booking_responses(booking_item_id,partner_id,decision,note,responded_by)
  values(p_booking_item_id,v_partner_id,p_decision,nullif(left(trim(coalesce(p_note,'')),1000),''),(select auth.uid()));
end;
$function$;
revoke all on function public.partner_booking_requests() from public,anon;
grant execute on function public.partner_booking_requests() to authenticated;
revoke all on function public.partner_respond_booking(uuid,text,text) from public,anon;
grant execute on function public.partner_respond_booking(uuid,text,text) to authenticated;
