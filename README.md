# SokoLink

SokoLink is a React/Vite/TypeScript starter for a Kenya-focused marketplace with
Supabase authentication and data services.

## Run locally

Requirements: Node.js 24+ and a development Supabase project.

```powershell
npm.cmd install
Copy-Item .env.example .env
# Add the development project's VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY.
npm.cmd run dev
```

Open the localhost URL printed by Vite. If port 5173 is already in use, Vite
selects the next available port.

## Verify and build

```powershell
npm.cmd run build
```

The static production bundle is written to `dist`. Build success validates the
frontend TypeScript and bundling; it does not validate Supabase migrations,
provider credentials, payments or production readiness.

## Deploy to Netlify

1. Push this repository to GitHub and import it in Netlify as an existing
   repository. Netlify reads the build command (`npm run build`), publish
   directory (`dist`) and Node.js 24 version from `netlify.toml`.
2. In the Netlify site's environment-variable settings, set
   `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` to your Supabase project's
   URL and public anon key. These values are embedded in the frontend at build
   time, so trigger a new deploy after changing them.
3. Set the deployed site's URL as the Supabase Authentication site URL and add
   the production URL (and any preview URLs you use) to the allowed redirect
   URLs.
4. Trigger the deploy and verify the site. Netlify hosts the static frontend;
   database migrations and Supabase Edge Functions are deployed separately
   using the Supabase steps below. Never put a Supabase service-role key or
   Daraja credentials in frontend or `VITE_` variables.

## Project guides

- [Setup and current limitations](./SETUP.md)
- [Architecture](./docs/architecture.md)
- [Development roadmap](./docs/development-roadmap.md)
- [Database schema and migration order](./docs/database.md)
- [Android build guide](./docs/android-build.md)
- [API surface](./docs/api.md)
- [Security](./docs/security.md)
- [Privacy checklist](./docs/privacy.md)
- [Test and launch checklist](./docs/launch-checklist.md)

Use a disposable Supabase project for integration tests. Live financial
operations are not approved or enabled by this starter.
