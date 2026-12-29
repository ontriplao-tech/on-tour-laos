-- VAYGO secure notification webhooks
-- Prerequisite: create a random secret in Supabase Vault with the name
-- "vaygo_webhook_secret". Do not commit the secret value to GitHub.
-- The Edge Function retrieves it through get_vaygo_webhook_secret using
-- SUPABASE_SERVICE_ROLE_KEY; the database trigger reads it directly from Vault.

create or replace function public.get_vaygo_webhook_secret()
returns text
language sql
stable
security definer
set search_path=''
as $function$
  select decrypted_secret
  from vault.decrypted_secrets
  where name='vaygo_webhook_secret'
  limit 1;
$function$;
revoke all on function public.get_vaygo_webhook_secret() from public,anon,authenticated;
grant execute on function public.get_vaygo_webhook_secret() to service_role;

create or replace function public.call_vaygo_notify()
returns trigger
language plpgsql
security definer
set search_path=''
as $function$
declare
  v_secret text;
begin
  select decrypted_secret into v_secret
  from vault.decrypted_secrets
  where name='vaygo_webhook_secret'
  limit 1;
  if v_secret is null then
    raise exception 'VAYGO notification webhook secret is not configured';
  end if;
  perform net.http_post(
    url := 'https://hpzvndgcaomvfmrnylqx.supabase.co/functions/v1/vaygo-notify',
    body := jsonb_build_object(
      'type',tg_op,
      'table',tg_table_name,
      'schema',tg_table_schema,
      'record',to_jsonb(new),
      'old_record',case when tg_op='UPDATE' then to_jsonb(old) else null end
    ),
    headers := jsonb_build_object(
      'Content-Type','application/json',
      'x-vaygo-webhook-secret',v_secret
    ),
    timeout_milliseconds := 5000
  );
  return new;
end;
$function$;
revoke all on function public.call_vaygo_notify() from public,anon,authenticated;

drop trigger if exists "vaygo-booking-notifications" on public.bookings;
drop trigger if exists "vaygo-payment-notifications" on public.payment_submissions;
create trigger "vaygo-booking-notifications"
after insert or update on public.bookings
for each row execute function public.call_vaygo_notify();
create trigger "vaygo-payment-notifications"
after insert or update on public.payment_submissions
for each row execute function public.call_vaygo_notify();
