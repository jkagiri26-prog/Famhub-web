-- ============================================================================
-- 20261129000001_subscription_contract_foundation
-- ----------------------------------------------------------------------------
-- Foundation for Entity-owned, scoped subscription contracts.
--
-- This migration is additive. It does not alter existing subscription purchase,
-- Finance activation, resolver or UI behaviour.
--
-- Scope:
--   * subscription operation type registry (resolver config, not identity)
--   * subscription contracts and contract/cycle/access links
--   * typed capability catalog and plan entitlements
--   * typed limit metrics and plan limits
--   * capability/plan prerequisite data
--   * server-side usage counter storage
--
-- No plan, pricing, capability or limit rows are seeded here.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- Subscription operation type registry
--
-- This is a subscription resolver/configuration registry. It is NOT an
-- operation identity table. Canonical operation identity remains in the
-- existing domain tables (farm_management.farms, commerce.business_profiles).
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS "system"."subscription_operation_types" (
    "operation_type" text NOT NULL,
    "display_name" text NOT NULL,
    "is_active" boolean NOT NULL DEFAULT true,
    "scope_enabled" boolean NOT NULL DEFAULT true,
    "resolver_key" text NOT NULL,
    "created_at" timestamp with time zone NOT NULL DEFAULT now(),
    "updated_at" timestamp with time zone NOT NULL DEFAULT now(),
    CONSTRAINT "subscription_operation_types_pkey" PRIMARY KEY ("operation_type"),
    CONSTRAINT "subscription_operation_types_key_check"
        CHECK ("operation_type" ~ '^[a-z][a-z0-9_]*$'),
    CONSTRAINT "subscription_operation_types_resolver_key_check"
        CHECK ("resolver_key" = ANY (ARRAY['farm'::text, 'business'::text, 'agrovet'::text]))
);

COMMENT ON TABLE "system"."subscription_operation_types"
    IS 'Subscription resolver configuration for Operation types. Not an Operation identity registry.';
COMMENT ON COLUMN "system"."subscription_operation_types"."resolver_key"
    IS 'Server-side resolver branch for an existing canonical Operation table.';

INSERT INTO "system"."subscription_operation_types" (
    "operation_type", "display_name", "is_active", "scope_enabled", "resolver_key"
) VALUES
    ('farm', 'Farm', true, true, 'farm'),
    ('business', 'Business', true, true, 'business'),
    ('agrovet', 'Agrovet', true, true, 'agrovet')
ON CONFLICT ("operation_type") DO NOTHING;

-- ----------------------------------------------------------------------------
-- Plan metadata required by scoped contracts
-- ----------------------------------------------------------------------------
ALTER TABLE "system"."subscription_plans"
    ADD COLUMN IF NOT EXISTS "plan_kind" text NOT NULL DEFAULT 'base';
ALTER TABLE "system"."subscription_plans"
    ADD COLUMN IF NOT EXISTS "scope_eligibility" text NOT NULL DEFAULT 'both';
ALTER TABLE "system"."subscription_plans"
    ADD COLUMN IF NOT EXISTS "required_base_plan_key" text;

DO $do$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'system.subscription_plans'::regclass
          AND conname = 'subscription_plans_plan_kind_check'
    ) THEN
        ALTER TABLE "system"."subscription_plans"
            ADD CONSTRAINT "subscription_plans_plan_kind_check"
            CHECK ("plan_kind" = ANY (ARRAY['base'::text, 'addon'::text]));
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'system.subscription_plans'::regclass
          AND conname = 'subscription_plans_scope_eligibility_check'
    ) THEN
        ALTER TABLE "system"."subscription_plans"
            ADD CONSTRAINT "subscription_plans_scope_eligibility_check"
            CHECK ("scope_eligibility" = ANY (ARRAY['entity'::text, 'operation'::text, 'both'::text]));
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'system.subscription_plans'::regclass
          AND conname = 'subscription_plans_required_base_plan_key_fkey'
    ) THEN
        ALTER TABLE "system"."subscription_plans"
            ADD CONSTRAINT "subscription_plans_required_base_plan_key_fkey"
            FOREIGN KEY ("required_base_plan_key")
            REFERENCES "system"."subscription_plans" ("plan_key")
            ON DELETE RESTRICT;
    END IF;
END;
$do$;

