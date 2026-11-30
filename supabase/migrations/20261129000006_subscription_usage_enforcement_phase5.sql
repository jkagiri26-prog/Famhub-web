-- ============================================================================
-- 20261129000006_subscription_usage_enforcement_phase5
-- ----------------------------------------------------------------------------
-- Phase 5: server-side usage enforcement, reservation and capacity.
--
-- Extends the existing subscription usage counter model; does not create a
-- second limit resolver or a duplicate usage-counter table.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- Data-driven usage metadata
-- ----------------------------------------------------------------------------
ALTER TABLE "system"."limit_metrics"
    ADD COLUMN IF NOT EXISTS "supports_reservation" boolean NOT NULL DEFAULT false;
ALTER TABLE "system"."limit_metrics"
    ADD COLUMN IF NOT EXISTS "reservation_ttl_seconds" integer;
ALTER TABLE "system"."limit_metrics"
    ADD COLUMN IF NOT EXISTS "period_timezone" text NOT NULL DEFAULT 'Africa/Nairobi';

DO $do$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'system.limit_metrics'::regclass
          AND conname = 'limit_metrics_reservation_ttl_check'
    ) THEN
        ALTER TABLE "system"."limit_metrics"
            ADD CONSTRAINT "limit_metrics_reservation_ttl_check"
            CHECK ("reservation_ttl_seconds" IS NULL OR "reservation_ttl_seconds" > 0);
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'system.limit_metrics'::regclass
          AND conname = 'limit_metrics_period_timezone_check'
    ) THEN
        ALTER TABLE "system"."limit_metrics"
            ADD CONSTRAINT "limit_metrics_period_timezone_check"
            CHECK (length(btrim("period_timezone")) > 0);
    END IF;
END;
$do$;

COMMENT ON COLUMN "system"."limit_metrics"."supports_reservation"
    IS 'True when protected writes must reserve capacity before commit.';
COMMENT ON COLUMN "system"."limit_metrics"."reservation_ttl_seconds"
    IS 'Optional reservation lifetime. NULL means no automatic expiry.';
COMMENT ON COLUMN "system"."limit_metrics"."period_timezone"
    IS 'Business timezone used to derive day/month/year periods.';

-- ----------------------------------------------------------------------------
-- Reservation / usage-operation ledger
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS "system"."subscription_usage_reservations" (
    "id" uuid NOT NULL DEFAULT gen_random_uuid(),
    "group_id" uuid NOT NULL,
    "counter_id" uuid NOT NULL,
    "owner_entity_id" uuid NOT NULL,
    "operation_type" text,
    "operation_id" uuid,
    "limit_key" text NOT NULL,
    "amount" numeric(20,4) NOT NULL,
    "status" text NOT NULL DEFAULT 'reserved',
    "idempotency_key" text NOT NULL,
    "created_by_profile_id" uuid,
    "created_at" timestamp with time zone NOT NULL DEFAULT now(),
    "expires_at" timestamp with time zone,
    "committed_at" timestamp with time zone,
    "released_at" timestamp with time zone,
    "metadata" jsonb NOT NULL DEFAULT '{}'::jsonb,
    CONSTRAINT "subscription_usage_reservations_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "subscription_usage_reservations_counter_id_fkey"
        FOREIGN KEY ("counter_id")
        REFERENCES "system"."subscription_usage_counters" ("id") ON DELETE RESTRICT,
    CONSTRAINT "subscription_usage_reservations_owner_entity_id_fkey"
        FOREIGN KEY ("owner_entity_id")
        REFERENCES "core"."entities" ("id") ON DELETE RESTRICT,
    CONSTRAINT "subscription_usage_reservations_operation_type_fkey"
        FOREIGN KEY ("operation_type")
        REFERENCES "system"."subscription_operation_types" ("operation_type") ON DELETE RESTRICT,
    CONSTRAINT "subscription_usage_reservations_limit_key_fkey"
        FOREIGN KEY ("limit_key")
        REFERENCES "system"."limit_metrics" ("limit_key") ON DELETE RESTRICT,
    CONSTRAINT "subscription_usage_reservations_created_by_profile_id_fkey"
        FOREIGN KEY ("created_by_profile_id")
        REFERENCES "users"."profiles" ("id") ON DELETE RESTRICT,
    CONSTRAINT "subscription_usage_reservations_amount_check" CHECK ("amount" > 0),
    CONSTRAINT "subscription_usage_reservations_status_check"
        CHECK ("status" = ANY (ARRAY['reserved'::text, 'committed'::text, 'released'::text, 'expired'::text])),
    CONSTRAINT "subscription_usage_reservations_idempotency_key_check"
        CHECK (length(btrim("idempotency_key")) > 0),
    CONSTRAINT "subscription_usage_reservations_operation_pair_check"
        CHECK (
            ("operation_type" IS NULL AND "operation_id" IS NULL)
            OR ("operation_type" IS NOT NULL AND "operation_id" IS NOT NULL)
        ),
    CONSTRAINT "subscription_usage_reservations_status_timestamps_check"
        CHECK (
            ("status" = 'reserved' AND "committed_at" IS NULL AND "released_at" IS NULL)
            OR ("status" = 'committed' AND "committed_at" IS NOT NULL AND "released_at" IS NULL)
            OR ("status" IN ('released', 'expired') AND "released_at" IS NOT NULL AND "committed_at" IS NULL)
        ),
    CONSTRAINT "subscription_usage_reservations_metadata_check"
        CHECK (jsonb_typeof("metadata") = 'object')
);

CREATE UNIQUE INDEX IF NOT EXISTS "subscription_usage_reservations_group_counter_key"
    ON "system"."subscription_usage_reservations" ("group_id", "counter_id");

CREATE UNIQUE INDEX IF NOT EXISTS "subscription_usage_reservations_idempotency_key"
    ON "system"."subscription_usage_reservations" (
        "owner_entity_id",
        coalesce("operation_type", ''::text),
        coalesce("operation_id", '00000000-0000-0000-0000-000000000000'::uuid),
        "limit_key",
        "idempotency_key",
        "counter_id"
    );

CREATE INDEX IF NOT EXISTS "subscription_usage_reservations_group_status_idx"
    ON "system"."subscription_usage_reservations" ("group_id", "status");
CREATE INDEX IF NOT EXISTS "subscription_usage_reservations_counter_status_idx"
    ON "system"."subscription_usage_reservations" ("counter_id", "status");
CREATE INDEX IF NOT EXISTS "subscription_usage_reservations_expiry_idx"
    ON "system"."subscription_usage_reservations" ("expires_at")
    WHERE "status" = 'reserved' AND "expires_at" IS NOT NULL;

ALTER TABLE "system"."subscription_usage_reservations" ENABLE ROW LEVEL SECURITY;
REVOKE ALL PRIVILEGES ON TABLE "system"."subscription_usage_reservations"
    FROM PUBLIC, "anon", "authenticated";

