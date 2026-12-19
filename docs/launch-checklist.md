# Test and launch checklist

## Local frontend

1. Install Node.js 20 or newer.
2. Copy `.env.example` to `.env` and set `VITE_SUPABASE_URL` plus
   `VITE_SUPABASE_ANON_KEY` from the intended development Supabase project.
3. Run `npm.cmd install`, then `npm.cmd run build`.
4. Start `npm.cmd run dev` and open the local URL printed by Vite.
5. Test customer signup, email verification, sign-in, password recovery, product
   browsing, basket totals, order creation, profile editing and sign-out.

Use only a disposable development Supabase project for these tests. Do not use
the production project for destructive or payment tests.

## Supabase sandbox

- Apply migrations in order to a fresh project and verify RLS under separate
  customer, vendor, rider and admin accounts.
- Apply migration `003_mpesa_reconciliation.sql` before deploying the updated
  M-Pesa callback Edge Function.
- Apply migration `004_permissions_and_workflows.sql` before testing vendor
  applications and order-status operations.
- Apply migration `005_rider_onboarding.sql` before testing rider applications,
  role grants and private verification uploads.
- Apply migration `006_finance_and_audit.sql` before testing ledger posting and
  payout review. Ledger/payout changes remain blocked until a
  finance-administrator review and external settlement provider are configured.
- Configure Auth redirect URLs for localhost and the intended preview hostname.
- Create private verification-document storage before uploading identity files.
- Set Daraja sandbox secrets only through Supabase secrets management.
- Test duplicate, delayed, failed and incorrect-amount payment callbacks before
  accepting any real payments.

## Netlify

- Connect the repository, use `npm run build` and publish `dist`.
- Set the public `VITE_*` Supabase variables in the Netlify environment.
- Deploy a preview first; confirm SPA route fallback and Auth redirects.
- Configure custom domain and HTTPS after the preview is verified.

## Production go/no-go

Production launch is blocked until server-side payment reconciliation, complete
role/RLS review, audit and financial controls, backup restoration test, incident
response, accessibility and mobile testing, privacy/legal review, ODPC and
processor obligations, merchant approval, and owner authorization are complete.
Do not treat a successful frontend build as proof of backend or payment
readiness.
