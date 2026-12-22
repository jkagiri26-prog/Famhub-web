# Agritech A3.2 — Device credential pepper key-version release

**Date:** 22 December 2026  
**Status:** Additive production migration applied; repository migration and contract test released to `main`. Pepper secret, credential issuance and endpoint activation remain intentionally pending.

## Production change

Applied Supabase migration `20261222064400_agri_device_credential_pepper_key_version` to project `erbxiqdfjmqnoeyjupru`.

The migration adds `agri_tech_lab.device_credentials.verifier_key_version text NOT NULL`, with no default, plus a check constraint accepting only labels matching `^[a-z][a-z0-9._-]{0,63}$`. The column comment makes clear that the value is a non-secret identifier for the server-held pepper used to calculate `verifier_hash`.

Before application, production inspection confirmed zero credential rows and no existing version column. Therefore no backfill, credential rotation or data rewrite was required.

## Verification

- Post-migration catalog query confirmed the column exists and is `NOT NULL`.
- The column has no default.
- The expected format constraint is present.
- The schema contract test ran successfully against the production schema inside an explicit `BEGIN … ROLLBACK` transaction; it returned no exceptions and made no data changes.
- Production still contains zero device credential rows.

This is a production schema-contract verification, not a disposable PostgreSQL cluster test. Deno provider/handler tests remain unrun because Deno is unavailable in the execution environment.

## Repository release

The matching timestamped migration and SQL schema contract test are included in this release. The Supabase MCP migration operation generated version `20261222064400`; the repository migration filename uses that exact version and the same DDL. The connected execution environment did not have the Supabase CLI, so `supabase migration new` could not be used here.

## Security and activation boundary

- No pepper value was generated, stored or configured.
- No credential was issued or changed.
- No device or telemetry data was inserted.
- No Edge Function was deployed or activated; the ingestion entrypoint remains fail-closed.
- The initial explicit mapping remains `v1` → `AGRI_DEVICE_PEPPER_V1`, with a 32-byte cryptographically random pepper held only as an Edge Function secret. Do not place the secret in Git, SQL, database rows, device firmware or logs.
- The credential lookup adapter and transactional ingestion gateway remain incomplete. The new column alone does not enable ingestion.

## Next Agritech work

Continue A3.2 with the strict credential-row mapper and pepper provider already prepared on `Assistant_workspace`, then implement the narrow server-side credential lookup and transactional ingestion gateway. Keep the HTTP endpoint fail-closed until all authoritative device, installation, capability, dataset, rights and retention checks are wired. Do not issue credentials or deploy an active ingestion path yet.

**Report path:** `docs/assistant_workspace/reports/agritech-a32-device-credential-pepper-version-release-2026-12-22.md`
