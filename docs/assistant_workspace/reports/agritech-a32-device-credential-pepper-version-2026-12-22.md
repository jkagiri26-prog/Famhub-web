# Agritech A3.2 — Device credential pepper key-version resolution

**Date:** 22 December 2026  
**Status:** Repository implementation and SQL draft prepared; production migration and secret configuration not applied.

## Finding

The production `agri_tech_lab.device_credentials` table stores `verifier_hash bytea` and `verifier_algorithm='hmac_sha256'`, but has no pepper key-version column. Read-only production inspection confirmed **zero credential rows**, so no existing verifier needs a version backfill.

## Chosen contract

- Add `verifier_key_version text NOT NULL`, with no default. A credential creator must explicitly select the version used to calculate its verifier.
- Constrain the label to `^[a-z][a-z0-9._-]{0,63}$`.
- Store only the version label in PostgreSQL. Never store the pepper itself in a table, migration, repository, device firmware or logs.
- Keep the 32-byte random pepper in Supabase Edge Function secrets, encoded as 43-character unpadded base64url.
- The initial allowlist is fixed in code: `v1` maps to `AGRI_DEVICE_PEPPER_V1`. A database value cannot select an arbitrary environment variable.
- Missing, malformed and unknown versions fail closed.
- For rotation, add a new allowlisted version and secret; new credentials use it, while old active credentials continue to resolve their original version until explicitly rotated/revoked. Retain old secrets until no active credential references them.

## Repository changes on Assistant_workspace

- `supabase/functions/agri-device-ingest/pepper.ts`: allowlisted environment-backed provider and strict 32-byte base64url decoding.
- `supabase/functions/agri-device-ingest/pepper_test.ts`: Deno tests for allowlisted resolution, arbitrary-version rejection, missing secret and malformed secret.
- `docs/assistant_workspace/sql-drafts/agri-device-credential-pepper-key-version.sql`: additive NOT NULL/no-default schema draft.
- `supabase/tests/agri_tech_lab_device_credential_pepper_key_version_contract_test.sql`: schema contract test.
- Updated `docs/architecture/agritech-a32-secure-device-ingestion-contract.md` with versioning and rotation rules.

## Validation

- Read-only production catalog confirms the existing column inventory, no pepper-version column, and zero credential rows.
- Local Node 22.16 check passed for the 32-byte base64url decoding and version-label format.
- Deno is not installed, so the committed provider tests have not run.
- The SQL contract test has not run because the migration is still a draft.
- No production schema, secret, credential, device record, endpoint or deployment was changed.

## Remaining apply gates

1. Generate the final timestamped migration using `supabase migration new` in the connected development environment; the current execution environment has no Supabase CLI.
2. Run the migration and SQL contract test in a disposable PostgreSQL fixture.
3. Configure `AGRI_DEVICE_PEPPER_V1` as a 32-byte random secret in the Edge Function environment. Do not place its value in Git or SQL.
4. Implement the narrow database credential lookup adapter to map `verifier_key_version` to `verifierKeyVersion` and `verifier_hash` to the expected 64-character hex form.
5. Only after review, apply the additive migration and configure the secret in production. Keep the function entrypoint fail-closed until the transactional gateway is complete.

- Added `credential-row.ts` and `credential-row_test.ts`: a strict mapper from the database snake_case row (including PostgreSQL bytea hex) to the handler's typed credential record. Missing/invalid key versions, malformed verifier bytes and invalid timestamps fail closed.


## Additional database dry-run

The exact additive DDL and its schema assertions were executed in a single explicit `BEGIN … ROLLBACK` transaction against the production schema. The SQL completed without error. A follow-up catalog query confirmed `device_credentials` still has zero rows and `verifier_key_version` is still absent, proving the dry-run left no persistent schema change. This is a production-schema transactional dry-run, not a disposable-cluster test and not a migration application.
