# SokoLink architecture

## Current structure

```mermaid
flowchart LR
  Browser[React + TypeScript + Vite PWA]
  Auth[Supabase Auth]
  DB[(PostgreSQL + RLS)]
  Storage[Supabase Storage]
  Functions[Supabase Edge Functions]
  Daraja[Safaricom Daraja sandbox]
  Browser --> Auth
  Browser --> DB
  Browser --> Storage
  Browser --> Functions
  Functions --> DB
  Functions --> Daraja
```

The browser uses only the Supabase project URL and publishable anon key. Database
RLS policies are responsible for user-facing access. The service-role key and
Daraja credentials belong only in Supabase Edge Function secrets.

## Intended evolution

Keep one authentication identity and grant customer, vendor, rider and
administrative permissions independently. The current schema still has a single
`profiles.role` enum; replacing that with normalized role assignments and
server-validated applications is a prerequisite to simultaneous roles.

Use database RPCs for atomic inventory and order operations. External payment
callbacks must be reconciled with the provider before changing order payment
state. Delivery quotes must be calculated server-side from configured,
versioned pricing rules and a permitted route provider.

## Deployment boundaries

- Netlify serves only static frontend assets and routes.
- Supabase owns authentication, Postgres, private storage and Edge Functions.
- Daraja access is sandbox-only until merchant approval and explicit owner
  authorization for production.
- The service worker caches the application shell and static assets only; it
  must not cache authenticated API responses or private files.

See [development-roadmap.md](./development-roadmap.md) for phase status and
[database.md](./database.md) for current schema and migration gaps.
