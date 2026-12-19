# Database overview

## Current entity relationship diagram

```mermaid
erDiagram
  AUTH_USERS ||--|| PROFILES : identifies
  COUNTIES ||--o{ PROFILES : locates
  PROFILES ||--o| VENDOR_PROFILES : may_have
  PROFILES ||--o| RIDER_PROFILES : may_have
  PROFILES ||--o{ VENDOR_APPLICATIONS : submits
  VENDOR_PROFILES ||--o{ PRODUCTS : lists
  COUNTIES ||--o{ PRODUCTS : serves
  PROFILES ||--o{ ORDERS : customer
  PROFILES o|--o{ ORDERS : rider
  ORDERS ||--|{ ORDER_ITEMS : contains
  PRODUCTS ||--o{ ORDER_ITEMS : purchased_as
  VENDOR_PROFILES ||--o{ ORDER_ITEMS : fulfills
  ORDERS ||--o{ PAYMENTS : paid_by
  ORDERS ||--o{ DELIVERY_EVENTS : tracks
```

## Migrations

Apply migrations in filename order to a new Supabase project:

1. `supabase/migrations/001_marketplace.sql`
2. `supabase/migrations/002_vendor_product_publishing.sql`
3. `supabase/migrations/003_mpesa_reconciliation.sql`
4. `supabase/migrations/004_permissions_and_workflows.sql`
5. `supabase/migrations/005_rider_onboarding.sql`
6. `supabase/migrations/006_finance_and_audit.sql`
7. `supabase/migrations/007_rpc_privilege_hardening.sql`
8. `supabase/migrations/008_rls_policy_recursion_fix.sql`
9. `supabase/migrations/009_marketplace_read_grants.sql`
10. `supabase/migrations/010_multivendor_checkout.sql`
11. `supabase/migrations/011_vendor_order_fulfillment.sql`
12. `supabase/migrations/012_delivery_proof_tracking.sql`
13. `supabase/migrations/013_delivery_security_hardening.sql`
14. `supabase/migrations/014_rider_availability.sql`
6. `supabase/migrations/006_finance_and_audit.sql`

The schema includes `profiles`, roles represented by a single profile enum,
vendor/rider profiles and vendor applications, counties, products, orders,
items, payments, delivery events and platform settings. Important transactional
operations are database functions (`create_marketplace_order`,
`claim_delivery`, `submit_vendor_application`, `review_vendor_application`,
`reconcile_mpesa_payment`).

## Known gaps before production

The requested normalized `user_roles`, permission matrix, rider applications,
application history, private verification documents, saved addresses, stock
reservations, vendor-specific orders, delivery quotes, audit log, fraud queue,
double-entry ledger, refunds and settlement records are not yet present.
Migration 002's schema is incremental and should be tested on a disposable
project before applying it anywhere containing production data.

Never edit or delete posted financial records in place. Financial corrections
must use audited compensating entries when the ledger is introduced.
