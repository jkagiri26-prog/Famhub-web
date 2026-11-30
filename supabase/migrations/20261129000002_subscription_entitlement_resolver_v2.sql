-- ============================================================================
-- 20261129000002_subscription_entitlement_resolver_v2
-- ----------------------------------------------------------------------------
-- Scoped subscription resolver:
--   * canonical operation resolution
--   * Entity -> Operation inheritance
--   * capability union followed by dependency/scope/eligibility validation
--   * add-on prerequisite exclusion
--   * entity aggregate and operation allowance limit resolution
--   * client-safe availability checks
--
-- No purchase, Finance activation or UI behaviour is changed by this migration.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- Plan capability resolution
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."plan_capability_keys"("p_plan_id" uuid)
RETURNS SETOF text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, system
AS $function$
    SELECT DISTINCT lower(btrim(x.capability_key))
      FROM (
          SELECT e."capability_key" AS capability_key
            FROM "system"."plan_entitlements" AS e
           WHERE e."plan_id" = p_plan_id
             AND e."enabled" IS TRUE
          UNION
          SELECT cap.value AS capability_key
            FROM "system"."subscription_plans" AS p
            CROSS JOIN LATERAL "system"."plan_capabilities"(p."features_json") AS cap(value)
           WHERE p."id" = p_plan_id
             AND cap.value IS NOT NULL
             AND btrim(cap.value) <> ''
      ) AS x
      JOIN "system"."capability_catalog" AS cc
        ON cc."capability_key" = lower(btrim(x.capability_key))
       AND cc."is_active" IS TRUE
$function$;

REVOKE ALL ON FUNCTION "system"."plan_capability_keys"(uuid)
    FROM PUBLIC, "anon", "authenticated", "service_role";

