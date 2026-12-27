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
