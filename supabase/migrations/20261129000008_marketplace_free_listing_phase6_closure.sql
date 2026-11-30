-- ============================================================================
-- 20261129000008_marketplace_free_listing_phase6_closure.sql
-- ----------------------------------------------------------------------------
-- Phase 6 closure: Marketplace product policy.
--
-- No current subscription contract -> free plan capability + 2 active listings.
-- KSh 100 qualifying subscription -> marketplace.listings with no listing
-- ceiling (paid capability with no plan_limits row = unlimited).
--
-- The free plan is configuration, not a fake subscription contract. The
-- existing canonical plan/entitlement/limit tables and Phase 5 usage engine
-- remain the only authorities.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- Canonical free/default plan and metric mapping
-- ----------------------------------------------------------------------------
ALTER TABLE system.subscription_plans
    ADD COLUMN IF NOT EXISTS is_default_free boolean NOT NULL DEFAULT false;

CREATE UNIQUE INDEX IF NOT EXISTS subscription_plans_default_free_uidx
    ON system.subscription_plans (is_default_free)
    WHERE is_default_free IS TRUE;

ALTER TABLE system.limit_metrics
    ADD COLUMN IF NOT EXISTS capability_key text;

DO $do$
BEGIN
    IF NOT EXISTS (
        SELECT 1
          FROM pg_constraint
         WHERE conrelid = 'system.limit_metrics'::regclass
           AND conname = 'limit_metrics_capability_key_fkey'
    ) THEN
        ALTER TABLE system.limit_metrics
            ADD CONSTRAINT limit_metrics_capability_key_fkey
            FOREIGN KEY (capability_key)
            REFERENCES system.capability_catalog(capability_key)
            ON DELETE RESTRICT;
    END IF;
END;
$do$;

UPDATE system.limit_metrics
   SET capability_key = 'marketplace.listings'
 WHERE limit_key = 'marketplace.listing_count';

DO $seed$
DECLARE
    v_free uuid;
    v_paid uuid;
BEGIN
    INSERT INTO system.subscription_plans(
        plan_key, plan_name, billing_cycle, amount, currency, is_active,
        features_json, plan_kind, scope_eligibility, is_default_free
    )
    VALUES (
        'free-marketplace', 'Marketplace Free', 'once', 0, 'KES', false,
        '{}'::jsonb, 'base', 'entity', true
    )
    ON CONFLICT (plan_key) DO UPDATE
       SET plan_name = EXCLUDED.plan_name,
           billing_cycle = EXCLUDED.billing_cycle,
           amount = EXCLUDED.amount,
           currency = EXCLUDED.currency,
           is_active = EXCLUDED.is_active,
           plan_kind = EXCLUDED.plan_kind,
           scope_eligibility = EXCLUDED.scope_eligibility,
           is_default_free = TRUE
    RETURNING id INTO v_free;

    INSERT INTO system.subscription_plans(
        plan_key, plan_name, billing_cycle, amount, currency, is_active,
        features_json, plan_kind, scope_eligibility, is_default_free
    )
    VALUES (
        'marketplace-unlimited-100', 'Marketplace Unlimited', 'monthly', 100, 'KES', true,
        '{}'::jsonb, 'base', 'entity', false
    )
    ON CONFLICT (plan_key) DO UPDATE
       SET plan_name = EXCLUDED.plan_name,
           billing_cycle = EXCLUDED.billing_cycle,
           amount = EXCLUDED.amount,
           currency = EXCLUDED.currency,
           is_active = EXCLUDED.is_active,
           plan_kind = EXCLUDED.plan_kind,
           scope_eligibility = EXCLUDED.scope_eligibility,
           is_default_free = FALSE
    RETURNING id INTO v_paid;

    INSERT INTO system.plan_entitlements(plan_id, capability_key, enabled)
    VALUES (v_free, 'marketplace.listings', TRUE)
    ON CONFLICT (plan_id, capability_key) DO UPDATE SET enabled = TRUE;

    INSERT INTO system.plan_limits(plan_id, limit_key, limit_scope, amount, aggregation)
    VALUES (v_free, 'marketplace.listing_count', 'entity', 2, 'additive')
    ON CONFLICT (plan_id, limit_key, limit_scope) DO UPDATE
       SET amount = EXCLUDED.amount,
           aggregation = EXCLUDED.aggregation;

    INSERT INTO system.plan_entitlements(plan_id, capability_key, enabled)
    VALUES (v_paid, 'marketplace.listings', TRUE)
    ON CONFLICT (plan_id, capability_key) DO UPDATE SET enabled = TRUE;

    -- KSh 100 grants marketplace.listings with no listing ceiling.
    DELETE FROM system.plan_limits
     WHERE plan_id = v_paid
       AND limit_key = 'marketplace.listing_count';