-- ----------------------------------------------------------------------------
-- Canonical operation resolution
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."resolve_subscription_operation"(
    "p_operation_type" text,
    "p_operation_id" uuid
)
RETURNS TABLE (
    "operation_type" text,
    "operation_id" uuid,
    "owner_entity_id" uuid,
    "operation_label" text,
    "is_eligible" boolean,
    "ineligibility_reason" text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, system, core, farm_management, commerce, users, auth
AS $function$
DECLARE
    v_type text := lower(btrim(coalesce(p_operation_type, '')));
    v_resolver_key text;
    v_active boolean;
    v_scope_enabled boolean;
    v_owner_entity_id uuid;
    v_label text;
    v_is_eligible boolean;
    v_reason text;
BEGIN
    IF p_operation_id IS NULL OR v_type = '' THEN
        RETURN QUERY
        SELECT v_type, p_operation_id, NULL::uuid, NULL::text, false, 'operation_required'::text;
        RETURN;
    END IF;

    SELECT t."resolver_key", t."is_active", t."scope_enabled"
      INTO v_resolver_key, v_active, v_scope_enabled
      FROM "system"."subscription_operation_types" AS t
     WHERE t."operation_type" = v_type;

    IF NOT FOUND OR v_active IS NOT TRUE OR v_scope_enabled IS NOT TRUE THEN
        RETURN QUERY
        SELECT v_type, p_operation_id, NULL::uuid, NULL::text, false, 'operation_type_not_supported'::text;
        RETURN;
    END IF;

    IF v_resolver_key = 'farm' THEN
        SELECT f."entity_id", f."farm_name", coalesce(f."is_active", false)
          INTO v_owner_entity_id, v_label, v_is_eligible
          FROM "farm_management"."farms" AS f
         WHERE f."id" = p_operation_id;
    ELSIF v_resolver_key = 'business' THEN
        SELECT bp."entity_id", bp."supplier_name",
               (coalesce(bp."is_active", false) AND bp."deleted_at" IS NULL)
          INTO v_owner_entity_id, v_label, v_is_eligible
          FROM "commerce"."business_profiles" AS bp
         WHERE bp."id" = p_operation_id
           AND bp."entity_type" <> 'agrovet';
    ELSIF v_resolver_key = 'agrovet' THEN
        SELECT bp."entity_id", bp."supplier_name",
               (coalesce(bp."is_active", false) AND bp."deleted_at" IS NULL)
          INTO v_owner_entity_id, v_label, v_is_eligible
          FROM "commerce"."business_profiles" AS bp
         WHERE bp."id" = p_operation_id
           AND bp."entity_type" = 'agrovet';
    ELSE
        RETURN QUERY
        SELECT v_type, p_operation_id, NULL::uuid, NULL::text, false, 'operation_type_not_supported'::text;
        RETURN;
    END IF;

    IF NOT FOUND THEN
        RETURN QUERY
        SELECT v_type, p_operation_id, NULL::uuid, NULL::text, false, 'operation_not_found'::text;
        RETURN;
    END IF;

    IF v_is_eligible IS TRUE THEN
        v_reason := NULL;
    ELSIF v_resolver_key IN ('business', 'agrovet') AND EXISTS (
        SELECT 1
          FROM "commerce"."business_profiles" AS bp
         WHERE bp."id" = p_operation_id
           AND bp."deleted_at" IS NOT NULL
    ) THEN
        v_reason := 'operation_deleted';
    ELSE
        v_reason := 'operation_inactive';
    END IF;

    RETURN QUERY
    SELECT v_type, p_operation_id, v_owner_entity_id, v_label,
           coalesce(v_is_eligible, false), v_reason;
END;
$function$;

REVOKE ALL ON FUNCTION "system"."resolve_subscription_operation"(text, uuid)
    FROM PUBLIC, "anon", "authenticated", "service_role";

-- ----------------------------------------------------------------------------
-- Operation-scope contract validation
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."validate_subscription_contract_operation"()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, system
AS $function$
DECLARE
    v_operation record;
BEGIN
    IF NEW."scope_type" <> 'operation' THEN
        RETURN NEW;
    END IF;

    SELECT *
      INTO v_operation
      FROM "system"."resolve_subscription_operation"(
          NEW."operation_type",
          NEW."operation_id"
      );

    IF NOT FOUND OR v_operation."owner_entity_id" IS DISTINCT FROM NEW."owner_entity_id" THEN
        RAISE EXCEPTION 'Operation does not belong to the contract Entity'
            USING ERRCODE = '23514';
    END IF;

    IF v_operation."is_eligible" IS NOT TRUE THEN
        RAISE EXCEPTION 'Operation is not eligible for subscription scope: %',
            v_operation."ineligibility_reason"
            USING ERRCODE = '23514';
    END IF;

    RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION "system"."validate_subscription_contract_operation"()
    FROM PUBLIC, "anon", "authenticated", "service_role";

DROP TRIGGER IF EXISTS "trg_subscription_contracts_operation" ON "system"."subscription_contracts";
CREATE TRIGGER "trg_subscription_contracts_operation"
BEFORE INSERT OR UPDATE OF "operation_type", "operation_id", "owner_entity_id", "scope_type"
ON "system"."subscription_contracts"
FOR EACH ROW EXECUTE FUNCTION "system"."validate_subscription_contract_operation"();

-- ----------------------------------------------------------------------------
-- Effective limit resolution
-- ----------------------------------------------------------------------------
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

-- ----------------------------------------------------------------------------
-- Effective limit collection
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."resolve_effective_limits"(
    "p_entity_id" uuid,
    "p_operation_type" text,
    "p_operation_id" uuid,
    "p_operation_valid" boolean
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, system, core, users, auth
AS $function$
DECLARE
    v_operation_type text := lower(btrim(coalesce(p_operation_type, '')));
    v_limits jsonb;
BEGIN
    WITH applicable AS (
        SELECT DISTINCT pl."limit_key", pl."limit_scope"
          FROM "system"."current_subscription_contracts" AS c
          JOIN "system"."plan_limits" AS pl
            ON pl."plan_id" = c."plan_id"
          JOIN "system"."limit_metrics" AS lm
            ON lm."limit_key" = pl."limit_key"
           AND lm."is_active" IS TRUE
         WHERE c."owner_entity_id" = p_entity_id
           AND (
                 (c."scope_type" = 'entity'
                  AND c."contract_kind" = 'base'
                  AND pl."limit_scope" = 'entity')
                 OR
                 (p_operation_valid IS TRUE
                  AND c."scope_type" = 'entity'
                  AND c."contract_kind" = 'base'
                  AND pl."limit_scope" = 'operation')
                 OR
                 (p_operation_valid IS TRUE
                  AND c."scope_type" = 'operation'
                  AND c."contract_kind" = 'base'
                  AND c."operation_type" = v_operation_type
                  AND c."operation_id" = p_operation_id
                  AND pl."limit_scope" = 'operation')
                 OR
                 (c."scope_type" = 'entity'
                  AND c."contract_kind" = 'addon'
                  AND c."plan_kind" = 'addon'
                  AND c."scope_eligibility" IN ('entity', 'both')
                  AND pl."limit_scope" = 'entity'
                  AND EXISTS (
                      SELECT 1
                        FROM "system"."current_subscription_contracts" AS pc
                       WHERE pc."id" = c."parent_subscription_id"
                  ))
                 OR
                 (p_operation_valid IS TRUE
                  AND c."scope_type" = 'operation'
                  AND c."contract_kind" = 'addon'
                  AND c."operation_type" = v_operation_type
                  AND c."operation_id" = p_operation_id
                  AND pl."limit_scope" = 'operation'
                  AND EXISTS (
                      SELECT 1
                        FROM "system"."current_subscription_contracts" AS pc
                       WHERE pc."id" = c."parent_subscription_id"
                  ))
           )
    )
    SELECT coalesce(
        jsonb_agg(
            jsonb_build_object(
                'limit_key', a."limit_key",
                'scope', a."limit_scope",
                'amount', "system"."get_effective_limit"(
                    p_entity_id,
                    p_operation_type,
                    p_operation_id,
                    a."limit_key",
                    a."limit_scope"
                )
            )
            ORDER BY a."limit_key", a."limit_scope"
        ),
        '[]'::jsonb
    )
    INTO v_limits
    FROM applicable AS a;

    RETURN v_limits;
END;
$function$;

REVOKE ALL ON FUNCTION "system"."resolve_effective_limits"(uuid, text, uuid, boolean)
    FROM PUBLIC, "anon", "authenticated", "service_role";

-- ----------------------------------------------------------------------------
-- Effective entitlement resolver
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."resolve_effective_entitlements"(
    "p_entity_id" uuid,
    "p_operation_type" text DEFAULT NULL,
    "p_operation_id" uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, system, finance, core, users, auth
AS $function$
DECLARE
    v_profile_id uuid;
    v_operation_type text := lower(btrim(coalesce(p_operation_type, '')));
    v_operation_valid boolean := false;
    v_entity_base_caps text[] := ARRAY[]::text[];
    v_operation_base_caps text[] := ARRAY[]::text[];
    v_entity_addon_caps text[] := ARRAY[]::text[];
    v_operation_addon_caps text[] := ARRAY[]::text[];
    v_candidate_caps text[] := ARRAY[]::text[];
    v_entity_caps text[] := ARRAY[]::text[];
    v_operation_caps text[] := ARRAY[]::text[];
    v_pre_filtered_caps text[] := ARRAY[]::text[];
    v_effective_caps text[] := ARRAY[]::text[];
    v_limits jsonb := '[]'::jsonb;
    v_sources jsonb := '[]'::jsonb;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication required'
            USING ERRCODE = '42501';
    END IF;

    SELECT p."id"
      INTO v_profile_id
      FROM "users"."profiles" AS p
     WHERE p."auth_user_id" = auth.uid()
       AND p."is_active" IS TRUE
       AND p."account_status" = 'active';

    IF v_profile_id IS NULL THEN
        RAISE EXCEPTION 'Active authenticated profile not found'
            USING ERRCODE = '42501';
    END IF;

    IF p_entity_id IS NULL THEN
        RAISE EXCEPTION 'Entity is required'
            USING ERRCODE = '22023';
    END IF;

    IF NOT EXISTS (
        SELECT 1
          FROM "core"."entities" AS e
         WHERE e."id" = p_entity_id
           AND e."is_active" IS TRUE
           AND (
               e."owner_id" = v_profile_id
               OR EXISTS (
                   SELECT 1
                     FROM "core"."entity_members" AS em
                    WHERE em."entity_id" = e."id"
                      AND em."profile_id" = v_profile_id
                      AND em."is_active" IS TRUE
                      AND em."membership_status" = 'active'
               )
           )
    ) THEN
        RAISE EXCEPTION 'Caller cannot access this Entity subscription'
            USING ERRCODE = '42501';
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

    -- Candidate capabilities: union first, before dependency/eligibility filters.
    SELECT coalesce(array_agg(DISTINCT x."capability_key"), ARRAY[]::text[])
      INTO v_candidate_caps
      FROM (
          SELECT cap.value AS "capability_key"
            FROM "system"."current_subscription_contracts" AS c
            CROSS JOIN LATERAL "system"."plan_capability_keys"(c."plan_id") AS cap(value)
           WHERE c."owner_entity_id" = p_entity_id
             AND c."scope_type" = 'entity'
             AND c."contract_kind" = 'base'

          UNION

          SELECT cap.value
            FROM "system"."current_subscription_contracts" AS c
            CROSS JOIN LATERAL "system"."plan_capability_keys"(c."plan_id") AS cap(value)
           WHERE v_operation_valid IS TRUE
             AND c."owner_entity_id" = p_entity_id
             AND c."scope_type" = 'operation'
             AND c."contract_kind" = 'base'
             AND c."operation_type" = v_operation_type
             AND c."operation_id" = p_operation_id

          UNION

          SELECT cap.value
            FROM "system"."current_subscription_contracts" AS c
            CROSS JOIN LATERAL "system"."plan_capability_keys"(c."plan_id") AS cap(value)
           WHERE c."owner_entity_id" = p_entity_id
             AND c."scope_type" = 'entity'
             AND c."contract_kind" = 'addon'
             AND EXISTS (
                 SELECT 1
                   FROM "system"."current_subscription_contracts" AS pc
                  WHERE pc."id" = c."parent_subscription_id"
             )

          UNION

          SELECT cap.value
            FROM "system"."current_subscription_contracts" AS c
            CROSS JOIN LATERAL "system"."plan_capability_keys"(c."plan_id") AS cap(value)
           WHERE v_operation_valid IS TRUE
             AND c."owner_entity_id" = p_entity_id
             AND c."scope_type" = 'operation'
             AND c."contract_kind" = 'addon'
             AND c."operation_type" = v_operation_type
             AND c."operation_id" = p_operation_id
             AND EXISTS (
                 SELECT 1
                   FROM "system"."current_subscription_contracts" AS pc
                  WHERE pc."id" = c."parent_subscription_id"
             )
      ) AS x;

    SELECT coalesce(array_agg(DISTINCT cap.value), ARRAY[]::text[])
      INTO v_entity_base_caps
      FROM "system"."current_subscription_contracts" AS c
      CROSS JOIN LATERAL "system"."plan_capability_keys"(c."plan_id") AS cap(value)
     WHERE c."owner_entity_id" = p_entity_id
       AND c."scope_type" = 'entity'
       AND c."contract_kind" = 'base';

    IF v_operation_valid IS TRUE THEN
        SELECT coalesce(array_agg(DISTINCT cap.value), ARRAY[]::text[])
          INTO v_operation_base_caps
          FROM "system"."current_subscription_contracts" AS c
          CROSS JOIN LATERAL "system"."plan_capability_keys"(c."plan_id") AS cap(value)
         WHERE c."owner_entity_id" = p_entity_id
           AND c."scope_type" = 'operation'
           AND c."contract_kind" = 'base'
           AND c."operation_type" = v_operation_type
           AND c."operation_id" = p_operation_id;
    END IF;

    SELECT coalesce(array_agg(DISTINCT cap.value), ARRAY[]::text[])
      INTO v_entity_addon_caps
      FROM "system"."current_subscription_contracts" AS c
      CROSS JOIN LATERAL "system"."plan_capability_keys"(c."plan_id") AS cap(value)
     WHERE c."owner_entity_id" = p_entity_id
       AND c."scope_type" = 'entity'
       AND c."contract_kind" = 'addon'
       AND EXISTS (
           SELECT 1
             FROM "system"."current_subscription_contracts" AS pc
            WHERE pc."id" = c."parent_subscription_id"
       )
       AND NOT EXISTS (
           SELECT 1
             FROM "system"."plan_prerequisites" AS pp
            WHERE pp."plan_id" = c."plan_id"
              AND NOT (pp."requires_capability_key" = ANY(v_candidate_caps))
       );

    IF v_operation_valid IS TRUE THEN
        SELECT coalesce(array_agg(DISTINCT cap.value), ARRAY[]::text[])
          INTO v_operation_addon_caps
          FROM "system"."current_subscription_contracts" AS c
          CROSS JOIN LATERAL "system"."plan_capability_keys"(c."plan_id") AS cap(value)
         WHERE c."owner_entity_id" = p_entity_id
           AND c."scope_type" = 'operation'
           AND c."contract_kind" = 'addon'
           AND c."operation_type" = v_operation_type
           AND c."operation_id" = p_operation_id
           AND EXISTS (
               SELECT 1
                 FROM "system"."current_subscription_contracts" AS pc
                WHERE pc."id" = c."parent_subscription_id"
           )
           AND NOT EXISTS (
               SELECT 1
                 FROM "system"."plan_prerequisites" AS pp
                WHERE pp."plan_id" = c."plan_id"
                  AND NOT (pp."requires_capability_key" = ANY(v_candidate_caps))
           );
    END IF;

    v_entity_caps := ARRAY(
        SELECT DISTINCT unnest(v_entity_base_caps || v_entity_addon_caps)
    );
    v_operation_caps := ARRAY(
        SELECT DISTINCT unnest(v_operation_base_caps || v_operation_addon_caps)
    );
    v_pre_filtered_caps := ARRAY(
        SELECT DISTINCT unnest(v_entity_caps || v_operation_caps)
    );

    IF p_operation_type IS NOT NULL AND v_operation_valid IS NOT TRUE THEN
        v_operation_caps := ARRAY[]::text[];
        v_pre_filtered_caps := ARRAY[]::text[];
        v_effective_caps := ARRAY[]::text[];
        v_limits := '[]'::jsonb;
    ELSE
        WITH RECURSIVE invalid("capability_key") AS (
            SELECT d."capability_key"
              FROM "system"."capability_dependencies" AS d
             WHERE NOT (d."requires_capability_key" = ANY(v_pre_filtered_caps))
            UNION
            SELECT d."capability_key"
              FROM "system"."capability_dependencies" AS d
              JOIN invalid AS i
                ON d."requires_capability_key" = i."capability_key"
        )
        SELECT coalesce(array_agg(value ORDER BY value), ARRAY[]::text[])
          INTO v_effective_caps
          FROM unnest(v_pre_filtered_caps) AS cap(value)
         WHERE value NOT IN (SELECT "capability_key" FROM invalid);

        v_limits := "system"."resolve_effective_limits"(
            p_entity_id,
            p_operation_type,
            p_operation_id,
            v_operation_valid
        );
    END IF;

    SELECT coalesce(
        jsonb_agg(
            DISTINCT jsonb_build_object(
                'subscription_id', c."id",
                'plan_key', c."plan_key",
                'scope_type', c."scope_type",
                'contract_kind', c."contract_kind"
            )
        ),
        '[]'::jsonb
    )
    INTO v_sources
    FROM "system"."current_subscription_contracts" AS c
    WHERE c."owner_entity_id" = p_entity_id
      AND (
          (c."scope_type" = 'entity' AND c."contract_kind" = 'base')
          OR
          (c."scope_type" = 'entity'
           AND c."contract_kind" = 'addon'
           AND EXISTS (
               SELECT 1
                 FROM "system"."current_subscription_contracts" AS pc
                WHERE pc."id" = c."parent_subscription_id"
           ))
          OR
          (v_operation_valid IS TRUE
           AND c."scope_type" = 'operation'
           AND c."operation_type" = v_operation_type
           AND c."operation_id" = p_operation_id)
      );

    RETURN jsonb_build_object(
        'entity_id', p_entity_id,
        'operation', CASE
            WHEN p_operation_type IS NULL THEN NULL::jsonb
            ELSE jsonb_build_object(
                'type', v_operation_type,
                'id', p_operation_id,
                'eligible', v_operation_valid
            )
        END,
        'entity_capabilities', to_jsonb(v_entity_caps),
        'operation_capabilities', to_jsonb(v_operation_caps),
        'effective_capabilities', to_jsonb(v_effective_caps),
        'limits', v_limits,
        'sources', v_sources,
        'computed_at', now()
    );
END;
$function$;

REVOKE ALL ON FUNCTION "system"."resolve_effective_entitlements"(uuid, text, uuid)
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "system"."resolve_effective_entitlements"(uuid, text, uuid)
    TO "authenticated";

-- ----------------------------------------------------------------------------
-- Client-safe availability checks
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

    RETURN EXISTS (
        SELECT 1
          FROM jsonb_array_elements_text(
              coalesce(v_result->'effective_capabilities', '[]'::jsonb)
          ) AS x(value)
         WHERE x.value = v_capability
    );
END;
$function$;

REVOKE ALL ON FUNCTION "system"."has_entitlement"(uuid, text, uuid, text)
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "system"."has_entitlement"(uuid, text, uuid, text)
    TO "authenticated";

CREATE OR REPLACE FUNCTION "system"."assert_entitlement"(
    "p_entity_id" uuid,
    "p_operation_type" text,
    "p_operation_id" uuid,
    "p_capability" text
)
RETURNS void
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, system, auth
AS $function$
BEGIN
    IF NOT "system"."has_entitlement"(
        p_entity_id,
        p_operation_type,
        p_operation_id,
        p_capability
    ) THEN
        RAISE EXCEPTION 'Required subscription entitlement is not available'
            USING ERRCODE = '42501';
    END IF;
END;
$function$;

REVOKE ALL ON FUNCTION "system"."assert_entitlement"(uuid, text, uuid, text)
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "system"."assert_entitlement"(uuid, text, uuid, text)
    TO "authenticated";

-- ----------------------------------------------------------------------------
-- Coverage read for future purchase validation
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."resolve_subscription_coverage"(
    "p_entity_id" uuid,
    "p_operation_type" text DEFAULT NULL,
    "p_operation_id" uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, system, auth
AS $function$
    SELECT "system"."resolve_effective_entitlements"(
        p_entity_id,
        p_operation_type,
        p_operation_id
    )
$function$;

REVOKE ALL ON FUNCTION "system"."resolve_subscription_coverage"(uuid, text, uuid)
    FROM PUBLIC, "anon", "authenticated", "service_role";

COMMIT;
