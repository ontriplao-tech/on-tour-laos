# VAYGO transactional email notifications

The customer website is static, so email delivery runs in a Supabase Edge Function. No Resend or Supabase service-role secret is stored in browser JavaScript or this repository.

## One-time owner setup required

1. Create/verify a Resend account and a sender domain/email address. Complete any domain verification required by Resend.
2. Deploy `supabase/functions/vaygo-notify/index.ts` as a Supabase Edge Function named `vaygo-notify`.
3. Set these Edge Function secrets in Supabase (never commit them):
   - `RESEND_API_KEY`: Resend API key
   - `VAYGO_WEBHOOK_SECRET`: a long random secret shared only with the database webhook configuration
   - `VAYGO_FROM_EMAIL`: verified sender, e.g. `VAYGO <bookings@your-verified-domain>`
   - `VAYGO_OPERATIONS_EMAIL`: inbox used by the VAYGO operations team

   Supabase automatically provides `SUPABASE_URL` and its server-side service key to Edge Functions; do not copy these into the website or commit them.
4. In Supabase Database Webhooks, create POST webhooks to:
   `https://YOUR_PROJECT_REF.supabase.co/functions/v1/vaygo-notify`
   Add header `x-vaygo-webhook-secret: YOUR_VAYGO_WEBHOOK_SECRET`.
   Create these event subscriptions:
   - `public.bookings`: INSERT and UPDATE
   - `public.payment_submissions`: INSERT and UPDATE
5. Test with a customer booking request, a payment proof submission, and an admin status change. Check Edge Function logs and the sender inbox.

## Notifications sent

- Customer: booking request received.
- Operations: new booking request.
- Operations: payment proof submitted and awaiting manual review.
- Customer: booking status or payment status changed.
- Customer: payment submission approved or rejected.

Payment approval must still be based on checking the actual bank deposit. Uploading a receipt never marks a booking paid by itself.

## Important

The source code is prepared, but email notifications are not active until the owner completes the provider verification, secret setup, Edge Function deployment and Database Webhook configuration above. Do not expose the service-role key or webhook secret in the public website.