END;
$seed$;

-- ----------------------------------------------------------------------------
-- Free capability and limit resolution
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."has_entitlement"(
    "p_entity_id" uuid,
    "p_operation_type" text,
    "p_operation_id" uuid,
    "p_capability" text
)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, system, auth
AS $function$
DECLARE
    v_capability text := lower(btrim(coalesce(p_capability, '')));
    v_result jsonb;
BEGIN
    IF v_capability = '' THEN
        RETURN FALSE;
    END IF;

    v_result := "system"."resolve_effective_entitlements"(
        p_entity_id,
        p_operation_type,
        p_operation_id
    );

    IF EXISTS (
        SELECT 1
          FROM jsonb_array_elements_text(
              coalesce(v_result->'effective_capabilities', '[]'::jsonb)
          ) AS x(value)
         WHERE x.value = v_capability
    ) THEN
        RETURN TRUE;
    END IF;

    IF p_operation_type IS NOT NULL THEN
        IF NOT EXISTS (
            SELECT 1
              FROM system.resolve_subscription_operation(
                  p_operation_type, p_operation_id
              ) AS op
             WHERE op.is_eligible IS TRUE
               AND op.owner_entity_id = p_entity_id
        ) THEN
            RETURN FALSE;
        END IF;
    END IF;

    RETURN EXISTS (
        SELECT 1
          FROM system.subscription_plans AS p
         WHERE p.is_default_free IS TRUE
           AND NOT EXISTS (
               SELECT 1
                 FROM system.current_subscription_contracts AS c
                WHERE c.owner_entity_id = p_entity_id
           )
           AND v_capability = ANY (
               ARRAY(
                   SELECT cap.value
                     FROM system.plan_capability_keys(p.id) AS cap(value)
               )
           )
    );
END;
$function$;

REVOKE ALL ON FUNCTION "system"."has_entitlement"(uuid, text, uuid, text)
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "system"."has_entitlement"(uuid, text, uuid, text)
    TO "authenticated";

CREATE OR REPLACE FUNCTION "system"."get_effective_limit"(
    "p_entity_id" uuid,
    "p_operation_type" text,
    "p_operation_id" uuid,
    "p_limit_key" text,
    "p_limit_scope" text
)
RETURNS numeric
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, system, core, users, auth
AS $function$
DECLARE
    v_limit_key text := lower(btrim(coalesce(p_limit_key, '')));
    v_limit_scope text := lower(btrim(coalesce(p_limit_scope, '')));
    v_operation_type text := lower(btrim(coalesce(p_operation_type, '')));
    v_operation_valid boolean := false;
    v_amounts numeric[];
    v_aggregations text[];
    v_result numeric;
