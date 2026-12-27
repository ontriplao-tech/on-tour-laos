# VAYGO backend setup

The public GitHub Pages site is a static frontend connected to Supabase Auth and PostgreSQL. This repository includes row-level security, customer booking history, a secure booking-request RPC, and an Admin operations console.

## What is ready
- Core data model: profiles, roles, destinations, products, bookings, booking items, payment transactions and audit logs.
- Row-level security policies for public catalog reads, customer-owned bookings and staff/admin operations.
- New-user trigger that creates a customer profile and role.
- Connected Admin operations at `/admin.html` for catalog, destinations, booking statuses and customer profiles (after frontend configuration).

## Activate the database
1. Create a Supabase project at https://supabase.com/dashboard.
2. Open SQL Editor and run the full contents of `supabase/schema.sql`.
3. Register your own account through Supabase Auth.
4. In SQL Editor, find your account UUID in Authentication > Users, then run:
   `update public.user_roles set role='admin' where user_id='YOUR_AUTH_USER_UUID';`
5. Keep the Supabase service-role key private. Never add it to HTML, JavaScript, GitHub Pages, or public environment variables.

## What still requires owner setup / third parties
- Supabase project URL and anon key to be configured in a client integration.
- Email delivery provider and templates.
- Payment gateway account approved for the business's country and currency.
- Live supplier agreements/APIs for hotels, flights and activities.
- Legal business details, terms, privacy and cancellation policies.

No live payment or confirmed reservation is enabled by this schema alone. Do not accept customer money until server-side payment verification, webhook handling, refund flows and end-to-end testing are complete.


## Booking request function
Run `supabase/booking_rpc.sql` once in the Supabase SQL Editor. It creates a secure database function that derives prices from published products and creates pending, unpaid booking requests. The browser cannot mark bookings paid or confirmed through this function.
