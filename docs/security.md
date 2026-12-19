# Security notes

## Current safeguards

- Public signup requests a customer account only; backend auth trigger assigns
  the initial customer role.
- Migration 004 removes client grants to profile role/verification flags,
  order writes, vendor verification status and rider verification status. Vendor
  application submission and order changes are routed through backend functions.
- The browser uses only the Supabase anon key. Service-role and Daraja secrets
  are server-only.
- Database RLS policies are enabled on the core marketplace tables.
- Product and order creation use server-side database functions.
- The updated M-Pesa callback does not treat an incoming callback alone as
  proof of payment; it queries Daraja and calls a service-role-only reconciliation
  function.
- The service worker caches static same-origin application assets, not API
  responses.

## Not production complete

The schema still models a single profile role, has incomplete status transition
validation, and lacks comprehensive immutable audit logs, financial ledger,
rate limiting, MFA enforcement, fraud monitoring and privacy-request workflows.
Payment sandbox behavior has not been exercised in this workspace. The status
query and callback amount are not a substitute for provider settlement
reconciliation.

Never put privileged credentials in `.env` variables prefixed with `VITE_`.
Use an isolated development Supabase project and do not enable live Daraja
credentials without explicit owner approval, Safaricom onboarding and finance
reconciliation procedures.
