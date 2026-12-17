# Agritech A3.1 and A2.7S - Independent Database Test Results

**Date:** 17 December 2026
**Repository:** `jkagiri26-prog/Famhub-web`
**Branch:** `Assistant_workspace`
**Supabase project reference:** `erbxiqdfjmqnoeyjupru`
**Production database changed:** No
**Hosted database or branch created:** No

## Executive result

**Static source review:** Completed.

**PostgreSQL execution:** BLOCKED.

**PostgREST/Auth integration:** NOT RUN.

**Recommendation:** Do not apply or deploy these migrations until a genuine disposable PostgreSQL/Supabase database is available and both migrations plus both contract tests execute successfully.

No migration or contract SQL was applied to production or to the disposable native stack because the native database never became reachable.

## Environment

The approved environment was a local Supabase native stack named `a31-a27s-test`.

- Runtime: `native`
- Stack ID: `948bc79062baec7caf596cec89b5d2f3d63dac616f5845e4c7271d85434808a4`
- Repository branch context: `Assistant_workspace`
- Project root: `/data/data/com.termux/files/home/projects/Famhub-web`
- PostgreSQL start attempted with `SUPABASE_NATIVE_POSTGRES_USER=postgres`
- Final database readiness: `unavailable`
- Final database, Auth and REST endpoints: unavailable
- Stack cleanup: stopped and destroyed

This was not a production or hosted test environment.

## Files inspected

| File | Static result |
|---|---|
| `supabase/migrations/20261217000001_agri_tech_lab_telemetry_foundation.sql` | Reviewed |
| `supabase/tests/agri_tech_lab_telemetry_foundation_contract_test.sql` | Reviewed |
| `supabase/migrations/20261217000002_agri_tech_lab_rls_baseline_hardening.sql` | Reviewed |
| `supabase/tests/agri_tech_lab_rls_baseline_hardening_contract_test.sql` | Reviewed |

## Commands executed

```text
git fetch origin --prune
git rebase --autostash origin/Assistant_workspace
git status --short --branch
git log -5 --oneline
git ls-tree -r --name-only HEAD

SUPABASE_EXPERIMENTAL_STACK=1 SUPABASE_NATIVE_POSTGRES_USER=postgres \
  supabase stack start --stack a31-a27s-test --runtime native --preparation on-demand

SUPABASE_EXPERIMENTAL_STACK=1 supabase stack list
SUPABASE_EXPERIMENTAL_STACK=1 supabase stack status --stack-id 948bc790 --output-format json
SUPABASE_EXPERIMENTAL_STACK=1 supabase stack logs --stack-id 948bc790

ps -eo pid,user,comm,args
SUPABASE_EXPERIMENTAL_STACK=1 supabase stack destroy --stack-id 948bc790 --yes
```

No SQL file was passed to `psql`, no migration command was run, and no hosted Supabase API call was made.

## Static source findings

### A3.1 migration

**PASS - Transaction boundaries**

- The migration is wrapped in `BEGIN; ... COMMIT;`.
- The preflight and all DDL execute within the same transaction.

**PASS - Preflight dependencies**

The migration checks for:

- `agri_tech_lab.device_registry`
- `agri_tech_lab.device_capabilities`
- `agri_tech_lab.capability_versions`
- `agri_tech_lab.installation_episodes`
- `agri_tech_lab.dataset_registry`

The live catalog reports those prerequisite registries. Runtime existence remains untested.

**PASS - Referential structure**

- Credentials reference `device_registry(id)`.
- Observations reference the existing device registry, installation episode/device composite, device/capability composite, and dataset/device/installation composite.
- Receipts reference the existing device registry and the observation composite key.
- Foreign-key actions use `ON DELETE RESTRICT`, which is consistent with immutable history.

**PASS - Composite uniqueness**

- Installation episodes gain `(id, device_id)` uniqueness.
- Dataset registry gains `(id, originating_device_id, originating_installation_episode_id)` uniqueness.
- These are required for the migration's observation foreign keys.

**PASS - Private-by-default security**

A3.1:

- Enables RLS on all three new tables.
- Creates no policies.
- Revokes table privileges from `PUBLIC`, `anon`, `authenticated`, and `service_role`.
- Revokes direct trigger-function EXECUTE privileges.
- Does not expose schema usage or create ingestion RPCs.

**PASS - Idempotency constraints**

- `(device_id, source_message_id)` is unique for observations.
- `(device_id, source_message_id)` is unique for receipts.
- Receipt acceptance/rejection outcome is constrained by `device_ingestion_receipts_outcome_check`.

**PASS - Payload and metadata constraints**

- 32-byte payload/verifier hashes are enforced.
- Channel and unit identifiers are constrained.
- JSON metadata must be objects with an 8 KB text-size ceiling.
- Numeric values reject the string forms `NaN`, `Infinity`, and `-Infinity`.

**PASS - Credential lifecycle**

The credential trigger is designed to:

- Reject identity, verifier, algorithm, issue-time, expiry and creation-time changes.
- Reject credential deletion.
- Prevent terminal credential reactivation or rewriting.
- Prevent `last_used_at` moving backward.

The source contract test asserts the expiry and terminal-lifecycle clauses.

**BLOCKED - Runtime findings**

The following cannot be claimed from static review:

- SQL parses and executes against PostgreSQL 17.
- Composite foreign keys match live index/constraint structure.
- Duplicate device/message inserts fail as intended.
- Credential lifecycle transitions behave as designed.
- Observation/receipt triggers reject update/delete.
- Rollback restores the database to its prior state.

### A2.7S migration

**PASS - Table target**

The migration lists exactly 34 live Agritech tables. This matches the previously captured live inventory.

**PASS - RLS scope**