BEGIN
    IF p_entity_id IS NULL OR v_limit_key = '' THEN
        RAISE EXCEPTION 'Entity and limit key are required'
            USING ERRCODE = '22023';
    END IF;

    IF v_limit_scope NOT IN ('entity', 'operation') THEN
        RAISE EXCEPTION 'Limit scope must be entity or operation'
            USING ERRCODE = '22023';
    END IF;

    IF (p_operation_type IS NULL) <> (p_operation_id IS NULL) THEN
        RAISE EXCEPTION 'Operation type and id must be provided together'
            USING ERRCODE = '22023';
    END IF;

    IF p_operation_type IS NOT NULL THEN
        SELECT (op."is_eligible" AND op."owner_entity_id" = p_entity_id)
          INTO v_operation_valid
          FROM "system"."resolve_subscription_operation"(
              p_operation_type,
              p_operation_id
          ) AS op;
        v_operation_valid := coalesce(v_operation_valid, false);
    END IF;

    IF v_limit_scope = 'operation' AND v_operation_valid IS NOT TRUE THEN
        RETURN NULL;
    END IF;

    SELECT array_agg(x."amount" ORDER BY x."amount"),
           array_agg(DISTINCT x."aggregation")
      INTO v_amounts, v_aggregations
      FROM (
          SELECT pl."amount", pl."aggregation"
            FROM "system"."current_subscription_contracts" AS c
            JOIN "system"."plan_limits" AS pl
              ON pl."plan_id" = c."plan_id"
            JOIN "system"."limit_metrics" AS lm
              ON lm."limit_key" = pl."limit_key"
             AND lm."is_active" IS TRUE
           WHERE c."owner_entity_id" = p_entity_id
             AND c."scope_type" = 'entity'
             AND c."contract_kind" = 'base'
             AND pl."limit_key" = v_limit_key
             AND pl."limit_scope" = v_limit_scope
             AND (v_limit_scope = 'entity' OR v_operation_valid IS TRUE)

          UNION ALL

          SELECT pl."amount", pl."aggregation"
            FROM "system"."current_subscription_contracts" AS c
            JOIN "system"."plan_limits" AS pl
              ON pl."plan_id" = c."plan_id"
            JOIN "system"."limit_metrics" AS lm
              ON lm."limit_key" = pl."limit_key"
             AND lm."is_active" IS TRUE
           WHERE c."owner_entity_id" = p_entity_id
             AND v_operation_valid IS TRUE
             AND c."scope_type" = 'operation'
             AND c."contract_kind" = 'base'
             AND c."operation_type" = v_operation_type
             AND c."operation_id" = p_operation_id
             AND v_limit_scope = 'operation'
             AND pl."limit_key" = v_limit_key
             AND pl."limit_scope" = 'operation'

          UNION ALL

          SELECT pl."amount", pl."aggregation"
            FROM "system"."current_subscription_contracts" AS c
            JOIN "system"."plan_limits" AS pl
              ON pl."plan_id" = c."plan_id"
            JOIN "system"."limit_metrics" AS lm
              ON lm."limit_key" = pl."limit_key"
             AND lm."is_active" IS TRUE
           WHERE c."owner_entity_id" = p_entity_id
             AND c."scope_type" = 'entity'
             AND c."contract_kind" = 'addon'
             AND c."plan_kind" = 'addon'
             AND c."scope_eligibility" IN ('entity', 'both')
             AND v_limit_scope = 'entity'
             AND EXISTS (
                 SELECT 1
                   FROM "system"."current_subscription_contracts" AS pc
                  WHERE pc."id" = c."parent_subscription_id"
             )
             AND pl."limit_key" = v_limit_key
             AND pl."limit_scope" = 'entity'

          UNION ALL

          SELECT pl."amount", pl."aggregation"
            FROM "system"."current_subscription_contracts" AS c
            JOIN "system"."plan_limits" AS pl
              ON pl."plan_id" = c."plan_id"
            JOIN "system"."limit_metrics" AS lm
              ON lm."limit_key" = pl."limit_key"
             AND lm."is_active" IS TRUE
           WHERE c."owner_entity_id" = p_entity_id
             AND v_operation_valid IS TRUE
             AND c."scope_type" = 'operation'
             AND c."contract_kind" = 'addon'
             AND c."operation_type" = v_operation_type
             AND c."operation_id" = p_operation_id
             AND v_limit_scope = 'operation'
             AND EXISTS (
                 SELECT 1
                   FROM "system"."current_subscription_contracts" AS pc
                  WHERE pc."id" = c."parent_subscription_id"
             )
             AND pl."limit_key" = v_limit_key
             AND pl."limit_scope" = 'operation'
      ) AS x;

    IF v_amounts IS NULL OR coalesce(array_length(v_amounts, 1), 0) = 0 THEN
        -- A paid capability with no configured limit means unlimited/no ceiling.
        IF EXISTS (
            SELECT 1
              FROM system.limit_metrics AS lm
              JOIN system.current_subscription_contracts AS c
                ON c.owner_entity_id = p_entity_id
               AND c.scope_type = 'entity'
               AND c.contract_kind = 'base'
              CROSS JOIN LATERAL system.plan_capability_keys(c.plan_id) AS cap(value)
             WHERE lm.limit_key = v_limit_key
               AND lm.capability_key IS NOT NULL
               AND cap.value = lm.capability_key
        ) THEN
            RETURN NULL;
        END IF;

        -- The free default applies only to an Entity with no current contract.
        IF NOT EXISTS (
            SELECT 1
              FROM system.current_subscription_contracts AS c
             WHERE c.owner_entity_id = p_entity_id
        ) THEN
            SELECT pl.amount
              INTO v_result
              FROM system.subscription_plans AS p
              JOIN system.plan_limits AS pl
                ON pl.plan_id = p.id
             WHERE p.is_default_free IS TRUE
               AND pl.limit_key = v_limit_key
               AND pl.limit_scope = v_limit_scope
             LIMIT 1;
            RETURN v_result;
        END IF;

        RETURN NULL;
    END IF;

    IF coalesce(array_length(v_aggregations, 1), 0) <> 1 THEN
        RAISE EXCEPTION 'Mixed limit aggregation strategies are not supported for %', v_limit_key
            USING ERRCODE = '55000';
    END IF;

    CASE v_aggregations[1]
        WHEN 'additive' THEN
            SELECT sum(x) INTO v_result FROM unnest(v_amounts) AS u(x);
        WHEN 'max' THEN
            SELECT max(x) INTO v_result FROM unnest(v_amounts) AS u(x);
        WHEN 'min' THEN
            SELECT min(x) INTO v_result FROM unnest(v_amounts) AS u(x);
        WHEN 'override' THEN
            RAISE EXCEPTION 'Override limit aggregation requires an approved policy'
                USING ERRCODE = '55000';
        ELSE
            RAISE EXCEPTION 'Unsupported limit aggregation strategy: %', v_aggregations[1]
                USING ERRCODE = '55000';
    END CASE;

    RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION "system"."get_effective_limit"(uuid, text, uuid, text, text)
    FROM PUBLIC, "anon", "authenticated", "service_role";