-- ----------------------------------------------------------------------------
-- Period derivation
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."subscription_usage_period"(
    "p_limit_key" text,
    "p_at" timestamp with time zone DEFAULT now()
)
RETURNS TABLE (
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
SET search_path = pg_catalog, system
AS $function$
DECLARE
    v_metric system.limit_metrics%ROWTYPE;
    v_tz text;
    v_local_start timestamp;
    v_start timestamp with time zone;
    v_end timestamp with time zone;
BEGIN
    SELECT * INTO v_metric
      FROM system.limit_metrics
     WHERE limit_key = lower(btrim(coalesce(p_limit_key, '')))
       AND is_active IS TRUE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Unknown or inactive limit metric'
            USING ERRCODE = '22023';
    END IF;

    IF v_metric.period = 'configuration' THEN
        RAISE EXCEPTION 'Configuration limits are not usage-enforceable'
            USING ERRCODE = '22023';
    END IF;

    v_tz := coalesce(nullif(btrim(v_metric.period_timezone), ''), 'Africa/Nairobi');

    IF v_metric.period IN ('active', 'lifetime') THEN
        v_start := '1970-01-01 00:00:00+00'::timestamp with time zone;
        v_end := NULL;
    ELSE
        v_local_start := date_trunc(v_metric.period, p_at AT TIME ZONE v_tz);
        v_start := v_local_start AT TIME ZONE v_tz;
        v_end := (
            v_local_start + CASE v_metric.period
                WHEN 'day' THEN interval '1 day'
                WHEN 'month' THEN interval '1 month'
                WHEN 'year' THEN interval '1 year'
            END
        ) AT TIME ZONE v_tz;
    END IF;

    RETURN QUERY
    SELECT v_start, v_end, v_metric.period, v_tz,
           v_metric.supports_reservation, v_metric.reservation_ttl_seconds;
END;
$function$;

REVOKE ALL ON FUNCTION "system"."subscription_usage_period"(text, timestamp with time zone)
    FROM PUBLIC, "anon", "authenticated", "service_role";

-- ----------------------------------------------------------------------------
-- Actor/entity authorization helpers
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."assert_subscription_usage_member"(
    "p_entity_id" uuid
)
RETURNS uuid
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, system, core, users, auth
AS $function$
DECLARE
    v_profile_id uuid;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication required'
            USING ERRCODE = '42501';
    END IF;

    SELECT p.id INTO v_profile_id
      FROM users.profiles AS p
     WHERE p.auth_user_id = auth.uid()
       AND p.is_active IS TRUE
       AND p.account_status = 'active';

    IF v_profile_id IS NULL THEN
        RAISE EXCEPTION 'Active authenticated profile not found'
            USING ERRCODE = '42501';
    END IF;

    IF NOT EXISTS (
        SELECT 1
          FROM core.entities AS e
         WHERE e.id = p_entity_id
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
               )
           )
    ) THEN
        RAISE EXCEPTION 'Caller cannot use Entity usage'
            USING ERRCODE = '42501';
    END IF;

    RETURN v_profile_id;
END;
$function$;

REVOKE ALL ON FUNCTION "system"."assert_subscription_usage_member"(uuid)
    FROM PUBLIC, "anon", "authenticated", "service_role";

