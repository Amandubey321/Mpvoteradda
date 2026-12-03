# MP VoterAdda

A privacy-first election analytics SaaS starter for Madhya Pradesh. Stack: React, TypeScript, Vite, Tailwind CSS, Supabase/PostgreSQL and Recharts.

## Current implementation
- Responsive white/navy application shell with English/Hindi UI toggle.
- Supabase email/password sign-in and session handling.
- Organisation, membership, invitation, geography, data source, dataset version, election, aggregate result and audit-log schema.
- Tenant-scoped Row Level Security policies and role checks (`owner`, `admin`, `analyst`, `viewer`).
- Global read-only geography hierarchy with a single Madhya Pradesh state seed. Deeper geographic records are intentionally not invented.
- Dataset provenance display and CSV export.
- Analytics visual shell with explicit empty states until verified official data is imported.

## Run locally
1. Install Node.js 20+ and Supabase CLI.
2. `npm install`
3. Copy `.env.example` to `.env.local` and set `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`.
4. Link your Supabase project and apply migrations: `supabase link --project-ref YOUR_REF && supabase db push`.
5. Run `npm run dev`.

## Supabase setup
- Enable Email auth. For invitation-only onboarding, disable public signups in Supabase Auth and issue invitations only through a trusted server-side Edge Function using the service-role key.
- Apply `supabase/migrations/0001_foundation.sql` and then `supabase/seed/0001_sources.sql`.
- Never expose the service-role key in the browser.
- Create organisations through the `create_organisation(org_name, org_slug)` RPC. This atomically creates the owner membership.
- Add an Edge Function for invitation creation/acceptance. Hash invitation tokens server-side, enforce expiry and email match, then create membership after verified auth. Do not let clients write invitation or membership rows directly.

## Official data ingestion (not enabled by default)
Only ingest datasets whose publication, access terms and format have been confirmed with the relevant authority:
- ECI: https://www.eci.gov.in/
- CEO Madhya Pradesh: https://ceoelection.mp.gov.in/
- MP State Election Commission: https://mplocalelection.mp.gov.in/

The seed file records source portals as provenance references; it does **not** claim an API exists or that a feed is connected. Implement imports as an authenticated Edge Function or controlled admin worker. Each import should store the original source URL, source publication date, retrieval time, checksum, schema version, validation summary, row count and dataset version. Publish only after validation and human approval. Retain prior versions for auditability.

## Geographic hierarchy
`geo_nodes` supports: state → division → district → lok_sabha → assembly → tehsil_block → local_body → ward → polling_station. Official codes and names must be imported from a dated, authoritative master. Geography is global/read-only to authenticated users; imports run through trusted server-side credentials.

## Security notes before production
- Review and test every RLS policy with at least two separate organisations and multiple roles.
- Add rate limiting, MFA for admins, email invitation verification, secure Edge Functions, monitoring and backups.
- Add append-only audit triggers for dataset state changes and membership changes.
- Restrict imported data to aggregate election statistics. Do not ingest elector names, addresses, EPIC numbers, phone numbers or individual-level political preference/profile data.
- The browser uses only the Supabase anon key; service-role credentials must remain server-side.
- Current dashboard metrics are intentionally blank until official aggregate records are validated and published.

## Build
`npm run build`