- It enables RLS only on the 34 existing tables.
- It does not add policies.
- It does not use `FORCE ROW LEVEL SECURITY`.
- A3.1 already enables RLS on its three new tables.

**PASS - Trigger-function scope**

The migration revokes direct EXECUTE access for exactly the six trigger-only sharing functions identified in the live ACL inspection:

- `guard_sharing_agreement_identity`
- `guard_sharing_version_activation`
- `guard_sharing_version_scope_insert`
- `guard_sharing_version_update`
- `reject_sharing_history_mutation`
- `sync_sharing_agreement_summary`

**PASS - Public and client revocation**

Each function revoke includes `PUBLIC`, `anon`, `authenticated`, and `service_role`.

**BLOCKED - Trigger behavior**

It is not yet proven that PostgreSQL trigger execution remains unaffected after revoking direct function EXECUTE privileges.

**BLOCKED - Existing RPC behavior**

The live sharing RPC signatures are matched in source, but runtime authorization must still be tested.

**Source-condition concern**

The A2.7S migration assumes the live Agritech tables and RPCs already exist and that Agritech client schema/table privileges are absent. Its static contract checks are aligned with the prior live snapshot, but the migration does not itself revoke schema USAGE or table privileges. This is appropriate only if the live environment remains private.

Before deployment, rerun catalog and ACL checks immediately before application rather than relying solely on the earlier snapshot.

## Contract-test review

### A3.1 contract test

The test checks RLS, zero policies, client table privileges, schema usage, direct trigger-function EXECUTE, three trigger definitions, idempotency constraints, lifecycle source guards and consistency foreign keys.

It must run after A3.1 migration execution.

It uses `ROLLBACK`, so it does not mutate application data.

**Not executed:** migration application, contract SQL and runtime insert/update/delete cases.

### A2.7S contract test

The test checks:

- Exactly 34 existing table names.
- RLS enabled and FORCE RLS disabled.
- No policies.
- No direct client table privileges.
- No client schema usage.
- Seven authenticated-only SECURITY DEFINER sharing RPCs.
- Empty/pinned search path for those RPCs.
- Exactly seven authenticated non-trigger RPCs.
- No anon non-trigger function access.
- No direct access to six trigger-only functions.

**Not executed:** migration application or catalog assertions.

**Static defect risk**

The seven-RPC count assertion is correct only if the live Agritech schema genuinely contains exactly seven authenticated non-trigger functions. The prior live catalog report states that this is true. It should be rechecked immediately before A2.7S execution.

## Runtime test status

| Test | Status | Evidence |
|---|---|---|
| Native stack startup | **FAIL/BLOCKED** | Database initialization did not become reachable; readiness and endpoints remained unavailable |
| A3.1 migration execution | **NOT RUN** | No live database |
| A3.1 contract test | **NOT RUN** | No live database |
| New table creation | **NOT RUN** | No live database |
| Foreign-key consistency | **NOT RUN** | No live database |
| Duplicate identifier handling | **NOT RUN** | No live database |
| Payload, metadata and hash constraints | **NOT RUN** | No live database |
| Credential lifecycle runtime guards | **NOT RUN** | No live database |
| Observation/receipt immutability | **NOT RUN** | No live database |
| A3.1 rollback | **NOT RUN** | No live database |
| A2.7S migration execution | **NOT RUN** | No live database |
| A2.7S contract test | **NOT RUN** | No live database |
| All 34 RLS states | **NOT RUN** | No live database |
| Trigger revocation plus trigger execution | **NOT RUN** | No live database |
| Seven sharing RPC authorization paths | **NOT RUN** | No live database |
| PostgREST anon/authenticated access | **NOT RUN** | REST endpoint unavailable |
| Cross-Entity denial | **NOT RUN** | No live database |
| Combined migration execution | **NOT RUN** | No live database |

## PostgreSQL diagnostics

Native stack startup log:

```text
database | --- launch 1 ---
database | supabase-postgres: initializing database in
  /root/.supabase/stacks/948bc790.../data/.../data
```

No PostgreSQL server error, migration error or SQL diagnostic was produced because database initialization never reached a live endpoint.

The stack process exited or remained unavailable. All database/Auth/REST services remained unavailable. The stack was destroyed.

## Security and authorization findings

- A3.1 and A2.7S are designed as private-by-default hardening.
- No direct client table/schema exposure is introduced by the migrations.
- The A2.7S migration does not add broad RLS policies or grants.
- Unauthorized direct execution and trigger behavior remain unverified at runtime.
- Supabase advisor findings remain untested in this isolated environment.

## Migration changes required

No repository migration or test source change was made during this independent test attempt.

Before a future deployment, the source owner should decide whether A2.7S must also explicitly revoke Agritech schema USAGE or table privileges for a defense-in-depth standalone migration. Under the confirmed live baseline, direct privileges are already absent, so no live ACL drift is known.

## Outstanding tests

- Start a genuine supported native, Docker/Podman or hosted disposable Supabase database.
- Rebuild or clone the exact live pre-A3.1/A2.7S schema.
- Execute A3.1 migration, A3.1 contract and runtime constraint tests.
- Execute A2.7S migration, A2.7S contract and trigger tests.
- Execute both migrations in dependency order in a clean database.
- Test direct PostgREST access with anon and authenticated roles.
- Test seven sharing RPCs and cross-Entity denial.
- Recheck all PostgreSQL catalog differences and Supabase advisor findings.

## Independent-review recommendation

**NOT READY for production review or deployment.**

The source files are coherent at static inspection, and no obvious source syntax defect was found in the reviewed text. However, this is not SQL execution evidence. No migration pass, trigger pass, RLS pass, grant pass, rollback pass or API pass can be claimed.