-- ----------------------------------------------------------------------------
-- Subscription contracts
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS "system"."subscription_contracts" (
    "id" uuid NOT NULL DEFAULT gen_random_uuid(),
    "billing_account_id" uuid NOT NULL,
    "owner_entity_id" uuid NOT NULL,
    "scope_type" text NOT NULL,
    "operation_type" text,
    "operation_id" uuid,
    "user_profile_id" uuid,
    "plan_id" uuid NOT NULL,
    "contract_kind" text NOT NULL DEFAULT 'base',
    "parent_subscription_id" uuid,
    "status" text NOT NULL DEFAULT 'pending',
    "created_by_profile_id" uuid NOT NULL,
    "coverage_snapshot" jsonb NOT NULL DEFAULT '{}'::jsonb,
    "created_at" timestamp with time zone NOT NULL DEFAULT now(),
    "updated_at" timestamp with time zone NOT NULL DEFAULT now(),
    CONSTRAINT "subscription_contracts_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "subscription_contracts_billing_account_id_fkey"
        FOREIGN KEY ("billing_account_id")
        REFERENCES "system"."billing_accounts" ("id") ON DELETE RESTRICT,
    CONSTRAINT "subscription_contracts_owner_entity_id_fkey"
        FOREIGN KEY ("owner_entity_id")
        REFERENCES "core"."entities" ("id") ON DELETE RESTRICT,
    CONSTRAINT "subscription_contracts_operation_type_fkey"
        FOREIGN KEY ("operation_type")
        REFERENCES "system"."subscription_operation_types" ("operation_type") ON DELETE RESTRICT,
    CONSTRAINT "subscription_contracts_user_profile_id_fkey"
        FOREIGN KEY ("user_profile_id")
        REFERENCES "users"."profiles" ("id") ON DELETE RESTRICT,
    CONSTRAINT "subscription_contracts_plan_id_fkey"
        FOREIGN KEY ("plan_id")
        REFERENCES "system"."subscription_plans" ("id") ON DELETE RESTRICT,
    CONSTRAINT "subscription_contracts_parent_subscription_id_fkey"
        FOREIGN KEY ("parent_subscription_id")
        REFERENCES "system"."subscription_contracts" ("id") ON DELETE RESTRICT,
    CONSTRAINT "subscription_contracts_created_by_profile_id_fkey"
        FOREIGN KEY ("created_by_profile_id")
        REFERENCES "users"."profiles" ("id") ON DELETE RESTRICT,
    CONSTRAINT "subscription_contracts_scope_type_check"
        CHECK ("scope_type" = ANY (ARRAY['entity'::text, 'operation'::text, 'user'::text])),
    CONSTRAINT "subscription_contracts_contract_kind_check"
        CHECK ("contract_kind" = ANY (ARRAY['base'::text, 'addon'::text])),
    CONSTRAINT "subscription_contracts_status_check"
        CHECK ("status" = ANY (ARRAY[
            'pending'::text,
            'active'::text,
            'suspended'::text,
            'expired'::text,
            'cancelled'::text,
            'scope_detached'::text,
            'requires_review'::text
        ])),
    CONSTRAINT "subscription_contracts_scope_fields_check"
        CHECK (
            ("scope_type" = 'entity'
             AND "operation_type" IS NULL
             AND "operation_id" IS NULL
             AND "user_profile_id" IS NULL)
            OR
            ("scope_type" = 'operation'
             AND "operation_type" IS NOT NULL
             AND "operation_id" IS NOT NULL
             AND "user_profile_id" IS NULL)
            OR
            ("scope_type" = 'user'
             AND "operation_type" IS NULL
             AND "operation_id" IS NULL
             AND "user_profile_id" IS NOT NULL)
        ),
    CONSTRAINT "subscription_contracts_addon_parent_check"
        CHECK (
            ("contract_kind" = 'base' AND "parent_subscription_id" IS NULL)
            OR
            ("contract_kind" = 'addon' AND "parent_subscription_id" IS NOT NULL)
        ),
    CONSTRAINT "subscription_contracts_parent_not_self_check"
        CHECK ("parent_subscription_id" IS NULL OR "parent_subscription_id" <> "id"),
    CONSTRAINT "subscription_contracts_coverage_snapshot_check"
        CHECK (jsonb_typeof("coverage_snapshot") = 'object')
);

