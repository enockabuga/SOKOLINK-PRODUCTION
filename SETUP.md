# SokoLink — marketplace starter

This is the SokoLink Kenya marketplace starter. It includes a React PWA frontend, Supabase/Postgres schema and RLS policies, county directory, role-based screens, transactional order creation, rider claiming, and Daraja STK Push/callback function scaffolds.

## Important status

This source project is **not yet a live deployed service**. You must create and configure your own Supabase and Safaricom Daraja accounts, apply the database migration, set secrets, test sandbox transactions, complete business/legal onboarding and deploy the frontend. Do not accept real customer money until payment reconciliation and operational testing are complete.

## 1. Requirements

- Node.js 20+
- Supabase project
- Safaricom Daraja developer account for M-Pesa
- Hosting account (e.g. Vercel, Netlify or Cloudflare Pages)

## 2. Run locally

```powershell
npm.cmd install
Copy-Item .env.example .env
# Set VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY in .env
npm.cmd run dev
```

The local Vite server prints its URL (normally `http://localhost:5173`). Keep the
terminal open while testing. To create a production build, run
`npm.cmd run build`; the deployable files are written to `dist`.

## 3. Configure Supabase

1. Create a Supabase project.
2. Open SQL Editor and run `supabase/migrations/001_marketplace.sql`.
3. Run `supabase/migrations/002_vendor_product_publishing.sql` to enable secured
   vendor publishing and listing management.
4. Run `supabase/migrations/003_mpesa_reconciliation.sql`. If it fails while
   creating the active-payment unique index, inspect and reconcile duplicate
   initiated attempts rather than deleting payment data.
5. Run `supabase/migrations/004_permissions_and_workflows.sql` to restrict
   role/profile writes, require vendor approval for product changes and validate
   order transitions.
6. Run `supabase/migrations/005_rider_onboarding.sql` to create rider
   applications, normalized role grants and private verification storage.
7. Run `supabase/migrations/006_finance_and_audit.sql` to create append-only
   audit records, balanced ledger primitives and payout request controls.
8. Run migrations `007` through `011` in filename order for RPC privilege
   hardening, RLS recursion fixes, marketplace read grants, multi-vendor checkout
   and vendor fulfillment transitions.
Migration `012` adds delivery pricing, location updates and OTP proof tables.
Migration `013` hardens delivery quote and OTP ownership checks.
9. In Authentication settings, configure email confirmation, the password recovery redirect URL and password policies.
10. Add the project URL and anon key to `.env`.
11. Deploy the frontend after `npm run build`.

### Create vendor and rider roles safely

Public signup intentionally creates **customer** accounts only. Do not trust a client-submitted role. After verifying a business/rider application, an administrator must promote the profile and create the relevant partner profile using the Supabase SQL editor or a secured admin-only server function. Example (replace UUIDs and details):

```sql
update public.profiles set role='vendor', county='Nairobi', town='Westlands'
where id='AUTH_USER_UUID';
insert into public.vendor_profiles(user_id,business_name,category,approval_status)
values('AUTH_USER_UUID','Example Shop','Groceries','pending');
```

For a rider, set role to `rider`, create `rider_profiles`, and keep availability false until identity, licence and vehicle documents are reviewed. Approve only after checks.

To grant the first administrator, use a trusted SQL session:

```sql
update public.profiles set role='admin' where id='YOUR_AUTH_USER_UUID';
```

Never expose the Supabase service-role key to the browser.

## 4. M-Pesa configuration

1. Register and obtain Daraja credentials for the business entity and shortcode.
2. Deploy both Edge Functions:
```bash
supabase functions deploy mpesa-stk
supabase functions deploy mpesa-callback --no-verify-jwt
```
3. Set Edge Function secrets:
```bash
supabase secrets set DARAJA_CONSUMER_KEY=...
supabase secrets set DARAJA_CONSUMER_SECRET=...
supabase secrets set DARAJA_SHORTCODE=...
supabase secrets set DARAJA_PASSKEY=...
supabase secrets set DARAJA_CALLBACK_URL=https://YOUR_PROJECT.supabase.co/functions/v1/mpesa-callback
supabase secrets set DARAJA_ENV=sandbox
```
The callback URL must be publicly reachable over HTTPS. Start with sandbox credentials and Safaricom's approved test values. Switch to production only after Safaricom approval and end-to-end tests.

## 5. Before launch — required work

- Add verified vendor onboarding and approval screens.
- Add county/subcounty/ward/town service-area tables and delivery-zone polygons.
- Add delivery quote engine using distance, weight, time, and partner rates.
- Add server-side vendor order fulfilment workflow for multi-vendor baskets.
- Add proper vendor-specific order views and settlement ledger.
- Add rider GPS updates and dispatch/ETA service.
- Add idempotent payment callback processing, reconciliation jobs, refunds and dispute handling.
- Add SMS/email/push notifications.
- Add audit logs, rate limiting, monitoring, backups and incident response.
- Add privacy policy, terms, vendor/rider agreements, consumer support and regulatory review.
- Pharmacy category requires pharmacy licence verification, prescription workflow where applicable, restricted-medicine controls and qualified pharmacy fulfilment.
- Do not deploy the supplied M-Pesa callback to production until callback verification, idempotent reconciliation, refund handling and sandbox tests are complete.
- Migration `003_mpesa_reconciliation.sql` introduces a server-role-only payment
  reconciliation RPC. Deploy it before the updated callback Edge Function.
- Migration `004_permissions_and_workflows.sql` is required by the updated
  vendor application UI. Apply migrations only after reviewing the schema and
  testing them in a separate development project.

## 6. Operational model

SokoLink is the marketplace/coordination platform. Vendors are responsible for listing accuracy, stock, product quality and fulfilment. Independent logistics partners are responsible for transport and delivery under written service agreements. Define the legal seller, payment collection/settlement, refunds, liability, insurance and tax treatment with Kenyan professional advice before launch.

## 7. Current limitations

- The UI implements customer shopping, vendor product listing, rider job actions and admin county overview.
- The migration provides database tables, county data, RLS and core RPCs.
- The current UI needs follow-up work for full vendor/rider application approval, vendor-specific order management, location capture, real-time GPS, and detailed financial settlement.
- Delivery pricing is currently a default placeholder, not a live distance quote.
- A real production security review and end-to-end test are mandatory.
