# VAYGO — Your World. Your Journey.

VAYGO is a multilingual travel discovery and booking-request website, currently hosted as a GitHub Pages project site.

## Brand
- Deep Navy: `#101F3A`
- Travel Cyan: `#35D5CF`
- Sky Blue: `#438BFF`
- Cloud White: `#F5F8FC`

## Public website
https://ontriplao-tech.github.io/on-tour-laos/

## Current website features
- Responsive mobile and desktop landing page
- Language selector: English, Thai, Lao and Simplified Chinese
- Six travel categories: stays, flights, tours, transfers, car rental and packages
- Destination showcase and VAYGO catalog search
- Supabase email/password customer sign-up and sign-in
- Customer booking-request submission and booking history
- Admin dashboard for product and destination management, booking review and customer records
- PWA manifest and automated GitHub Pages deployment

## Backend setup
The frontend uses the Supabase project configured in `supabase-config.js`. Only the public publishable/anon key may be placed in browser code. Never commit a service-role key, database password, SMTP password or other secret.

Database setup scripts:
- `supabase/schema.sql` — initial schema, role and row-level security policies
- `supabase/booking_rpc.sql` — secure pending booking-request RPC

The first administrator must be promoted deliberately in the Supabase SQL editor by updating their own verified Auth user UUID in `public.user_roles`. Do not guess or reuse another person's UUID.

## Important production limitations
The current booking flow creates **pending booking requests**, not confirmed supplier reservations. The site does not yet process customer payments, issue flight tickets, reserve live third-party inventory, or send production booking notifications. Admin status changes are operational/manual and must not be treated as proof of payment.

Before accepting real customers or payments, VAYGO still needs:
1. Supplier contracts and API integrations for stays, flights, tours and ground transport.
2. An eligible payment provider, server-side payment creation and verified webhooks.
3. Transactional email delivery and recovery-email SMTP configuration.
4. Production security review, RLS testing, backups, monitoring and end-to-end booking tests.
5. Business, tax, privacy and consumer-protection requirements for the operating markets.

## Deployment
GitHub Actions deploys the static site to GitHub Pages when commits are pushed to the configured branch. GitHub Pages project-site URLs contain the GitHub account and repository names until a custom domain is connected.