CREATE OR REPLACE FUNCTION "system"."resolve_subscription_usage_targets"(
    "p_entity_id" uuid,
    "p_operation_type" text,
    "p_operation_id" uuid,
    "p_limit_key" text
)
RETURNS TABLE (
    "limit_scope" text,
    "effective_limit" numeric,
    "period_start" timestamp with time zone,
    "period_end" timestamp with time zone,
    "period" text,
    "period_timezone" text,
    "supports_reservation" boolean,
    "reservation_ttl_seconds" integer
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, system, core, users, auth
AS $function$
DECLARE
    v_operation_type text := nullif(lower(btrim(coalesce(p_operation_type, ''))), '');
    v_limit_key text := nullif(lower(btrim(coalesce(p_limit_key, ''))), '');
    v_metric system.limit_metrics%ROWTYPE;
    v_period record;
    v_limit numeric;
    v_any boolean := false;
    v_operation record;
BEGIN
    IF p_entity_id IS NULL OR v_limit_key IS NULL THEN
        RAISE EXCEPTION 'Entity and limit key are required'
            USING ERRCODE = '22023';
    END IF;

    IF (p_operation_type IS NULL) <> (p_operation_id IS NULL) THEN
        RAISE EXCEPTION 'Operation type and id must be provided together'
            USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_metric
      FROM system.limit_metrics
     WHERE limit_key = v_limit_key
       AND is_active IS TRUE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Unknown or inactive limit metric'
            USING ERRCODE = '22023';
    END IF;

    IF v_metric.period = 'configuration' THEN
        RAISE EXCEPTION 'Configuration limits are not usage-enforceable'
            USING ERRCODE = '22023';
    END IF;

    IF v_operation_type IS NOT NULL THEN
        SELECT * INTO v_operation
          FROM system.resolve_subscription_operation(v_operation_type, p_operation_id);

        IF v_operation.is_eligible IS NOT TRUE
           OR v_operation.owner_entity_id IS DISTINCT FROM p_entity_id THEN
            RAISE EXCEPTION 'Operation is not eligible for this Entity'
                USING ERRCODE = '42501';
        END IF;
    END IF;

    SELECT * INTO v_period
      FROM system.subscription_usage_period(v_limit_key, now());

    v_limit := system.get_effective_limit(
        p_entity_id, v_operation_type, p_operation_id, v_limit_key, 'entity'
    );

    IF v_limit IS NOT NULL THEN
        v_any := true;
        RETURN QUERY
        SELECT 'entity'::text, v_limit, v_period.period_start, v_period.period_end,
               v_period.period, v_period.period_timezone,
               v_period.supports_reservation, v_period.reservation_ttl_seconds;
    END IF;

    IF v_operation_type IS NOT NULL THEN
        v_limit := system.get_effective_limit(
            p_entity_id, v_operation_type, p_operation_id, v_limit_key, 'operation'
        );

        IF v_limit IS NOT NULL THEN
            v_any := true;
            RETURN QUERY
            SELECT 'operation'::text, v_limit, v_period.period_start, v_period.period_end,
                   v_period.period, v_period.period_timezone,
                   v_period.supports_reservation, v_period.reservation_ttl_seconds;
        END IF;
    END IF;

    IF NOT v_any THEN
        RETURN;
    END IF;
END;
$function$;

REVOKE ALL ON FUNCTION "system"."resolve_subscription_usage_targets"(uuid, text, uuid, text)
    FROM PUBLIC, "anon", "authenticated", "service_role";


-- ----------------------------------------------------------------------------
-- Protected listing publication with active-listing capacity
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION marketplace.publish_listing_from_stock(
    p_stock_id uuid,
    p_price_per_unit numeric,
    p_title text DEFAULT NULL,
    p_description text DEFAULT NULL,
    p_images jsonb DEFAULT NULL
)
RETURNS marketplace.listings
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, marketplace, commerce, core, users, system, auth
AS $function$
DECLARE
    v_profile_id uuid;
    v_stock_entity_id uuid;
    v_variant_id uuid;
    v_unit_id uuid;
    v_location_id uuid;
    v_status text;
    v_available numeric;
    v_listing_id uuid := gen_random_uuid();
    v_listing marketplace.listings;
    v_usage jsonb;
    v_usage_group uuid;
    v_listing_idempotency_key text;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication required'
            USING ERRCODE = '42501';
    END IF;

    IF p_stock_id IS NULL THEN
        RAISE EXCEPTION 'stock_id is required'
            USING ERRCODE = '22023';
    END IF;

    IF p_price_per_unit IS NULL OR p_price_per_unit <= 0 THEN
        RAISE EXCEPTION 'price_per_unit must be > 0'
            USING ERRCODE = '22023';
    END IF;

    SELECT p.id
      INTO v_profile_id
      FROM users.profiles AS p
     WHERE p.auth_user_id = auth.uid()
       AND p.is_active IS TRUE
       AND p.account_status = 'active';

    IF v_profile_id IS NULL THEN
        RAISE EXCEPTION 'Active authenticated profile not found'
            USING ERRCODE = '42501';
    END IF;

    SELECT sr.entity_id, sr.variant_id, sr.unit_id, sr.location_id,
           sr.status, sr.quantity
      INTO v_stock_entity_id, v_variant_id, v_unit_id, v_location_id,
           v_status, v_available
      FROM commerce.stock_registry AS sr
     WHERE sr.id = p_stock_id;

    IF v_stock_entity_id IS NULL THEN
        RAISE EXCEPTION 'stock_id not found'
            USING ERRCODE = '22023';
    END IF;

    IF NOT EXISTS (
        SELECT 1
          FROM core.entities AS e
         WHERE e.id = v_stock_entity_id
           AND e.is_active IS TRUE
           AND (
               e.owner_id = v_profile_id
               OR EXISTS (
                   SELECT 1
                     FROM core.entity_members AS em
                    WHERE em.entity_id = e.id
                      AND em.profile_id = v_profile_id
                      AND em.is_active IS TRUE
                      AND em.membership_status = 'active'
                      AND (em.can_sell IS TRUE OR em.can_manage IS TRUE)
               )
           )
    ) THEN
        RAISE EXCEPTION 'Not authorized to publish this stock'
            USING ERRCODE = '42501';
    END IF;

    PERFORM system.assert_entitlement(
        v_stock_entity_id,
        NULL,
        NULL,
        'marketplace.listings'
    );

    IF v_status <> 'active' THEN
        RAISE EXCEPTION 'stock is not active'
            USING ERRCODE = '22023';
    END IF;

    IF COALESCE(v_available, 0) <= 0 THEN
        RAISE EXCEPTION 'stock has no available quantity'
            USING ERRCODE = '22023';
    END IF;

    IF v_location_id IS NULL THEN
        RAISE EXCEPTION 'stock location is required before publishing a listing'
            USING ERRCODE = '22023';
    END IF;

    -- Free and finite paid plans are gauges over current active listings.
    -- Paid plans with no configured ceiling return NULL and skip reconciliation.
    PERFORM marketplace.reconcile_listing_count(v_stock_entity_id, true);

    v_listing_idempotency_key :=
        'marketplace-listing:' || v_profile_id::text || ':' || gen_random_uuid()::text;

    BEGIN
        v_usage := system.reserve_subscription_usage(
            v_stock_entity_id,
            NULL,
            NULL,
            'marketplace.listing_count',
            'marketplace.listings',
            1,
            v_listing_idempotency_key
        );
        v_usage_group := (v_usage->>'group_id')::uuid;
    EXCEPTION
        WHEN SQLSTATE '22023' THEN
            v_usage_group := NULL;
    END;

    CREATE TEMP TABLE IF NOT EXISTS pg_temp.vunio_managed_listing_ids(
        id uuid PRIMARY KEY
    ) ON COMMIT DROP;

    INSERT INTO pg_temp.vunio_managed_listing_ids(id)
    VALUES (v_listing_id);

    INSERT INTO marketplace.listings (
        id, entity_id, stock_id, variant_id, unit_id, location_id,
        title, description, price_per_unit, images
    )
    VALUES (
        v_listing_id, v_stock_entity_id, p_stock_id, v_variant_id,
        v_unit_id, v_location_id, COALESCE(p_title, 'New listing'),
        p_description, p_price_per_unit, COALESCE(p_images, '[]'::jsonb)
    )
    RETURNING * INTO v_listing;

    IF v_usage_group IS NOT NULL THEN
        PERFORM system.commit_subscription_usage_reservation(v_usage_group);
    END IF;

    RETURN v_listing;
END;
$function$;

REVOKE ALL ON FUNCTION marketplace.publish_listing_from_stock(uuid, numeric, text, text, jsonb)
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION marketplace.publish_listing_from_stock(uuid, numeric, text, text, jsonb)
    TO authenticated, service_role;

COMMENT ON FUNCTION marketplace.publish_listing_from_stock(uuid, numeric, text, text, jsonb)
    IS 'Phase 6 protected Marketplace listing publication: RBAC, marketplace.listings entitlement, active-listing capacity (free 2 / paid unlimited), reservation/commit.';

-- ----------------------------------------------------------------------------
-- Active-listing capacity reconciliation
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION marketplace.reconcile_listing_count(
    p_entity_id uuid,
    p_enforce boolean DEFAULT true
)
RETURNS numeric
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, marketplace, system, core, auth
AS $function$
DECLARE
    v_limit numeric;
    v_active numeric;
BEGIN
    IF p_entity_id IS NULL THEN
        RAISE EXCEPTION 'Entity is required'
            USING ERRCODE = '22023';
    END IF;

    PERFORM pg_advisory_xact_lock(
        hashtextextended('marketplace-listing-capacity:' || p_entity_id::text, 0)
    );

    v_limit := system.get_effective_limit(
        p_entity_id, NULL, NULL, 'marketplace.listing_count', 'entity'
    );

    IF v_limit IS NULL THEN
        RETURN NULL;
    END IF;

    SELECT count(*)::numeric
      INTO v_active
      FROM marketplace.listings
     WHERE entity_id = p_entity_id
       AND status = 'active';

    IF p_enforce AND v_active > v_limit THEN
        RAISE EXCEPTION 'Subscription capacity exceeded for limit %', 'marketplace.listing_count'
            USING ERRCODE = 'P0001',
                  DETAIL = jsonb_build_object(
                      'limit_key', 'marketplace.listing_count',
                      'limit_scope', 'entity',
                      'effective_limit', v_limit,
                      'active_listings', v_active
                  )::text;
    END IF;

    BEGIN
        PERFORM system.reconcile_subscription_usage(
            p_entity_id, NULL, NULL, 'marketplace.listing_count',
            'entity', v_active
        );
    EXCEPTION WHEN SQLSTATE '55000' THEN
        IF p_enforce THEN
            RAISE EXCEPTION 'Subscription capacity exceeded for limit %', 'marketplace.listing_count'
                USING ERRCODE = 'P0001',
                      DETAIL = jsonb_build_object(
                          'limit_key', 'marketplace.listing_count',
                          'limit_scope', 'entity',
                          'effective_limit', v_limit,
                          'active_listings', v_active
                      )::text;
        END IF;
    END;

    RETURN v_active;
END;
$function$;

REVOKE ALL ON FUNCTION marketplace.reconcile_listing_count(uuid, boolean)
    FROM PUBLIC, anon, authenticated, service_role;

-- ----------------------------------------------------------------------------
-- Direct-write active-listing capacity guard
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION marketplace.enforce_listing_active_capacity()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, marketplace, system, auth
AS $function$
BEGIN
    IF auth.uid() IS NULL OR COALESCE(auth.role(), '') = 'service_role' THEN
        RETURN NEW;
    END IF;

    IF TG_OP = 'INSERT'
       AND to_regclass('pg_temp.vunio_managed_listing_ids') IS NOT NULL
       AND EXISTS (
           SELECT 1
             FROM pg_temp.vunio_managed_listing_ids AS m
            WHERE m.id = NEW.id
       ) THEN
        RETURN NEW;
    END IF;

    IF TG_OP = 'INSERT' THEN
        IF NEW.status = 'active' THEN
            PERFORM marketplace.reconcile_listing_count(NEW.entity_id, true);
        END IF;
        RETURN NEW;
    END IF;

    IF TG_OP = 'UPDATE' THEN
        IF NEW.entity_id IS DISTINCT FROM OLD.entity_id THEN
            PERFORM marketplace.reconcile_listing_count(OLD.entity_id, false);
        END IF;

        IF NEW.status = 'active'
           AND (OLD.status IS DISTINCT FROM 'active'
                OR NEW.entity_id IS DISTINCT FROM OLD.entity_id) THEN
            PERFORM marketplace.reconcile_listing_count(NEW.entity_id, true);
        ELSIF NEW.status IS DISTINCT FROM 'active'
              AND OLD.status = 'active'
              AND NEW.entity_id IS NOT DISTINCT FROM OLD.entity_id THEN
            PERFORM marketplace.reconcile_listing_count(NEW.entity_id, false);
        END IF;

        RETURN NEW;
    END IF;

    RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION marketplace.enforce_listing_active_capacity()
    FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS trg_enforce_listing_active_capacity ON marketplace.listings;

CREATE TRIGGER trg_enforce_listing_active_capacity
    AFTER INSERT OR UPDATE OF status, entity_id
    ON marketplace.listings
    FOR EACH ROW
    EXECUTE FUNCTION marketplace.enforce_listing_active_capacity();

COMMENT ON FUNCTION marketplace.enforce_listing_active_capacity()
    IS 'Phase 6 closure direct-write capacity guard: active-listing gauge enforcement for authenticated writes; canonical RPC manages its own reservation.';

COMMIT;
