# Marketplace and Agri Connect deletion migration reconciliation — 19 December 2026

**Status:** One missing migration source recovered exactly; two existing sources verified; one production migration-history anomaly documented  
**Repository:** `jkagiri26-prog/Famhub-web`  
**Production Supabase project:** `erbxiqdfjmqnoeyjupru`  
**Release branch:** `release/reconcile-discussion-delete-guard-2026-12-19`

## Executive result

The Marketplace listing-deletion migration (20261210000001) and Agri Connect discussion soft-delete migration (20261210000002) are already present on `main`; they were not duplicated. Their corresponding live database objects and RPC permissions were checked.

The third migration (20261210000003, production name `agri_connect_discussion_delete_guard`) was applied in production but its source file was absent from `main`. The workspace contained a reconstructed variant under a different filename. Rather than treating that reconstruction as the original, the canonical source file was rebuilt from the exact SQL statement stored in production migration history. The SQL statement was compared byte-for-byte through PostgreSQL text equality and MD5.

A clean main-based release branch now contains only the recovered migration and a read-only catalog contract test. A draft PR is to be opened for review. No production changes were made and no migration was reapplied.

## Migration-by-migration findings

### 20261210000001 — Marketplace listing deletion

- Source file already exists on `main`: `supabase/migrations/20261210000001_marketplace_listing_deletion.sql`.
- Production migration history contains the version, but its `name` is NULL and its `statements` array is empty. This is a migration-history anomaly; it prevents an exact source-to-history comparison.
- Live catalog checks confirmed:
  - `marketplace.listings.deleted_at` exists as nullable `timestamptz`.
  - `deleted_by_profile_id` exists as nullable UUID.
  - `listings_not_deleted_read` is a RESTRICTIVE SELECT policy for anon and authenticated.
  - `listings_prevent_deleted_mutation` trigger exists and is enabled.
  - `marketplace.delete_listing(uuid)` exists; authenticated and service_role can execute it, while anon and PUBLIC cannot.
- These checks establish expected live objects and access posture, but do not prove the empty production migration record was originally applied from the checked-in file. Do not attempt to repair or reapply this migration as part of this source-reconciliation PR.

### 20261210000002 — Agri Connect discussion soft delete

- Source file already exists on `main`: `supabase/migrations/20261210000002_agri_connect_discussion_soft_delete.sql`.
- Production history names it `agri_connect_discussion_soft_delete` and contains six statements (transaction delimiters, function, schema usage grant, function revokes/grants, commit).
- Live function definition is present and matches the expected author-only soft-delete behavior.
- Live ACL checks: authenticated can execute; anon and PUBLIC cannot. Authenticated has schema USAGE on `agri_connect`.
- No duplicate migration source was added.

### 20261210000003 — Agri Connect discussion delete guard

- Production history names it `agri_connect_discussion_delete_guard` and contains three statements.
- The live `agri_connect.guard_discussion_content_update()` function and its enabled trigger on `agri_connect.discussions` exist.
- The recovered migration source uses the production's stored statement, not the workspace's reconstructed file. Exact comparison:
  - Production statement length: 3,103 characters.
  - Recovered source statement length: 3,103 characters.
  - MD5 on both sides: `d636c6cde254a0a958f8902fc923e919`.
  - PostgreSQL text equality: `true`.
- Canonical source filename matches the production migration name:
  `supabase/migrations/20261210000003_agri_connect_discussion_delete_guard.sql`.

## Release branch contents

Based on main commit `ed29cfb1282b00640ce7f7b06b0d5200e0ee6ffd`, the branch contains exactly two added files:

1. `supabase/migrations/20261210000003_agri_connect_discussion_delete_guard.sql` — recovered from the exact production-recorded statement.
2. `supabase/tests/agri_connect_discussion_delete_guard_contract_test.sql` — read-only catalog contract assertions for the guard function and enabled trigger.

The test file has not yet been executed in a disposable PostgreSQL environment. Equivalent live catalog checks were performed read-only against production; this is not a substitute for running the test in CI or a disposable database.

## Safety boundary

- No production SQL was executed or changed.
- No migration was reapplied.
- No Marketplace listings, discussion records, media, reactions, views, orders, stock, Finance or reputation data were modified.
- Main remains unchanged by this reconciliation branch.
- The migration-history anomaly for version 20261210000001 is documented for separate investigation; do not repair it by applying the SQL again.

**Report path:** `docs/assistant_workspace/reports/marketplace-agri-connect-deletion-migration-reconciliation-2026-12-19.md`
