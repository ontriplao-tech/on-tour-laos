# VAYGO — Global Travel Platform

**Tagline:** Your world. Your journey.

VAYGO is a mobile-responsive travel platform frontend, currently published as a public preview through GitHub Pages.

## Brand system
- Deep Navy: `#101F3A`
- Travel Cyan: `#35D5CF`
- Sky Blue: `#438BFF`
- Cloud White: `#F5F8FC`

## Current release
- Responsive VAYGO landing page
- Stays, flights, tours and transfers discovery sections
- Destination showcase
- Travel search form with date validation and traveler selection
- Mobile navigation and account preview dialog
- PWA manifest and brand favicon
- Automated GitHub Pages deployment from `main`

## Public preview
`https://ontriplao-tech.github.io/on-tour-laos/`

A custom VAYGO domain can be connected later. GitHub Pages project-site addresses include the account and repository name until a custom domain is configured.

## Not yet enabled — important
This release is a frontend preview, not yet a production booking engine. It does not currently provide live hotel or flight inventory, confirmed reservations, customer accounts, payment processing, booking emails, or a production admin database. Those features require a secure backend, supplier integrations, payment-provider onboarding, and testing. Do not collect or accept customer payments through this preview.

## Deployment
The `.github/workflows/deploy.yml` workflow deploys the static website automatically when changes are pushed to `main`. GitHub Pages must use **GitHub Actions** as its source.

## Next production milestones
1. Backend database and secure authentication
2. Admin dashboard and managed tour/hotel inventory
3. Booking lifecycle, confirmation and cancellation workflows
4. Payment provider integration after eligibility and compliance checks
5. Supplier APIs for global flights, stays and activities
6. Multilingual content, currency display and localization


## Supabase connection
1. In Supabase Project Settings → API, copy the Project URL and the public publishable key (or legacy anon key).
2. Replace the two placeholders in `supabase-config.js`.
3. Never use the `service_role` key or any secret key in browser code or GitHub.
4. The public website supports Supabase email/password sign-up and sign-in after configuration.
5. The admin page verifies the signed-in user's `user_roles.role = 'admin'` before showing database counts. It is read-only in this release.
6. Configure the Supabase Auth Site URL and Redirect URLs to include `https://ontriplao-tech.github.io` and `https://ontriplao-tech.github.io/on-tour-laos/`.


## Supabase connection
1. In Supabase Project Settings → API, copy the Project URL and the public publishable key (or legacy anon key).
2. Replace the two placeholders in `supabase-config.js`.
3. Never use the `service_role` key or any secret key in browser code or GitHub.
4. The public website supports Supabase email/password sign-up and sign-in after configuration.
5. The admin page verifies the signed-in user's `user_roles.role = 'admin'` before showing database counts. It is read-only in this release.
6. Configure the Supabase Auth Site URL and Redirect URLs to include `https://ontriplao-tech.github.io` and `https://ontriplao-tech.github.io/on-tour-laos/`.


## VAYGO operational release
- Public catalog search reads published products from Supabase.
- Signed-in customers can submit pending booking requests and view their own booking history.
- Admin can create, edit, publish and delete products and destinations, review bookings, update booking status, and view customer profiles.
- Run `supabase/booking_rpc.sql` in the Supabase SQL Editor once to enable secure booking requests.
- No payment collection, live supplier inventory, flight ticketing, or automatic confirmation is enabled. These require approved payment/supplier integrations and server-side webhooks.