COMMENT ON TABLE "system"."subscription_contracts"
    IS 'Stable Entity-owned subscription contract. Scopes support entity-wide, operation-specific and add-on contracts.';
COMMENT ON COLUMN "system"."subscription_contracts"."owner_entity_id"
    IS 'Entity that owns the subscription and entitlement.';
COMMENT ON COLUMN "system"."subscription_contracts"."created_by_profile_id"
    IS 'Acting manager/profile that created the contract. Not the entitlement owner.';

CREATE UNIQUE INDEX IF NOT EXISTS "subscription_contracts_one_live_entity_base_idx"
    ON "system"."subscription_contracts" ("owner_entity_id")
    WHERE "contract_kind" = 'base'
      AND "scope_type" = 'entity'
      AND "status" = ANY (ARRAY[
          'pending'::text, 'active'::text, 'suspended'::text,
          'requires_review'::text, 'scope_detached'::text
      ]);

CREATE UNIQUE INDEX IF NOT EXISTS "subscription_contracts_one_live_operation_base_idx"
    ON "system"."subscription_contracts" ("owner_entity_id", "operation_type", "operation_id")
    WHERE "contract_kind" = 'base'
      AND "scope_type" = 'operation'
      AND "status" = ANY (ARRAY[
          'pending'::text, 'active'::text, 'suspended'::text,
          'requires_review'::text, 'scope_detached'::text
      ]);

CREATE INDEX IF NOT EXISTS "subscription_contracts_owner_status_idx"
    ON "system"."subscription_contracts" ("owner_entity_id", "status");
CREATE INDEX IF NOT EXISTS "subscription_contracts_operation_idx"
    ON "system"."subscription_contracts" ("owner_entity_id", "operation_type", "operation_id")
    WHERE "operation_id" IS NOT NULL;
CREATE INDEX IF NOT EXISTS "subscription_contracts_parent_idx"
    ON "system"."subscription_contracts" ("parent_subscription_id")
    WHERE "parent_subscription_id" IS NOT NULL;
CREATE INDEX IF NOT EXISTS "subscription_contracts_plan_idx"
    ON "system"."subscription_contracts" ("plan_id");

CREATE OR REPLACE FUNCTION "system"."validate_subscription_contract_parent"()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, system
AS $function$
DECLARE
    v_parent_owner uuid;
    v_parent_kind text;
BEGIN
    IF NEW."contract_kind" <> 'addon' THEN
        RETURN NEW;
    END IF;

    SELECT c."owner_entity_id", c."contract_kind"
      INTO v_parent_owner, v_parent_kind
      FROM "system"."subscription_contracts" AS c
     WHERE c."id" = NEW."parent_subscription_id";

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Add-on parent subscription not found'
            USING ERRCODE = '23503';
    END IF;

    IF v_parent_kind <> 'base' THEN
        RAISE EXCEPTION 'Add-on parent must be a base subscription'
            USING ERRCODE = '23514';
    END IF;

    IF v_parent_owner IS DISTINCT FROM NEW."owner_entity_id" THEN
        RAISE EXCEPTION 'Add-on parent must belong to the same Entity'
            USING ERRCODE = '23514';
    END IF;

    RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION "system"."validate_subscription_contract_parent"()
    FROM PUBLIC, "anon", "authenticated", "service_role";

DROP TRIGGER IF EXISTS "trg_subscription_contracts_parent" ON "system"."subscription_contracts";
CREATE TRIGGER "trg_subscription_contracts_parent"
BEFORE INSERT OR UPDATE ON "system"."subscription_contracts"
FOR EACH ROW EXECUTE FUNCTION "system"."validate_subscription_contract_parent"();