CREATE OR REPLACE FUNCTION "system"."assert_subscription_usage_actor"(
    "p_entity_id" uuid,
    "p_operation_type" text,
    "p_operation_id" uuid,
    "p_capability" text,
    "p_required_permission" text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, system, core, users, auth
AS $function$
DECLARE
    v_profile_id uuid;
    v_capability text := lower(btrim(coalesce(p_capability, '')));
    v_permission text := nullif(btrim(coalesce(p_required_permission, '')), '');
BEGIN
    v_profile_id := system.assert_subscription_usage_member(p_entity_id);

    IF v_capability = '' THEN
        RAISE EXCEPTION 'Subscription capability is required'
            USING ERRCODE = '22023';
    END IF;

    IF NOT system.has_entitlement(
        p_entity_id,
        p_operation_type,
        p_operation_id,
        v_capability
    ) THEN
        RAISE EXCEPTION 'Required subscription entitlement is not available'
            USING ERRCODE = '42501';
    END IF;

    IF v_permission IS NOT NULL AND NOT core.has_permission(v_permission) THEN
        RAISE EXCEPTION 'Required permission is not available'
            USING ERRCODE = '42501';
    END IF;

    RETURN v_profile_id;
END;
$function$;

REVOKE ALL ON FUNCTION "system"."assert_subscription_usage_actor"(uuid, text, uuid, text, text)
    FROM PUBLIC, "anon", "authenticated", "service_role";

-- ----------------------------------------------------------------------------
-- Usage target resolution
-- ----------------------------------------------------------------------------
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
        RAISE EXCEPTION 'No effective subscription limit is available'
            USING ERRCODE = '22023';
    END IF;
END;
$function$;

REVOKE ALL ON FUNCTION "system"."resolve_subscription_usage_targets"(uuid, text, uuid, text)
    FROM PUBLIC, "anon", "authenticated", "service_role";

-- ----------------------------------------------------------------------------
-- Counter creation and lookup
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."ensure_subscription_usage_counter"(
    "p_owner_entity_id" uuid,
    "p_limit_scope" text,
    "p_operation_type" text,
    "p_operation_id" uuid,
    "p_limit_key" text,
    "p_period_start" timestamp with time zone,
    "p_period_end" timestamp with time zone
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, system, core
AS $function$
DECLARE
    v_scope text := lower(btrim(coalesce(p_limit_scope, '')));
    v_operation_type text := nullif(lower(btrim(coalesce(p_operation_type, ''))), '');
    v_operation_id uuid;
    v_counter_id uuid;
BEGIN
    IF v_scope = 'entity' THEN
        v_operation_type := NULL;
        v_operation_id := NULL;
    ELSIF v_scope = 'operation' THEN
        v_operation_id := p_operation_id;
    ELSE
        RAISE EXCEPTION 'Invalid usage limit scope'
            USING ERRCODE = '22023';
    END IF;

    IF p_owner_entity_id IS NULL OR p_limit_key IS NULL OR p_period_start IS NULL THEN
        RAISE EXCEPTION 'Owner Entity, limit key and period start are required'
            USING ERRCODE = '22023';
    END IF;

    PERFORM pg_advisory_xact_lock(
        hashtextextended(
            'subscription-usage-counter-create:' || p_owner_entity_id::text || ':' ||
            coalesce(v_operation_type, '') || ':' ||
            coalesce(v_operation_id::text, '') || ':' ||
            p_limit_key || ':' || p_period_start::text,
            0
        )
    );

    SELECT c.id INTO v_counter_id
      FROM system.subscription_usage_counters AS c
     WHERE c.owner_entity_id = p_owner_entity_id
       AND c.operation_type IS NOT DISTINCT FROM v_operation_type
       AND c.operation_id IS NOT DISTINCT FROM v_operation_id
       AND c.limit_key = p_limit_key
       AND c.period_start = p_period_start;

    IF FOUND THEN
        UPDATE system.subscription_usage_counters
           SET period_end = coalesce(period_end, p_period_end),
               updated_at = now()
         WHERE id = v_counter_id;
        RETURN v_counter_id;
    END IF;

    INSERT INTO system.subscription_usage_counters(
        owner_entity_id, operation_type, operation_id, limit_key,
        period_start, period_end, used, reserved, committed
    ) VALUES (
        p_owner_entity_id, v_operation_type, v_operation_id, p_limit_key,
        p_period_start, p_period_end, 0, 0, 0
    ) RETURNING id INTO v_counter_id;

    RETURN v_counter_id;
END;
$function$;

REVOKE ALL ON FUNCTION "system"."ensure_subscription_usage_counter"(uuid, text, text, uuid, text, timestamp with time zone, timestamp with time zone)
    FROM PUBLIC, "anon", "authenticated", "service_role";

CREATE OR REPLACE FUNCTION "system"."find_subscription_usage_counter"(
    "p_owner_entity_id" uuid,
    "p_limit_scope" text,
    "p_operation_type" text,
    "p_operation_id" uuid,
    "p_limit_key" text,
    "p_period_start" timestamp with time zone
)
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, system
AS $function$
    SELECT c.id
      FROM system.subscription_usage_counters AS c
     WHERE c.owner_entity_id = p_owner_entity_id
       AND c.operation_type IS NOT DISTINCT FROM (
           CASE WHEN lower(btrim(coalesce(p_limit_scope, ''))) = 'operation'
                THEN nullif(lower(btrim(coalesce(p_operation_type, ''))), '')
                ELSE NULL END
       )
       AND c.operation_id IS NOT DISTINCT FROM (
           CASE WHEN lower(btrim(coalesce(p_limit_scope, ''))) = 'operation'
                THEN p_operation_id
                ELSE NULL END
       )
       AND c.limit_key = p_limit_key
       AND c.period_start = p_period_start
     LIMIT 1
$function$;

REVOKE ALL ON FUNCTION "system"."find_subscription_usage_counter"(uuid, text, text, uuid, text, timestamp with time zone)
    FROM PUBLIC, "anon", "authenticated", "service_role";

CREATE OR REPLACE FUNCTION "system"."lock_subscription_usage_counters"(
    "p_counter_ids" uuid[]
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, system
AS $function$
DECLARE
    v_id uuid;
BEGIN
    FOR v_id IN
        SELECT DISTINCT value
          FROM unnest(p_counter_ids) AS x(value)
         ORDER BY value
    LOOP
        PERFORM pg_advisory_xact_lock(
            hashtextextended('subscription-usage-counter-id:' || v_id::text, 0)
        );
    END LOOP;
END;
$function$;

REVOKE ALL ON FUNCTION "system"."lock_subscription_usage_counters"(uuid[])
    FROM PUBLIC, "anon", "authenticated", "service_role";

CREATE OR REPLACE FUNCTION "system"."expire_subscription_usage_reservations_for_counter"(
    "p_counter_id" uuid
)
RETURNS numeric
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, system
AS $function$
DECLARE
    v_total numeric;
    v_ids uuid[];
BEGIN
    SELECT coalesce(sum(x.amount), 0), array_agg(x.id)
      INTO v_total, v_ids
      FROM (
          SELECT r.id, r.amount
            FROM system.subscription_usage_reservations AS r
           WHERE r.counter_id = p_counter_id
             AND r.status = 'reserved'
             AND r.expires_at IS NOT NULL
             AND r.expires_at <= now()
           FOR UPDATE
      ) AS x;

    IF coalesce(v_total, 0) <= 0 THEN
        RETURN 0;
    END IF;

    UPDATE system.subscription_usage_reservations
       SET status = 'expired',
           released_at = now()
     WHERE id = ANY (v_ids);

    UPDATE system.subscription_usage_counters
       SET reserved = greatest(0, reserved - v_total),
           updated_at = now()
     WHERE id = p_counter_id;

    RETURN v_total;
END;
$function$;

REVOKE ALL ON FUNCTION "system"."expire_subscription_usage_reservations_for_counter"(uuid)
    FROM PUBLIC, "anon", "authenticated", "service_role";

CREATE OR REPLACE FUNCTION "system"."get_subscription_usage_counter_values"(
    "p_counter_id" uuid
)
RETURNS TABLE (
    "used" numeric,
    "reserved" numeric,
    "committed" numeric
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, system
AS $function$
    SELECT c.used,
           coalesce((
               SELECT sum(r.amount)
                 FROM system.subscription_usage_reservations AS r
                WHERE r.counter_id = c.id
                  AND r.status = 'reserved'
                  AND (r.expires_at IS NULL OR r.expires_at > now())
           ), 0),
           c.committed
      FROM system.subscription_usage_counters AS c
     WHERE c.id = p_counter_id
$function$;

REVOKE ALL ON FUNCTION "system"."get_subscription_usage_counter_values"(uuid)
    FROM PUBLIC, "anon", "authenticated", "service_role";

-- ----------------------------------------------------------------------------
-- Read-only capacity state
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."get_subscription_usage_state"(
    "p_entity_id" uuid,
    "p_operation_type" text DEFAULT NULL,
    "p_operation_id" uuid DEFAULT NULL,
    "p_limit_key" text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, system, core, users, auth
AS $function$
DECLARE
    v_operation_type text := nullif(lower(btrim(coalesce(p_operation_type, ''))), '');
    v_limit_key text := nullif(lower(btrim(coalesce(p_limit_key, ''))), '');
    v_target record;
    v_counter_id uuid;
    v_used numeric;
    v_reserved numeric;
    v_committed numeric;
    v_available numeric;
    v_targets jsonb := '[]'::jsonb;
BEGIN
    IF v_limit_key IS NULL THEN
        RAISE EXCEPTION 'Limit key is required'
            USING ERRCODE = '22023';
    END IF;

    PERFORM system.assert_subscription_usage_member(p_entity_id);

    FOR v_target IN
        SELECT * FROM system.resolve_subscription_usage_targets(
            p_entity_id, v_operation_type, p_operation_id, v_limit_key
        )
        ORDER BY CASE limit_scope WHEN 'entity' THEN 1 ELSE 2 END
    LOOP
        v_counter_id := system.find_subscription_usage_counter(
            p_entity_id, v_target.limit_scope, v_operation_type,
            p_operation_id, v_limit_key, v_target.period_start
        );

        IF v_counter_id IS NULL THEN
            v_used := 0;
            v_reserved := 0;
            v_committed := 0;
        ELSE
            SELECT used, reserved, committed
              INTO v_used, v_reserved, v_committed
              FROM system.get_subscription_usage_counter_values(v_counter_id);
        END IF;

        v_available := greatest(v_target.effective_limit - v_used - v_reserved, 0);

        v_targets := v_targets || jsonb_build_array(jsonb_build_object(
            'limit_scope', v_target.limit_scope,
            'effective_limit', v_target.effective_limit,
            'used', v_used,
            'reserved', v_reserved,
            'committed', v_committed,
            'available', v_available,
            'period_start', v_target.period_start,
            'period_end', v_target.period_end,
            'period', v_target.period,
            'period_timezone', v_target.period_timezone,
            'supports_reservation', v_target.supports_reservation
        ));
    END LOOP;

    RETURN jsonb_build_object(
        'owner_entity_id', p_entity_id,
        'operation_type', v_operation_type,
        'operation_id', p_operation_id,
        'limit_key', v_limit_key,
        'targets', v_targets,
        'computed_at', now()
    );
END;
$function$;

REVOKE ALL ON FUNCTION "system"."get_subscription_usage_state"(uuid, text, uuid, text)
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "system"."get_subscription_usage_state"(uuid, text, uuid, text)
    TO "authenticated";

CREATE OR REPLACE FUNCTION "system"."check_subscription_capacity"(
    "p_entity_id" uuid,
    "p_operation_type" text DEFAULT NULL,
    "p_operation_id" uuid DEFAULT NULL,
    "p_limit_key" text DEFAULT NULL,
    "p_requested" numeric DEFAULT 1
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, system, core, users, auth
AS $function$
DECLARE
    v_operation_type text := nullif(lower(btrim(coalesce(p_operation_type, ''))), '');
    v_limit_key text := nullif(lower(btrim(coalesce(p_limit_key, ''))), '');
    v_target record;
    v_counter_id uuid;
    v_used numeric;
    v_reserved numeric;
    v_committed numeric;
    v_available numeric;
    v_allowed boolean := true;
    v_reason text := 'capacity_available';
    v_targets jsonb := '[]'::jsonb;
BEGIN
    IF v_limit_key IS NULL THEN
        RAISE EXCEPTION 'Limit key is required'
            USING ERRCODE = '22023';
    END IF;

    IF p_requested IS NULL OR p_requested < 0 THEN
        RAISE EXCEPTION 'Requested capacity must be zero or positive'
            USING ERRCODE = '22023';
    END IF;

    PERFORM system.assert_subscription_usage_member(p_entity_id);

    FOR v_target IN
        SELECT * FROM system.resolve_subscription_usage_targets(
            p_entity_id, v_operation_type, p_operation_id, v_limit_key
        )
        ORDER BY CASE limit_scope WHEN 'entity' THEN 1 ELSE 2 END
    LOOP
        v_counter_id := system.find_subscription_usage_counter(
            p_entity_id, v_target.limit_scope, v_operation_type,
            p_operation_id, v_limit_key, v_target.period_start
        );

        IF v_counter_id IS NULL THEN
            v_used := 0;
            v_reserved := 0;
            v_committed := 0;
        ELSE
            SELECT used, reserved, committed
              INTO v_used, v_reserved, v_committed
              FROM system.get_subscription_usage_counter_values(v_counter_id);
        END IF;

        v_available := greatest(v_target.effective_limit - v_used - v_reserved, 0);

        IF v_used + v_reserved + p_requested > v_target.effective_limit THEN
            v_allowed := false;
            v_reason := 'capacity_exceeded';
        END IF;

        v_targets := v_targets || jsonb_build_array(jsonb_build_object(
            'limit_scope', v_target.limit_scope,
            'effective_limit', v_target.effective_limit,
            'used', v_used,
            'reserved', v_reserved,
            'committed', v_committed,
            'available', v_available,
            'requested', p_requested,
            'allowed', (v_used + v_reserved + p_requested <= v_target.effective_limit)
        ));
    END LOOP;

    RETURN jsonb_build_object(
        'allowed', v_allowed,
        'reason_code', v_reason,
        'owner_entity_id', p_entity_id,
        'operation_type', v_operation_type,
        'operation_id', p_operation_id,
        'limit_key', v_limit_key,
        'requested', p_requested,
        'targets', v_targets,
        'computed_at', now()
    );
END;
$function$;

REVOKE ALL ON FUNCTION "system"."check_subscription_capacity"(uuid, text, uuid, text, numeric)
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "system"."check_subscription_capacity"(uuid, text, uuid, text, numeric)
    TO "authenticated";

-- ----------------------------------------------------------------------------
-- Reservation
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."reserve_subscription_usage"(
    "p_entity_id" uuid,
    "p_operation_type" text,
    "p_operation_id" uuid,
    "p_limit_key" text,
    "p_capability" text,
    "p_amount" numeric,
    "p_idempotency_key" text,
    "p_required_permission" text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, system, core, users, auth
AS $function$
DECLARE
    v_operation_type text := nullif(lower(btrim(coalesce(p_operation_type, ''))), '');
    v_limit_key text := nullif(lower(btrim(coalesce(p_limit_key, ''))), '');
    v_idempotency_key text := nullif(btrim(coalesce(p_idempotency_key, '')), '');
    v_profile_id uuid;
    v_metric system.limit_metrics%ROWTYPE;
    v_target record;
    v_counter_id uuid;
    v_counter_ids uuid[] := ARRAY[]::uuid[];
    v_counter system.subscription_usage_counters%ROWTYPE;
    v_group_id uuid := gen_random_uuid();
    v_existing_group uuid;
    v_existing_min numeric;
    v_existing_max numeric;
    v_existing_status text;
    v_ttl integer;
    v_expires_at timestamp with time zone;
    v_target_count integer := 0;
    v_targets jsonb := '[]'::jsonb;
BEGIN
    IF p_entity_id IS NULL OR v_limit_key IS NULL OR p_amount IS NULL
       OR p_amount <= 0 OR v_idempotency_key IS NULL THEN
        RAISE EXCEPTION 'Entity, limit, positive amount and idempotency key are required'
            USING ERRCODE = '22023';
    END IF;

    IF (p_operation_type IS NULL) <> (p_operation_id IS NULL) THEN
        RAISE EXCEPTION 'Operation type and id must be provided together'
            USING ERRCODE = '22023';
    END IF;

    v_profile_id := system.assert_subscription_usage_actor(
        p_entity_id, v_operation_type, p_operation_id, p_capability, p_required_permission
    );

    PERFORM pg_advisory_xact_lock(
        hashtextextended(
            'subscription-usage-idempotency:' || p_entity_id::text || ':' ||
            coalesce(v_operation_type, '') || ':' ||
            coalesce(p_operation_id::text, '') || ':' ||
            v_limit_key || ':' || v_idempotency_key,
            0
        )
    );

    SELECT r.group_id INTO v_existing_group
      FROM system.subscription_usage_reservations AS r
     WHERE r.owner_entity_id = p_entity_id
       AND r.operation_type IS NOT DISTINCT FROM v_operation_type
       AND r.operation_id IS NOT DISTINCT FROM p_operation_id
       AND r.limit_key = v_limit_key
       AND r.idempotency_key = v_idempotency_key
     LIMIT 1;

    IF v_existing_group IS NOT NULL THEN
        SELECT array_agg(r.counter_id), min(r.amount), max(r.amount),
               string_agg(DISTINCT r.status, ',')
          INTO v_counter_ids, v_existing_min, v_existing_max, v_existing_status
          FROM system.subscription_usage_reservations AS r
         WHERE r.group_id = v_existing_group;

        IF v_existing_min IS DISTINCT FROM p_amount
           OR v_existing_max IS DISTINCT FROM p_amount THEN
            RAISE EXCEPTION 'Idempotency key was reused with a different amount'
                USING ERRCODE = '23505';
        END IF;

        PERFORM system.lock_subscription_usage_counters(v_counter_ids);
        PERFORM 1
          FROM system.subscription_usage_reservations
         WHERE group_id = v_existing_group
         FOR UPDATE;

        RETURN jsonb_build_object(
            'group_id', v_existing_group,
            'status', v_existing_status,
            'amount', p_amount,
            'idempotent', true,
            'targets', '[]'::jsonb
        );
    END IF;

    SELECT * INTO v_metric
      FROM system.limit_metrics
     WHERE limit_key = v_limit_key
       AND is_active IS TRUE;

    IF NOT FOUND OR v_metric.period = 'configuration' THEN
        RAISE EXCEPTION 'Limit metric is not usage-enforceable'
            USING ERRCODE = '22023';
    END IF;

    IF v_metric.supports_reservation IS NOT TRUE THEN
        RAISE EXCEPTION 'Limit metric does not support reservation'
            USING ERRCODE = '22023';
    END IF;

    v_ttl := v_metric.reservation_ttl_seconds;
    v_expires_at := CASE
        WHEN v_ttl IS NULL THEN NULL
        ELSE now() + make_interval(secs => v_ttl)
    END;

    FOR v_target IN
        SELECT * FROM system.resolve_subscription_usage_targets(
            p_entity_id, v_operation_type, p_operation_id, v_limit_key
        )
        ORDER BY CASE limit_scope WHEN 'entity' THEN 1 ELSE 2 END
    LOOP
        v_target_count := v_target_count + 1;
        v_counter_id := system.ensure_subscription_usage_counter(
            p_entity_id, v_target.limit_scope, v_operation_type,
            p_operation_id, v_limit_key, v_target.period_start, v_target.period_end
        );
        v_counter_ids := array_append(v_counter_ids, v_counter_id);
    END LOOP;

    IF v_target_count = 0 THEN
        RAISE EXCEPTION 'No effective subscription limit is available'
            USING ERRCODE = '22023';
    END IF;

    PERFORM system.lock_subscription_usage_counters(v_counter_ids);

    FOR v_target IN
        SELECT * FROM system.resolve_subscription_usage_targets(
            p_entity_id, v_operation_type, p_operation_id, v_limit_key
        )
        ORDER BY CASE limit_scope WHEN 'entity' THEN 1 ELSE 2 END
    LOOP
        v_counter_id := system.ensure_subscription_usage_counter(
            p_entity_id, v_target.limit_scope, v_operation_type,
            p_operation_id, v_limit_key, v_target.period_start, v_target.period_end
        );

        PERFORM system.expire_subscription_usage_reservations_for_counter(v_counter_id);

        SELECT * INTO v_counter
          FROM system.subscription_usage_counters
         WHERE id = v_counter_id
         FOR UPDATE;

        IF v_counter.used + v_counter.reserved + p_amount > v_target.effective_limit THEN
            RAISE EXCEPTION 'Subscription capacity exceeded for limit %', v_limit_key
                USING ERRCODE = 'P0001',
                      DETAIL = jsonb_build_object(
                          'limit_key', v_limit_key,
                          'limit_scope', v_target.limit_scope,
                          'effective_limit', v_target.effective_limit,
                          'used', v_counter.used,
                          'reserved', v_counter.reserved,
                          'requested', p_amount
                      )::text;
        END IF;

        INSERT INTO system.subscription_usage_reservations(
            group_id, counter_id, owner_entity_id, operation_type, operation_id,
            limit_key, amount, status, idempotency_key, created_by_profile_id,
            expires_at, metadata
        ) VALUES (
            v_group_id, v_counter_id, p_entity_id,
            CASE WHEN v_target.limit_scope = 'entity' THEN NULL ELSE v_operation_type END,
            CASE WHEN v_target.limit_scope = 'entity' THEN NULL ELSE p_operation_id END,
            v_limit_key, p_amount, 'reserved', v_idempotency_key, v_profile_id,
            v_expires_at,
            jsonb_build_object(
                'limit_scope', v_target.limit_scope,
                'effective_limit', v_target.effective_limit
            )
        );

        UPDATE system.subscription_usage_counters
           SET reserved = reserved + p_amount,
               updated_at = now()
         WHERE id = v_counter_id;

        v_targets := v_targets || jsonb_build_array(jsonb_build_object(
            'limit_scope', v_target.limit_scope,
            'effective_limit', v_target.effective_limit,
            'counter_id', v_counter_id,
            'used', v_counter.used,
            'reserved', v_counter.reserved + p_amount,
            'committed', v_counter.committed,
            'period_start', v_target.period_start,
            'period_end', v_target.period_end
        ));
    END LOOP;

    RETURN jsonb_build_object(
        'group_id', v_group_id,
        'status', 'reserved',
        'amount', p_amount,
        'expires_at', v_expires_at,
        'targets', v_targets
    );
END;
$function$;

REVOKE ALL ON FUNCTION "system"."reserve_subscription_usage"(uuid, text, uuid, text, text, numeric, text, text)
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "system"."reserve_subscription_usage"(uuid, text, uuid, text, text, numeric, text, text)
    TO "service_role";

-- ----------------------------------------------------------------------------
-- Non-reservable usage record
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."record_subscription_usage"(
    "p_entity_id" uuid,
    "p_operation_type" text,
    "p_operation_id" uuid,
    "p_limit_key" text,
    "p_capability" text,
    "p_amount" numeric,
    "p_idempotency_key" text,
    "p_required_permission" text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, system, core, users, auth
AS $function$
DECLARE
    v_operation_type text := nullif(lower(btrim(coalesce(p_operation_type, ''))), '');
    v_limit_key text := nullif(lower(btrim(coalesce(p_limit_key, ''))), '');
    v_idempotency_key text := nullif(btrim(coalesce(p_idempotency_key, '')), '');
    v_profile_id uuid;
    v_metric system.limit_metrics%ROWTYPE;
    v_target record;
    v_counter_id uuid;
    v_counter_ids uuid[] := ARRAY[]::uuid[];
    v_counter system.subscription_usage_counters%ROWTYPE;
    v_group_id uuid := gen_random_uuid();
    v_existing_group uuid;
    v_existing_min numeric;
    v_existing_max numeric;
    v_existing_status text;
    v_target_count integer := 0;
    v_targets jsonb := '[]'::jsonb;
BEGIN
    IF p_entity_id IS NULL OR v_limit_key IS NULL OR p_amount IS NULL
       OR p_amount <= 0 OR v_idempotency_key IS NULL THEN
        RAISE EXCEPTION 'Entity, limit, positive amount and idempotency key are required'
            USING ERRCODE = '22023';
    END IF;

    IF (p_operation_type IS NULL) <> (p_operation_id IS NULL) THEN
        RAISE EXCEPTION 'Operation type and id must be provided together'
            USING ERRCODE = '22023';
    END IF;

    v_profile_id := system.assert_subscription_usage_actor(
        p_entity_id, v_operation_type, p_operation_id, p_capability, p_required_permission
    );

    PERFORM pg_advisory_xact_lock(
        hashtextextended(
            'subscription-usage-idempotency:' || p_entity_id::text || ':' ||
            coalesce(v_operation_type, '') || ':' ||
            coalesce(p_operation_id::text, '') || ':' ||
            v_limit_key || ':' || v_idempotency_key,
            0
        )
    );

    SELECT r.group_id INTO v_existing_group
      FROM system.subscription_usage_reservations AS r
     WHERE r.owner_entity_id = p_entity_id
       AND r.operation_type IS NOT DISTINCT FROM v_operation_type
       AND r.operation_id IS NOT DISTINCT FROM p_operation_id
       AND r.limit_key = v_limit_key
       AND r.idempotency_key = v_idempotency_key
     LIMIT 1;

    IF v_existing_group IS NOT NULL THEN
        SELECT array_agg(r.counter_id), min(r.amount), max(r.amount),
               string_agg(DISTINCT r.status, ',')
          INTO v_counter_ids, v_existing_min, v_existing_max, v_existing_status
          FROM system.subscription_usage_reservations AS r
         WHERE r.group_id = v_existing_group;

        IF v_existing_min IS DISTINCT FROM p_amount
           OR v_existing_max IS DISTINCT FROM p_amount
           OR v_existing_status <> 'committed' THEN
            RAISE EXCEPTION 'Idempotency key was reused for a non-committed or different request'
                USING ERRCODE = '23505';
        END IF;

        PERFORM system.lock_subscription_usage_counters(v_counter_ids);
        PERFORM 1
          FROM system.subscription_usage_reservations
         WHERE group_id = v_existing_group
         FOR UPDATE;

        RETURN jsonb_build_object(
            'group_id', v_existing_group,
            'status', v_existing_status,
            'amount', p_amount,
            'idempotent', true,
            'targets', '[]'::jsonb
        );
    END IF;

    SELECT * INTO v_metric
      FROM system.limit_metrics
     WHERE limit_key = v_limit_key
       AND is_active IS TRUE;

    IF NOT FOUND OR v_metric.period = 'configuration' THEN
        RAISE EXCEPTION 'Limit metric is not usage-enforceable'
            USING ERRCODE = '22023';
    END IF;

    IF v_metric.supports_reservation IS TRUE THEN
        RAISE EXCEPTION 'This limit metric requires a reservation'
            USING ERRCODE = '22023';
    END IF;

    FOR v_target IN
        SELECT * FROM system.resolve_subscription_usage_targets(
            p_entity_id, v_operation_type, p_operation_id, v_limit_key
        )
        ORDER BY CASE limit_scope WHEN 'entity' THEN 1 ELSE 2 END
    LOOP
        v_target_count := v_target_count + 1;
        v_counter_id := system.ensure_subscription_usage_counter(
            p_entity_id, v_target.limit_scope, v_operation_type,
            p_operation_id, v_limit_key, v_target.period_start, v_target.period_end
        );
        v_counter_ids := array_append(v_counter_ids, v_counter_id);
    END LOOP;

    IF v_target_count = 0 THEN
        RAISE EXCEPTION 'No effective subscription limit is available'
            USING ERRCODE = '22023';
    END IF;

    PERFORM system.lock_subscription_usage_counters(v_counter_ids);

    FOR v_target IN
        SELECT * FROM system.resolve_subscription_usage_targets(
            p_entity_id, v_operation_type, p_operation_id, v_limit_key
        )
        ORDER BY CASE limit_scope WHEN 'entity' THEN 1 ELSE 2 END
    LOOP
        v_counter_id := system.ensure_subscription_usage_counter(
            p_entity_id, v_target.limit_scope, v_operation_type,
            p_operation_id, v_limit_key, v_target.period_start, v_target.period_end
        );

        PERFORM system.expire_subscription_usage_reservations_for_counter(v_counter_id);

        SELECT * INTO v_counter
          FROM system.subscription_usage_counters
         WHERE id = v_counter_id
         FOR UPDATE;

        IF v_counter.used + v_counter.reserved + p_amount > v_target.effective_limit THEN
            RAISE EXCEPTION 'Subscription capacity exceeded for limit %', v_limit_key
                USING ERRCODE = 'P0001',
                      DETAIL = jsonb_build_object(
                          'limit_key', v_limit_key,
                          'limit_scope', v_target.limit_scope,
                          'effective_limit', v_target.effective_limit,
                          'used', v_counter.used,
                          'reserved', v_counter.reserved,
                          'requested', p_amount
                      )::text;
        END IF;

        INSERT INTO system.subscription_usage_reservations(
            group_id, counter_id, owner_entity_id, operation_type, operation_id,
            limit_key, amount, status, idempotency_key, created_by_profile_id,
            committed_at, metadata
        ) VALUES (
            v_group_id, v_counter_id, p_entity_id,
            CASE WHEN v_target.limit_scope = 'entity' THEN NULL ELSE v_operation_type END,
            CASE WHEN v_target.limit_scope = 'entity' THEN NULL ELSE p_operation_id END,
            v_limit_key, p_amount, 'committed', v_idempotency_key, v_profile_id,
            now(),
            jsonb_build_object(
                'limit_scope', v_target.limit_scope,
                'effective_limit', v_target.effective_limit
            )
        );

        UPDATE system.subscription_usage_counters
           SET used = used + p_amount,
               committed = committed + p_amount,
               updated_at = now()
         WHERE id = v_counter_id;

        v_targets := v_targets || jsonb_build_array(jsonb_build_object(
            'limit_scope', v_target.limit_scope,
            'effective_limit', v_target.effective_limit,
            'counter_id', v_counter_id,
            'used', v_counter.used + p_amount,
            'reserved', v_counter.reserved,
            'committed', v_counter.committed + p_amount
        ));
    END LOOP;

    RETURN jsonb_build_object(
        'group_id', v_group_id,
        'status', 'committed',
        'amount', p_amount,
        'targets', v_targets
    );
END;
$function$;

REVOKE ALL ON FUNCTION "system"."record_subscription_usage"(uuid, text, uuid, text, text, numeric, text, text)
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "system"."record_subscription_usage"(uuid, text, uuid, text, text, numeric, text, text)
    TO "service_role";

-- ----------------------------------------------------------------------------
-- Commit reservation
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."commit_subscription_usage_reservation"(
    "p_group_id" uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, system, core, users, auth
AS $function$
DECLARE
    v_owner_entity_id uuid;
    v_limit_key text;
    v_counter_ids uuid[];
    v_min_amount numeric;
    v_max_amount numeric;
    v_statuses text;
    v_row record;
    v_counter system.subscription_usage_counters%ROWTYPE;
    v_targets jsonb := '[]'::jsonb;
BEGIN
    IF p_group_id IS NULL THEN
        RAISE EXCEPTION 'Reservation group id is required'
            USING ERRCODE = '22023';
    END IF;

    SELECT r.owner_entity_id, r.limit_key,
           array_agg(r.counter_id), min(r.amount), max(r.amount)
      INTO v_owner_entity_id, v_limit_key, v_counter_ids, v_min_amount, v_max_amount
      FROM system.subscription_usage_reservations AS r
     WHERE r.group_id = p_group_id
     GROUP BY r.owner_entity_id, r.limit_key;

    IF v_owner_entity_id IS NULL THEN
        RAISE EXCEPTION 'Reservation group not found'
            USING ERRCODE = '22023';
    END IF;

    IF v_min_amount IS DISTINCT FROM v_max_amount THEN
        RAISE EXCEPTION 'Reservation group amounts are inconsistent'
            USING ERRCODE = '55000';
    END IF;

    PERFORM system.assert_subscription_usage_member(v_owner_entity_id);
    PERFORM system.lock_subscription_usage_counters(v_counter_ids);

    SELECT string_agg(DISTINCT r.status, ',')
      INTO v_statuses
      FROM system.subscription_usage_reservations AS r
     WHERE r.group_id = p_group_id;

    IF v_statuses = 'committed' THEN
        RETURN jsonb_build_object(
            'group_id', p_group_id, 'status', 'committed',
            'amount', v_min_amount, 'idempotent', true, 'targets', '[]'::jsonb
        );
    END IF;

    IF v_statuses IS DISTINCT FROM 'reserved' THEN
        RAISE EXCEPTION 'Reservation group is not committable in status %', v_statuses
            USING ERRCODE = '55000';
    END IF;

    FOR v_row IN
        SELECT * FROM system.subscription_usage_reservations
         WHERE group_id = p_group_id
         ORDER BY counter_id
         FOR UPDATE
    LOOP
        IF v_row.expires_at IS NOT NULL AND v_row.expires_at <= now() THEN
            RAISE EXCEPTION 'Reservation has expired'
                USING ERRCODE = '55000';
        END IF;

        IF v_row.status <> 'reserved' THEN
            RAISE EXCEPTION 'Reservation row is not reserved'
                USING ERRCODE = '55000';
        END IF;

        SELECT * INTO v_counter
          FROM system.subscription_usage_counters
         WHERE id = v_row.counter_id
         FOR UPDATE;

        IF v_counter.reserved < v_row.amount THEN
            RAISE EXCEPTION 'Usage counter reserved amount is inconsistent'
                USING ERRCODE = '55000';
        END IF;

        UPDATE system.subscription_usage_counters
           SET reserved = reserved - v_row.amount,
               used = used + v_row.amount,
               committed = committed + v_row.amount,
               updated_at = now()
         WHERE id = v_row.counter_id;

        UPDATE system.subscription_usage_reservations
           SET status = 'committed', committed_at = now()
         WHERE id = v_row.id;

        v_targets := v_targets || jsonb_build_array(jsonb_build_object(
            'counter_id', v_row.counter_id,
            'amount', v_row.amount,
            'status', 'committed'
        ));
    END LOOP;

    RETURN jsonb_build_object(
        'group_id', p_group_id,
        'status', 'committed',
        'amount', v_min_amount,
        'targets', v_targets
    );
END;
$function$;

REVOKE ALL ON FUNCTION "system"."commit_subscription_usage_reservation"(uuid)
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "system"."commit_subscription_usage_reservation"(uuid)
    TO "service_role";

-- ----------------------------------------------------------------------------
-- Release reservation
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."release_subscription_usage_reservation"(
    "p_group_id" uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, system, core, users, auth
AS $function$
DECLARE
    v_owner_entity_id uuid;
    v_limit_key text;
    v_counter_ids uuid[];
    v_min_amount numeric;
    v_max_amount numeric;
    v_row record;
    v_counter system.subscription_usage_counters%ROWTYPE;
    v_any_reserved boolean := false;
    v_targets jsonb := '[]'::jsonb;
BEGIN
    IF p_group_id IS NULL THEN
        RAISE EXCEPTION 'Reservation group id is required'
            USING ERRCODE = '22023';
    END IF;

    SELECT r.owner_entity_id, r.limit_key,
           array_agg(r.counter_id), min(r.amount), max(r.amount)
      INTO v_owner_entity_id, v_limit_key, v_counter_ids, v_min_amount, v_max_amount
      FROM system.subscription_usage_reservations AS r
     WHERE r.group_id = p_group_id
     GROUP BY r.owner_entity_id, r.limit_key;

    IF v_owner_entity_id IS NULL THEN
        RAISE EXCEPTION 'Reservation group not found'
            USING ERRCODE = '22023';
    END IF;

    IF v_min_amount IS DISTINCT FROM v_max_amount THEN
        RAISE EXCEPTION 'Reservation group amounts are inconsistent'
            USING ERRCODE = '55000';
    END IF;

    PERFORM system.assert_subscription_usage_member(v_owner_entity_id);
    PERFORM system.lock_subscription_usage_counters(v_counter_ids);

    FOR v_row IN
        SELECT * FROM system.subscription_usage_reservations
         WHERE group_id = p_group_id
         ORDER BY counter_id
         FOR UPDATE
    LOOP
        IF v_row.status = 'committed' THEN
            RAISE EXCEPTION 'Committed usage cannot be released'
                USING ERRCODE = '55000';
        END IF;

        IF v_row.status = 'reserved' THEN
            v_any_reserved := true;

            SELECT * INTO v_counter
              FROM system.subscription_usage_counters
             WHERE id = v_row.counter_id
             FOR UPDATE;

            IF v_counter.reserved < v_row.amount THEN
                RAISE EXCEPTION 'Usage counter reserved amount is inconsistent'
                    USING ERRCODE = '55000';
            END IF;

            UPDATE system.subscription_usage_counters
               SET reserved = reserved - v_row.amount,
                   updated_at = now()
             WHERE id = v_row.counter_id;

            UPDATE system.subscription_usage_reservations
               SET status = 'released', released_at = now()
             WHERE id = v_row.id;

            v_targets := v_targets || jsonb_build_array(jsonb_build_object(
                'counter_id', v_row.counter_id,
                'amount', v_row.amount,
                'status', 'released'
            ));
        END IF;
    END LOOP;

    IF NOT v_any_reserved THEN
        RETURN jsonb_build_object(
            'group_id', p_group_id, 'status', 'released',
            'amount', v_min_amount, 'idempotent', true, 'targets', '[]'::jsonb
        );
    END IF;

    RETURN jsonb_build_object(
        'group_id', p_group_id,
        'status', 'released',
        'amount', v_min_amount,
        'targets', v_targets
    );
END;
$function$;

REVOKE ALL ON FUNCTION "system"."release_subscription_usage_reservation"(uuid)
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "system"."release_subscription_usage_reservation"(uuid)
    TO "service_role";

-- ----------------------------------------------------------------------------
-- Reservation expiry
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."expire_subscription_usage_reservations"(
    "p_limit_key" text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, system
AS $function$
DECLARE
    v_counter_ids uuid[];
    v_counter_id uuid;
    v_total numeric := 0;
    v_counter_count integer := 0;
BEGIN
    SELECT array_agg(DISTINCT r.counter_id)
      INTO v_counter_ids
      FROM system.subscription_usage_reservations AS r
     WHERE r.status = 'reserved'
       AND r.expires_at IS NOT NULL
       AND r.expires_at <= now()
       AND (
           p_limit_key IS NULL
           OR r.limit_key = lower(btrim(p_limit_key))
       );

    IF v_counter_ids IS NULL THEN
        RETURN jsonb_build_object(
            'expired_amount', 0,
            'counter_count', 0,
            'computed_at', now()
        );
    END IF;

    PERFORM system.lock_subscription_usage_counters(v_counter_ids);

    FOREACH v_counter_id IN ARRAY v_counter_ids LOOP
        v_total := v_total + system.expire_subscription_usage_reservations_for_counter(v_counter_id);
        v_counter_count := v_counter_count + 1;
    END LOOP;

    RETURN jsonb_build_object(
        'expired_amount', v_total,
        'counter_count', v_counter_count,
        'computed_at', now()
    );
END;
$function$;

REVOKE ALL ON FUNCTION "system"."expire_subscription_usage_reservations"(text)
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "system"."expire_subscription_usage_reservations"(text)
    TO "service_role";

-- ----------------------------------------------------------------------------
-- Gauge reconciliation / repair
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."reconcile_subscription_usage"(
    "p_entity_id" uuid,
    "p_operation_type" text DEFAULT NULL,
    "p_operation_id" uuid DEFAULT NULL,
    "p_limit_key" text DEFAULT NULL,
    "p_limit_scope" text DEFAULT 'entity',
    "p_authoritative_usage" numeric DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, system, core, users
AS $function$
DECLARE
    v_operation_type text := nullif(lower(btrim(coalesce(p_operation_type, ''))), '');
    v_limit_key text := nullif(lower(btrim(coalesce(p_limit_key, ''))), '');
    v_scope text := lower(btrim(coalesce(p_limit_scope, '')));
    v_target record;
    v_counter_id uuid;
    v_counter system.subscription_usage_counters%ROWTYPE;
    v_effective_limit numeric;
    v_found boolean := false;
BEGIN
    IF p_entity_id IS NULL OR v_limit_key IS NULL THEN
        RAISE EXCEPTION 'Entity and limit key are required'
            USING ERRCODE = '22023';
    END IF;

    IF v_scope NOT IN ('entity', 'operation') THEN
        RAISE EXCEPTION 'Limit scope must be entity or operation'
            USING ERRCODE = '22023';
    END IF;

    IF p_authoritative_usage IS NULL OR p_authoritative_usage < 0 THEN
        RAISE EXCEPTION 'Authoritative usage must be zero or positive'
            USING ERRCODE = '22023';
    END IF;

    FOR v_target IN
        SELECT * FROM system.resolve_subscription_usage_targets(
            p_entity_id, v_operation_type, p_operation_id, v_limit_key
        )
        ORDER BY CASE limit_scope WHEN 'entity' THEN 1 ELSE 2 END
    LOOP
        IF v_target.limit_scope = v_scope THEN
            v_found := true;
            v_effective_limit := v_target.effective_limit;

            v_counter_id := system.ensure_subscription_usage_counter(
                p_entity_id, v_target.limit_scope, v_operation_type,
                p_operation_id, v_limit_key, v_target.period_start, v_target.period_end
            );

            PERFORM system.lock_subscription_usage_counters(ARRAY[v_counter_id]);
            PERFORM system.expire_subscription_usage_reservations_for_counter(v_counter_id);

            SELECT * INTO v_counter
              FROM system.subscription_usage_counters
             WHERE id = v_counter_id
             FOR UPDATE;

            IF p_authoritative_usage + v_counter.reserved > v_effective_limit THEN
                RAISE EXCEPTION 'Reconciled usage plus active reservations exceeds the effective limit'
                    USING ERRCODE = '55000';
            END IF;

            UPDATE system.subscription_usage_counters
               SET used = p_authoritative_usage,
                   committed = p_authoritative_usage,
                   updated_at = now()
             WHERE id = v_counter_id;

            EXIT;
        END IF;
    END LOOP;

    IF NOT v_found THEN
        RAISE EXCEPTION 'No effective subscription limit is available for scope %', v_scope
            USING ERRCODE = '22023';
    END IF;

    RETURN jsonb_build_object(
        'owner_entity_id', p_entity_id,
        'operation_type', v_operation_type,
        'operation_id', p_operation_id,
        'limit_key', v_limit_key,
        'limit_scope', v_scope,
        'effective_limit', v_effective_limit,
        'authoritative_usage', p_authoritative_usage,
        'reserved', v_counter.reserved,
        'counter_id', v_counter_id,
        'computed_at', now()
    );
END;
$function$;

REVOKE ALL ON FUNCTION "system"."reconcile_subscription_usage"(uuid, text, uuid, text, text, numeric)
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "system"."reconcile_subscription_usage"(uuid, text, uuid, text, text, numeric)
    TO "service_role";

COMMENT ON TABLE "system"."subscription_usage_reservations"
    IS 'Reservation and direct-usage ledger. Counter aggregate reserved/committed values are maintained transactionally by Phase 5 functions.';
COMMENT ON FUNCTION "system"."reserve_subscription_usage"(uuid, text, uuid, text, text, numeric, text, text)
    IS 'Server-only reserve capacity across both Entity aggregate and operation allowance targets.';
COMMENT ON FUNCTION "system"."record_subscription_usage"(uuid, text, uuid, text, text, numeric, text, text)
    IS 'Server-only direct usage record for non-reservable metrics.';
COMMENT ON FUNCTION "system"."commit_subscription_usage_reservation"(uuid)
    IS 'Server-only commit of a reservation group.';
COMMENT ON FUNCTION "system"."release_subscription_usage_reservation"(uuid)
    IS 'Server-only release of a reservation group.';
COMMENT ON FUNCTION "system"."reconcile_subscription_usage"(uuid, text, uuid, text, text, numeric)
    IS 'Server-only gauge reconciliation against the effective subscription limit.';

COMMIT;
