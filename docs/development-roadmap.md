# Development roadmap

This is a staged delivery checklist, not a claim that the full specification is
already implemented.

## Phase 1 — foundation

- [x] React, Vite and TypeScript application builds.
- [x] Supabase client uses only public frontend configuration.
- [x] Initial Postgres migrations, RLS, Kenya county seed and order RPCs exist.
- [x] SokoLink branding, Netlify SPA routing, CI build, manifest and static-only
  offline shell are configured.
- [ ] Add database migration testing and automated application tests.
- [ ] Verify the existing project against a disposable Supabase environment.

## Phase 2 — identity and permissions

- [x] Public registration creates customer accounts; admin is not selectable.
- [x] Password-reset email flow is available.
- [x] Migration 004 blocks client-side profile role changes and restricts
  sensitive workflow writes to database functions.
- [x] Rider application submission, admin review and private verification
  storage migration are implemented.
- [x] English and Kiswahili i18n resources and runtime language switching exist.
- [x] Capacitor configuration and Android build instructions are included.
- [x] The native Android project has been generated and web assets synchronized.
- [x] Unit tests and desktop/mobile Playwright smoke tests are configured.
- [x] Append-only audit table, ledger entries, payout requests and review RPC
  scaffolding are included.
- [x] Multi-vendor checkout splits, vendor-specific totals and stock restoration
  RPCs are included.
- [x] Vendor-specific fulfillment status RPC and ready-for-pickup parent transition
  are included.
- [x] Delivery OTP creation, GPS location updates, proof verification and
  rider availability RPCs are included.
- [ ] Replace the single `profiles.role` field with normalized role grants.
- [ ] Add backend-enforced role applications, reviews, history, MFA and session
  management.

## Phase 3 — vendor and rider onboarding

- [x] Vendor application form and admin review RPC exist.
- [ ] Add rider application, private document storage, status history and
  complete application review controls.
- [ ] Ensure vendor approval preserves the customer's customer role.

## Phases 4–9 — marketplace, logistics, finance and administration

- [x] Basic product listing, stock editing, basket, order creation and rider
  claim RPCs exist.
- [ ] Add multi-vendor fulfillment, saved addresses, route-based delivery quotes,
  order transition validation, proof of delivery and tracking.
- [ ] Add audited double-entry ledger, refunds, settlement approval, idempotent
  provider reconciliation, support/disputes and admin permission matrix.

## Phases 10–11 — mobile and launch

- [x] PWA manifest, offline fallback for the app shell and Netlify configuration.
- [ ] Add complete English/Kiswahili translations, Capacitor Android build,
  push notification integration and device testing.
- [ ] Complete security, privacy, sandbox payment, backup/restore and production
  readiness reviews before launch.

## External setup still required

Supabase project and migration deployment, Auth redirect configuration, Daraja
sandbox credentials, Netlify account and domain, legal and tax review, and
authorized payment-provider onboarding. No live collection or disbursement
should be enabled without explicit owner approval.