-- ----------------------------------------------------------------------------
-- Capability catalog and plan entitlements
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS "system"."capability_catalog" (
    "capability_key" text NOT NULL,
    "display_name" text NOT NULL,
    "domain" text NOT NULL,
    "description" text,
    "is_active" boolean NOT NULL DEFAULT true,
    "created_at" timestamp with time zone NOT NULL DEFAULT now(),
    "updated_at" timestamp with time zone NOT NULL DEFAULT now(),
    CONSTRAINT "capability_catalog_pkey" PRIMARY KEY ("capability_key"),
    CONSTRAINT "capability_catalog_key_check"
        CHECK ("capability_key" ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$'),
    CONSTRAINT "capability_catalog_domain_check"
        CHECK ("domain" ~ '^[a-z][a-z0-9_]*$')
);

COMMENT ON TABLE "system"."capability_catalog"
    IS 'Canonical subscription capability keys. Operational Capabilities constants are not this catalog.';

CREATE TABLE IF NOT EXISTS "system"."plan_entitlements" (
    "plan_id" uuid NOT NULL,
    "capability_key" text NOT NULL,
    "enabled" boolean NOT NULL DEFAULT true,
    CONSTRAINT "plan_entitlements_pkey" PRIMARY KEY ("plan_id", "capability_key"),
    CONSTRAINT "plan_entitlements_plan_id_fkey"
        FOREIGN KEY ("plan_id")
        REFERENCES "system"."subscription_plans" ("id") ON DELETE CASCADE,
    CONSTRAINT "plan_entitlements_capability_key_fkey"
        FOREIGN KEY ("capability_key")
        REFERENCES "system"."capability_catalog" ("capability_key") ON DELETE RESTRICT
);

CREATE TABLE IF NOT EXISTS "system"."capability_dependencies" (
    "capability_key" text NOT NULL,
    "requires_capability_key" text NOT NULL,
    CONSTRAINT "capability_dependencies_pkey"
        PRIMARY KEY ("capability_key", "requires_capability_key"),
    CONSTRAINT "capability_dependencies_capability_key_fkey"
        FOREIGN KEY ("capability_key")
        REFERENCES "system"."capability_catalog" ("capability_key") ON DELETE CASCADE,
    CONSTRAINT "capability_dependencies_requires_capability_key_fkey"
        FOREIGN KEY ("requires_capability_key")
        REFERENCES "system"."capability_catalog" ("capability_key") ON DELETE CASCADE,
    CONSTRAINT "capability_dependencies_not_self_check"
        CHECK ("capability_key" <> "requires_capability_key")
);

CREATE TABLE IF NOT EXISTS "system"."plan_prerequisites" (
    "plan_id" uuid NOT NULL,
    "requires_capability_key" text NOT NULL,
    CONSTRAINT "plan_prerequisites_pkey"
        PRIMARY KEY ("plan_id", "requires_capability_key"),
    CONSTRAINT "plan_prerequisites_plan_id_fkey"
        FOREIGN KEY ("plan_id")
        REFERENCES "system"."subscription_plans" ("id") ON DELETE CASCADE,
    CONSTRAINT "plan_prerequisites_requires_capability_key_fkey"
        FOREIGN KEY ("requires_capability_key")
        REFERENCES "system"."capability_catalog" ("capability_key") ON DELETE RESTRICT
);

-- ----------------------------------------------------------------------------
-- Typed limit model
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS "system"."limit_metrics" (
    "limit_key" text NOT NULL,
    "display_name" text NOT NULL,
    "default_scope" text NOT NULL,
    "period" text NOT NULL,
    "aggregation" text NOT NULL,
    "is_active" boolean NOT NULL DEFAULT true,
    "created_at" timestamp with time zone NOT NULL DEFAULT now(),
    "updated_at" timestamp with time zone NOT NULL DEFAULT now(),
    CONSTRAINT "limit_metrics_pkey" PRIMARY KEY ("limit_key"),
    CONSTRAINT "limit_metrics_key_check"
        CHECK ("limit_key" ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$'),
    CONSTRAINT "limit_metrics_default_scope_check"
        CHECK ("default_scope" = ANY (ARRAY['entity'::text, 'operation'::text])),
    CONSTRAINT "limit_metrics_period_check"
        CHECK ("period" = ANY (ARRAY[
            'active'::text, 'day'::text, 'month'::text,
            'year'::text, 'lifetime'::text, 'configuration'::text
        ])),
    CONSTRAINT "limit_metrics_aggregation_check"
        CHECK ("aggregation" = ANY (ARRAY[
            'additive'::text, 'max'::text, 'min'::text, 'override'::text
        ]))
);

CREATE TABLE IF NOT EXISTS "system"."plan_limits" (
    "plan_id" uuid NOT NULL,
    "limit_key" text NOT NULL,
    "limit_scope" text NOT NULL,
    "amount" numeric(20,4) NOT NULL,
    "aggregation" text NOT NULL,
    CONSTRAINT "plan_limits_pkey" PRIMARY KEY ("plan_id", "limit_key", "limit_scope"),
    CONSTRAINT "plan_limits_plan_id_fkey"
        FOREIGN KEY ("plan_id")
        REFERENCES "system"."subscription_plans" ("id") ON DELETE CASCADE,
    CONSTRAINT "plan_limits_limit_key_fkey"
        FOREIGN KEY ("limit_key")
        REFERENCES "system"."limit_metrics" ("limit_key") ON DELETE RESTRICT,
    CONSTRAINT "plan_limits_limit_scope_check"
        CHECK ("limit_scope" = ANY (ARRAY['entity'::text, 'operation'::text])),
    CONSTRAINT "plan_limits_amount_check" CHECK ("amount" >= 0),
    CONSTRAINT "plan_limits_aggregation_check"
        CHECK ("aggregation" = ANY (ARRAY[
            'additive'::text, 'max'::text, 'min'::text, 'override'::text
        ]))
);

-- ----------------------------------------------------------------------------
-- Usage counters
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS "system"."subscription_usage_counters" (
    "id" uuid NOT NULL DEFAULT gen_random_uuid(),
    "owner_entity_id" uuid NOT NULL,
    "operation_type" text,
    "operation_id" uuid,
    "limit_key" text NOT NULL,
    "period_start" timestamp with time zone NOT NULL,
    "period_end" timestamp with time zone,
    "used" numeric(20,4) NOT NULL DEFAULT 0,
    "reserved" numeric(20,4) NOT NULL DEFAULT 0,
    "committed" numeric(20,4) NOT NULL DEFAULT 0,
    "updated_at" timestamp with time zone NOT NULL DEFAULT now(),
    CONSTRAINT "subscription_usage_counters_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "subscription_usage_counters_owner_entity_id_fkey"
        FOREIGN KEY ("owner_entity_id")
        REFERENCES "core"."entities" ("id") ON DELETE RESTRICT,
    CONSTRAINT "subscription_usage_counters_operation_type_fkey"
        FOREIGN KEY ("operation_type")
        REFERENCES "system"."subscription_operation_types" ("operation_type") ON DELETE RESTRICT,
    CONSTRAINT "subscription_usage_counters_limit_key_fkey"
        FOREIGN KEY ("limit_key")
        REFERENCES "system"."limit_metrics" ("limit_key") ON DELETE RESTRICT,
    CONSTRAINT "subscription_usage_counters_period_check"
        CHECK ("period_end" IS NULL OR "period_end" >= "period_start"),
    CONSTRAINT "subscription_usage_counters_used_check" CHECK ("used" >= 0),
    CONSTRAINT "subscription_usage_counters_reserved_check" CHECK ("reserved" >= 0),
    CONSTRAINT "subscription_usage_counters_committed_check" CHECK ("committed" >= 0)
);

CREATE UNIQUE INDEX IF NOT EXISTS "subscription_usage_counters_scope_key_idx"
    ON "system"."subscription_usage_counters" (
        "owner_entity_id",
        coalesce("operation_type", ''::text),
        coalesce("operation_id", '00000000-0000-0000-0000-000000000000'::uuid),
        "limit_key",
        "period_start"
    );

-- ----------------------------------------------------------------------------
-- Contract links on existing Finance/access records
-- ----------------------------------------------------------------------------
ALTER TABLE "finance"."subscription_cycles"
    ADD COLUMN IF NOT EXISTS "subscription_id" uuid;
ALTER TABLE "system"."active_subscriptions"
    ADD COLUMN IF NOT EXISTS "subscription_id" uuid;

DO $do$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'finance.subscription_cycles'::regclass
          AND conname = 'subscription_cycles_subscription_id_fkey'
    ) THEN
        ALTER TABLE "finance"."subscription_cycles"
            ADD CONSTRAINT "subscription_cycles_subscription_id_fkey"
            FOREIGN KEY ("subscription_id")
            REFERENCES "system"."subscription_contracts" ("id") ON DELETE RESTRICT;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'system.active_subscriptions'::regclass
          AND conname = 'active_subscriptions_subscription_id_fkey'
    ) THEN
        ALTER TABLE "system"."active_subscriptions"
            ADD CONSTRAINT "active_subscriptions_subscription_id_fkey"
            FOREIGN KEY ("subscription_id")
            REFERENCES "system"."subscription_contracts" ("id") ON DELETE RESTRICT;
    END IF;
END;
$do$;

CREATE INDEX IF NOT EXISTS "subscription_cycles_subscription_idx"
    ON "finance"."subscription_cycles" ("subscription_id")
    WHERE "subscription_id" IS NOT NULL;
CREATE INDEX IF NOT EXISTS "active_subscriptions_subscription_idx"
    ON "system"."active_subscriptions" ("subscription_id")
    WHERE "subscription_id" IS NOT NULL;

-- ----------------------------------------------------------------------------
-- Current subscription contracts
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW "system"."current_subscription_contracts" AS
SELECT
    c."id",
    c."billing_account_id",
    c."owner_entity_id",
    c."scope_type",
    c."operation_type",
    c."operation_id",
    c."user_profile_id",
    c."plan_id",
    p."plan_key",
    p."plan_name",
    p."billing_cycle",
    p."plan_kind",
    p."scope_eligibility",
    c."contract_kind",
    c."parent_subscription_id",
    c."status",
    c."created_by_profile_id",
    c."coverage_snapshot",
    c."created_at",
    c."updated_at",
    a."id" AS "active_subscription_id",
    a."start_date",
    a."end_date"
FROM "system"."subscription_contracts" AS c
JOIN "system"."subscription_plans" AS p
  ON p."id" = c."plan_id"
JOIN "system"."active_subscriptions" AS a
  ON a."subscription_id" = c."id"
WHERE c."status" = 'active'
  AND a."status" = 'active'
  AND a."start_date" <= now()
  AND (a."end_date" IS NULL OR now() < a."end_date");

COMMENT ON VIEW "system"."current_subscription_contracts"
    IS 'Current, Finance-activated subscription contracts. Internal resolver input only.';

-- ----------------------------------------------------------------------------
-- Updated-at triggers
-- ----------------------------------------------------------------------------
DROP TRIGGER IF EXISTS "trg_subscription_operation_types_updated_at"
    ON "system"."subscription_operation_types";
CREATE TRIGGER "trg_subscription_operation_types_updated_at"
BEFORE UPDATE ON "system"."subscription_operation_types"
FOR EACH ROW EXECUTE FUNCTION "system"."update_updated_at_column"();

DROP TRIGGER IF EXISTS "trg_subscription_contracts_updated_at"
    ON "system"."subscription_contracts";
CREATE TRIGGER "trg_subscription_contracts_updated_at"
BEFORE UPDATE ON "system"."subscription_contracts"
FOR EACH ROW EXECUTE FUNCTION "system"."update_updated_at_column"();

DROP TRIGGER IF EXISTS "trg_capability_catalog_updated_at"
    ON "system"."capability_catalog";
CREATE TRIGGER "trg_capability_catalog_updated_at"
BEFORE UPDATE ON "system"."capability_catalog"
FOR EACH ROW EXECUTE FUNCTION "system"."update_updated_at_column"();

DROP TRIGGER IF EXISTS "trg_limit_metrics_updated_at"
    ON "system"."limit_metrics";
CREATE TRIGGER "trg_limit_metrics_updated_at"
BEFORE UPDATE ON "system"."limit_metrics"
FOR EACH ROW EXECUTE FUNCTION "system"."update_updated_at_column"();

-- ----------------------------------------------------------------------------
-- Access control
-- ----------------------------------------------------------------------------
ALTER TABLE "system"."subscription_operation_types" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "system"."subscription_contracts" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "system"."capability_catalog" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "system"."plan_entitlements" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "system"."capability_dependencies" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "system"."plan_prerequisites" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "system"."limit_metrics" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "system"."plan_limits" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "system"."subscription_usage_counters" ENABLE ROW LEVEL SECURITY;

REVOKE ALL PRIVILEGES ON TABLE
    "system"."subscription_operation_types",
    "system"."subscription_contracts",
    "system"."capability_catalog",
    "system"."plan_entitlements",
    "system"."capability_dependencies",
    "system"."plan_prerequisites",
    "system"."limit_metrics",
    "system"."plan_limits",
    "system"."subscription_usage_counters"
FROM PUBLIC, "anon", "authenticated";

REVOKE ALL PRIVILEGES ON TABLE "system"."current_subscription_contracts"
    FROM PUBLIC, "anon", "authenticated";

COMMIT;
