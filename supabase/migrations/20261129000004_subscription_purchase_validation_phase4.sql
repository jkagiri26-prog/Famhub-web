-- ============================================================================
-- 20261129000004_subscription_purchase_validation_phase4
-- ----------------------------------------------------------------------------
-- Phase 4: server-side purchase validation, scope coverage and overlap.
--
-- Validation happens before any Finance cycle, invoice, obligation or payment
-- attempt is created. Finance remains the only payment truth.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- Validation response helper
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."subscription_validation_response"(
    "p_decision" text,
    "p_reason" text,
    "p_entity" uuid,
    "p_scope" text,
    "p_plan" uuid,
    "p_plan_key" text,
    "p_contract_kind" text,
    "p_operation_type" text,
    "p_operation_id" uuid,
    "p_parent" uuid,
    "p_existing" jsonb DEFAULT '{}'::jsonb,
    "p_requested" jsonb DEFAULT '{}'::jsonb,
    "p_net_new_caps" jsonb DEFAULT '[]'::jsonb,
    "p_net_new_limits" jsonb DEFAULT '[]'::jsonb,
    "p_overlap_caps" jsonb DEFAULT '[]'::jsonb,
    "p_overlap_limits" jsonb DEFAULT '[]'::jsonb,
    "p_prereq" jsonb DEFAULT '[]'::jsonb,
    "p_matching" uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, system
AS $function$
    SELECT jsonb_build_object(
        'decision', p_decision,
        'reason_code', p_reason,
        'owner_entity_id', p_entity,
        'scope_type', p_scope,
        'plan_id', p_plan,
        'plan_key', p_plan_key,
        'contract_kind', p_contract_kind,
        'operation_type', p_operation_type,
        'operation_id', p_operation_id,
        'parent_subscription_id', p_parent,
        'existing_coverage', coalesce(p_existing, '{}'::jsonb),
        'requested_coverage', coalesce(p_requested, '{}'::jsonb),
        'net_new_capabilities', coalesce(p_net_new_caps, '[]'::jsonb),
        'net_new_limits', coalesce(p_net_new_limits, '[]'::jsonb),
        'overlap_capabilities', coalesce(p_overlap_caps, '[]'::jsonb),
        'overlap_limits', coalesce(p_overlap_limits, '[]'::jsonb),
        'prerequisite_failures', coalesce(p_prereq, '[]'::jsonb),
        'matching_contract_id', p_matching,
        'validation_timestamp', now()
    )
$function$;

REVOKE ALL ON FUNCTION "system"."subscription_validation_response"(
    text, text, uuid, text, uuid, text, text, text, uuid, uuid,
    jsonb, jsonb, jsonb, jsonb, jsonb, jsonb, jsonb, uuid
) FROM PUBLIC, "anon", "authenticated", "service_role";

-- ----------------------------------------------------------------------------
-- Capability dependency filter
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."subscription_valid_capabilities"(
    "p_candidate_capabilities" text[]
)
RETURNS text[]
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, system
AS $function$
    WITH RECURSIVE invalid("capability_key") AS (
        SELECT d."capability_key"
          FROM "system"."capability_dependencies" AS d
         WHERE NOT (d."requires_capability_key" = ANY (p_candidate_capabilities))
        UNION
        SELECT d."capability_key"
          FROM "system"."capability_dependencies" AS d
          JOIN invalid AS i
            ON d."requires_capability_key" = i."capability_key"
    )
    SELECT coalesce(array_agg(cap ORDER BY cap), ARRAY[]::text[])
      FROM unnest(p_candidate_capabilities) AS cap
     WHERE cap NOT IN (SELECT "capability_key" FROM invalid)
$function$;

REVOKE ALL ON FUNCTION "system"."subscription_valid_capabilities"(text[])
    FROM PUBLIC, "anon", "authenticated", "service_role";

-- ----------------------------------------------------------------------------
-- Billing administrator assertion
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."assert_entity_billing_administrator"(
    "p_entity_id" uuid
)
RETURNS void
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
                      AND em."can_manage" IS TRUE
               )
           )
    ) THEN
        RAISE EXCEPTION 'Caller cannot administer billing for this Entity'
            USING ERRCODE = '42501';
    END IF;
END;
$function$;

REVOKE ALL ON FUNCTION "system"."assert_entity_billing_administrator"(uuid)
    FROM PUBLIC, "anon", "authenticated", "service_role";

-- ----------------------------------------------------------------------------
-- Purchase validator
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."validate_subscription_purchase"(
    "p_contract_kind" text,
    "p_scope_type" text,
    "p_plan_id" uuid,
    "p_owner_entity_id" uuid,
    "p_operation_type" text DEFAULT NULL,
    "p_operation_id" uuid DEFAULT NULL,
    "p_parent_subscription_id" uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, system, finance, core, users, auth
AS $function$
DECLARE
    v_contract_kind text := lower(btrim(coalesce(p_contract_kind, '')));
    v_scope_type text := lower(btrim(coalesce(p_scope_type, '')));
    v_operation_type text := lower(btrim(coalesce(p_operation_type, '')));
    v_plan system.subscription_plans%ROWTYPE;
    v_entity core.entities%ROWTYPE;
    v_operation record;
    v_parent system.subscription_contracts%ROWTYPE;
    v_parent_plan_key text;
    v_live_contract record;
    v_existing jsonb;
    v_active_caps text[] := ARRAY[]::text[];
    v_existing_caps text[] := ARRAY[]::text[];
    v_pending_caps text[] := ARRAY[]::text[];
    v_existing_limits jsonb := '[]'::jsonb;
    v_requested_caps text[] := ARRAY[]::text[];
    v_requested_limits jsonb := '[]'::jsonb;
    v_candidate_caps text[] := ARRAY[]::text[];
    v_valid_candidate text[] := ARRAY[]::text[];
    v_valid_requested text[] := ARRAY[]::text[];
    v_invalid_requested text[] := ARRAY[]::text[];
    v_net_new_caps text[] := ARRAY[]::text[];
    v_overlap_caps text[] := ARRAY[]::text[];
    v_net_new_limits jsonb := '[]'::jsonb;
    v_overlap_limits jsonb := '[]'::jsonb;
    v_prereq_failures jsonb := '[]'::jsonb;
    v_existing_summary jsonb := '{}'::jsonb;
    v_requested_summary jsonb := '{}'::jsonb;
    v_prereq record;
    v_limit_row record;
    v_cap text;
    v_existing_amount numeric;
    v_new_amount numeric;
    v_net_amount numeric;
    v_entity_cap numeric;
    v_unknown_count bigint := 0;
    v_legacy_unknown_count bigint := 0;
    v_inactive_limit_count bigint := 0;
    v_operation_coverage_exists boolean := false;
    v_pending_limit_overlap boolean := false;
BEGIN
    IF v_contract_kind NOT IN ('base', 'addon')
       OR v_scope_type NOT IN ('entity', 'operation')
       OR p_plan_id IS NULL
       OR p_owner_entity_id IS NULL THEN
        RETURN system.subscription_validation_response(
            'rejected', 'invalid_request', p_owner_entity_id, v_scope_type,
            p_plan_id, NULL, v_contract_kind, v_operation_type,
            p_operation_id, p_parent_subscription_id
        );
    END IF;

    IF v_scope_type = 'entity' THEN
        IF p_operation_type IS NOT NULL
           OR p_operation_id IS NOT NULL
           OR p_parent_subscription_id IS NOT NULL THEN
            RETURN system.subscription_validation_response(
                'rejected', 'invalid_scope_fields', p_owner_entity_id, v_scope_type,
                p_plan_id, NULL, v_contract_kind, v_operation_type,
                p_operation_id, p_parent_subscription_id
            );
        END IF;

        IF v_contract_kind = 'addon' THEN
            RETURN system.subscription_validation_response(
                'rejected', 'unsupported_addon_scope', p_owner_entity_id, v_scope_type,
                p_plan_id, NULL, v_contract_kind, v_operation_type,
                p_operation_id, p_parent_subscription_id
            );
        END IF;
    ELSE
        IF v_operation_type = '' OR p_operation_id IS NULL THEN
            RETURN system.subscription_validation_response(
                'rejected', 'invalid_scope_fields', p_owner_entity_id, v_scope_type,
                p_plan_id, NULL, v_contract_kind, v_operation_type,
                p_operation_id, p_parent_subscription_id
            );
        END IF;

        IF v_contract_kind = 'base' AND p_parent_subscription_id IS NOT NULL THEN
            RETURN system.subscription_validation_response(
                'rejected', 'invalid_parent', p_owner_entity_id, v_scope_type,
                p_plan_id, NULL, v_contract_kind, v_operation_type,
                p_operation_id, p_parent_subscription_id
            );
        END IF;

        IF v_contract_kind = 'addon' AND p_parent_subscription_id IS NULL THEN
            RETURN system.subscription_validation_response(
                'rejected', 'invalid_parent', p_owner_entity_id, v_scope_type,
                p_plan_id, NULL, v_contract_kind, v_operation_type,
                p_operation_id, p_parent_subscription_id
            );
        END IF;
    END IF;

    SELECT * INTO v_plan
      FROM system.subscription_plans AS sp
     WHERE sp.id = p_plan_id
       AND sp.is_active IS TRUE;

    IF NOT FOUND THEN
        RETURN system.subscription_validation_response(
            'rejected', 'plan_not_found', p_owner_entity_id, v_scope_type,
            p_plan_id, NULL, v_contract_kind, v_operation_type,
            p_operation_id, p_parent_subscription_id
        );
    END IF;

    IF (v_contract_kind = 'base' AND v_plan.plan_kind <> 'base')
       OR (v_contract_kind = 'addon' AND v_plan.plan_kind <> 'addon') THEN
        RETURN system.subscription_validation_response(
            'rejected', 'plan_kind_mismatch', p_owner_entity_id, v_scope_type,
            p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
            p_operation_id, p_parent_subscription_id
        );
    END IF;

    IF (v_scope_type = 'entity' AND v_plan.scope_eligibility NOT IN ('entity', 'both'))
       OR (v_scope_type = 'operation' AND v_plan.scope_eligibility NOT IN ('operation', 'both')) THEN
        RETURN system.subscription_validation_response(
            'rejected', 'scope_ineligible', p_owner_entity_id, v_scope_type,
            p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
            p_operation_id, p_parent_subscription_id
        );
    END IF;

    IF v_plan.billing_cycle NOT IN ('monthly', 'quarterly', 'yearly')
       OR v_plan.currency <> 'KES'
       OR v_plan.amount <= 0 THEN
        RETURN system.subscription_validation_response(
            'rejected', 'plan_not_purchasable', p_owner_entity_id, v_scope_type,
            p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
            p_operation_id, p_parent_subscription_id
        );
    END IF;

    SELECT * INTO v_entity
      FROM core.entities AS e
     WHERE e.id = p_owner_entity_id
       AND e.is_active IS TRUE;

    IF NOT FOUND THEN
        RETURN system.subscription_validation_response(
            'rejected', 'entity_not_found', p_owner_entity_id, v_scope_type,
            p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
            p_operation_id, p_parent_subscription_id
        );
    END IF;

    IF v_scope_type = 'operation' THEN
        SELECT *
          INTO v_operation
          FROM system.resolve_subscription_operation(v_operation_type, p_operation_id);

        IF v_operation.is_eligible IS NOT TRUE THEN
            RETURN system.subscription_validation_response(
                'rejected',
                coalesce(v_operation.ineligibility_reason, 'operation_ineligible'),
                p_owner_entity_id, v_scope_type, p_plan_id, v_plan.plan_key,
                v_contract_kind, v_operation_type, p_operation_id,
                p_parent_subscription_id
            );
        END IF;

        IF v_operation.owner_entity_id IS DISTINCT FROM p_owner_entity_id THEN
            RETURN system.subscription_validation_response(
                'rejected', 'operation_entity_mismatch', p_owner_entity_id, v_scope_type,
                p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
                p_operation_id, p_parent_subscription_id
            );
        END IF;
    END IF;

    IF v_contract_kind = 'addon' THEN
        SELECT * INTO v_parent
          FROM system.subscription_contracts AS c
         WHERE c.id = p_parent_subscription_id;

        IF NOT FOUND THEN
            RETURN system.subscription_validation_response(
                'rejected', 'parent_not_found', p_owner_entity_id, v_scope_type,
                p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
                p_operation_id, p_parent_subscription_id
            );
        END IF;

        IF v_parent.owner_entity_id IS DISTINCT FROM p_owner_entity_id THEN
            RETURN system.subscription_validation_response(
                'rejected', 'parent_entity_mismatch', p_owner_entity_id, v_scope_type,
                p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
                p_operation_id, p_parent_subscription_id
            );
        END IF;

        IF v_parent.contract_kind <> 'base' THEN
            RETURN system.subscription_validation_response(
                'rejected', 'parent_not_base', p_owner_entity_id, v_scope_type,
                p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
                p_operation_id, p_parent_subscription_id
            );
        END IF;

        IF v_parent.status NOT IN ('pending', 'active') THEN
            RETURN system.subscription_validation_response(
                'rejected', 'parent_not_current', p_owner_entity_id, v_scope_type,
                p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
                p_operation_id, p_parent_subscription_id
            );
        END IF;

        IF v_parent.scope_type NOT IN ('entity', 'operation') THEN
            RETURN system.subscription_validation_response(
                'rejected', 'parent_scope_invalid', p_owner_entity_id, v_scope_type,
                p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
                p_operation_id, p_parent_subscription_id
            );
        END IF;

        IF v_parent.scope_type = 'operation'
           AND (v_parent.operation_type <> v_operation_type
                OR v_parent.operation_id <> p_operation_id) THEN
            RETURN system.subscription_validation_response(
                'rejected', 'parent_operation_mismatch', p_owner_entity_id, v_scope_type,
                p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
                p_operation_id, p_parent_subscription_id
            );
        END IF;

        IF v_plan.required_base_plan_key IS NOT NULL THEN
            SELECT p.plan_key INTO v_parent_plan_key
              FROM system.subscription_plans AS p
             WHERE p.id = v_parent.plan_id;

            IF v_parent_plan_key IS DISTINCT FROM v_plan.required_base_plan_key THEN
                RETURN system.subscription_validation_response(
                    'rejected', 'required_base_plan_missing', p_owner_entity_id, v_scope_type,
                    p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
                    p_operation_id, p_parent_subscription_id
                );
            END IF;
        END IF;
    END IF;

    -- Existing live base contract protection.
    IF v_contract_kind = 'base' THEN
        SELECT c.id, c.plan_id, c.status
          INTO v_live_contract
          FROM system.subscription_contracts AS c
         WHERE c.owner_entity_id = p_owner_entity_id
           AND c.contract_kind = 'base'
           AND c.scope_type = v_scope_type
           AND (
               v_scope_type = 'entity'
               OR (c.operation_type = v_operation_type AND c.operation_id = p_operation_id)
           )
           AND c.status IN ('pending', 'active', 'suspended', 'requires_review', 'scope_detached')
         ORDER BY c.created_at DESC, c.id DESC
         LIMIT 1;

        IF FOUND THEN
            IF v_live_contract.plan_id = p_plan_id
               AND v_live_contract.status IN ('pending', 'active') THEN
                RETURN system.subscription_validation_response(
                    'allowed', 'idempotent_reuse', p_owner_entity_id, v_scope_type,
                    p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
                    p_operation_id, p_parent_subscription_id, '{}'::jsonb,
                    '{}'::jsonb, '[]'::jsonb, '[]'::jsonb, '[]'::jsonb,
                    '[]'::jsonb, '[]'::jsonb, v_live_contract.id
                );
            END IF;

            IF v_live_contract.plan_id <> p_plan_id THEN
                RETURN system.subscription_validation_response(
                    'rejected',
                    CASE WHEN v_live_contract.status = 'pending'
                         THEN 'pending_base_conflict'
                         ELSE 'active_base_conflict' END,
                    p_owner_entity_id, v_scope_type, p_plan_id, v_plan.plan_key,
                    v_contract_kind, v_operation_type, p_operation_id,
                    p_parent_subscription_id, '{}'::jsonb, '{}'::jsonb,
                    '[]'::jsonb, '[]'::jsonb, '[]'::jsonb, '[]'::jsonb,
                    '[]'::jsonb, v_live_contract.id
                );
            END IF;

            RETURN system.subscription_validation_response(
                'rejected', 'base_contract_not_current', p_owner_entity_id, v_scope_type,
                p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
                p_operation_id, p_parent_subscription_id, '{}'::jsonb,
                '{}'::jsonb, '[]'::jsonb, '[]'::jsonb, '[]'::jsonb,
                '[]'::jsonb, '[]'::jsonb, v_live_contract.id
            );
        END IF;
    END IF;

    -- Existing equivalent add-on protection.
    IF v_contract_kind = 'addon' THEN
        SELECT c.id, c.plan_id, c.status
          INTO v_live_contract
          FROM system.subscription_contracts AS c
         WHERE c.owner_entity_id = p_owner_entity_id
           AND c.contract_kind = 'addon'
           AND c.scope_type = 'operation'
           AND c.operation_type = v_operation_type
           AND c.operation_id = p_operation_id
           AND c.parent_subscription_id = p_parent_subscription_id
           AND c.plan_id = p_plan_id
           AND c.status IN ('pending', 'active', 'suspended', 'requires_review', 'scope_detached')
         ORDER BY c.created_at DESC, c.id DESC
         LIMIT 1;

        IF FOUND THEN
            IF v_live_contract.status IN ('pending', 'active') THEN
                RETURN system.subscription_validation_response(
                    'allowed', 'idempotent_reuse', p_owner_entity_id, v_scope_type,
                    p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
                    p_operation_id, p_parent_subscription_id, '{}'::jsonb,
                    '{}'::jsonb, '[]'::jsonb, '[]'::jsonb, '[]'::jsonb,
                    '[]'::jsonb, '[]'::jsonb, v_live_contract.id
                );
            END IF;

            RETURN system.subscription_validation_response(
                'rejected', 'addon_contract_not_current', p_owner_entity_id, v_scope_type,
                p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
                p_operation_id, p_parent_subscription_id, '{}'::jsonb,
                '{}'::jsonb, '[]'::jsonb, '[]'::jsonb, '[]'::jsonb,
                '[]'::jsonb, '[]'::jsonb, v_live_contract.id
            );
        END IF;
    END IF;

    -- Entity-wide purchase after operation-specific coverage is an overlap case.
    IF v_scope_type = 'entity' AND v_contract_kind = 'base' THEN
        SELECT EXISTS (
            SELECT 1
              FROM system.subscription_contracts AS c
             WHERE c.owner_entity_id = p_owner_entity_id
               AND c.scope_type = 'operation'
               AND c.status IN ('pending', 'active', 'suspended', 'requires_review')
        )
        INTO v_operation_coverage_exists;
    END IF;

    -- Existing active coverage from the canonical Phase 2 resolver.
    v_existing := system.resolve_subscription_coverage(
        p_owner_entity_id,
        CASE WHEN v_scope_type = 'operation' THEN v_operation_type ELSE NULL END,
        CASE WHEN v_scope_type = 'operation' THEN p_operation_id ELSE NULL END
    );

    SELECT coalesce(array_agg(value), ARRAY[]::text[])
      INTO v_active_caps
      FROM jsonb_array_elements_text(
          coalesce(v_existing->'effective_capabilities', '[]'::jsonb)
      ) AS x(value);

    v_existing_caps := v_active_caps;
    v_existing_limits := coalesce(v_existing->'limits', '[]'::jsonb);

    -- Pending contracts contribute overlap protection.
    IF v_scope_type = 'operation' THEN
        SELECT coalesce(array_agg(DISTINCT cap.value), ARRAY[]::text[])
          INTO v_pending_caps
          FROM system.subscription_contracts AS c
          CROSS JOIN LATERAL system.plan_capability_keys(c.plan_id) AS cap(value)
         WHERE c.owner_entity_id = p_owner_entity_id
           AND c.status = 'pending'
           AND (
               (c.scope_type = 'entity' AND c.contract_kind = 'base')
               OR
               (c.scope_type = 'operation'
                AND c.operation_type = v_operation_type
                AND c.operation_id = p_operation_id)
           );

        v_existing_caps := ARRAY(
            SELECT DISTINCT unnest(v_existing_caps || coalesce(v_pending_caps, ARRAY[]::text[]))
        );
    END IF;

    -- Requested typed capability keys must exist in the active catalog.
    SELECT count(*)
      INTO v_unknown_count
      FROM system.plan_entitlements AS pe
      LEFT JOIN system.capability_catalog AS cc
        ON cc.capability_key = pe.capability_key
       AND cc.is_active IS TRUE
     WHERE pe.plan_id = p_plan_id
       AND cc.capability_key IS NULL;

    SELECT count(*)
      INTO v_legacy_unknown_count
      FROM system.subscription_plans AS p
      CROSS JOIN LATERAL system.plan_capabilities(p.features_json) AS cap(value)
      LEFT JOIN system.capability_catalog AS cc
        ON cc.capability_key = lower(btrim(cap.value))
       AND cc.is_active IS TRUE
     WHERE p.id = p_plan_id
       AND cap.value IS NOT NULL
       AND btrim(cap.value) <> ''
       AND cc.capability_key IS NULL;

    IF v_unknown_count + v_legacy_unknown_count > 0 THEN
        RETURN system.subscription_validation_response(
            'rejected', 'unknown_capability', p_owner_entity_id, v_scope_type,
            p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
            p_operation_id, p_parent_subscription_id
        );
    END IF;

    SELECT coalesce(array_agg(DISTINCT cap), ARRAY[]::text[])
      INTO v_requested_caps
      FROM system.plan_capability_keys(p_plan_id) AS cap;

    SELECT count(*)
      INTO v_inactive_limit_count
      FROM system.plan_limits AS pl
      LEFT JOIN system.limit_metrics AS lm
        ON lm.limit_key = pl.limit_key
       AND lm.is_active IS TRUE
     WHERE pl.plan_id = p_plan_id
       AND lm.limit_key IS NULL;

    IF v_inactive_limit_count > 0 THEN
        RETURN system.subscription_validation_response(
            'rejected', 'limit_metric_inactive', p_owner_entity_id, v_scope_type,
            p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
            p_operation_id, p_parent_subscription_id
        );
    END IF;

    SELECT coalesce(
        jsonb_agg(
            jsonb_build_object(
                'limit_key', pl.limit_key,
                'scope', pl.limit_scope,
                'amount', pl.amount,
                'aggregation', pl.aggregation
            )
            ORDER BY pl.limit_key, pl.limit_scope
        ),
        '[]'::jsonb
    )
    INTO v_requested_limits
    FROM system.plan_limits AS pl
    JOIN system.limit_metrics AS lm
      ON lm.limit_key = pl.limit_key
     AND lm.is_active IS TRUE
    WHERE pl.plan_id = p_plan_id;

    IF coalesce(array_length(v_requested_caps, 1), 0) = 0
       AND jsonb_array_length(v_requested_limits) = 0 THEN
        RETURN system.subscription_validation_response(
            'rejected', 'empty_plan', p_owner_entity_id, v_scope_type,
            p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
            p_operation_id, p_parent_subscription_id
        );
    END IF;

    IF EXISTS (
        SELECT 1
          FROM jsonb_array_elements(v_requested_limits) AS l(value)
         WHERE l.value->>'aggregation' NOT IN ('additive', 'max', 'min')
    ) THEN
        RETURN system.subscription_validation_response(
            'rejected', 'unsupported_aggregation', p_owner_entity_id, v_scope_type,
            p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
            p_operation_id, p_parent_subscription_id
        );
    END IF;

    IF v_scope_type = 'operation' AND EXISTS (
        SELECT 1
          FROM jsonb_array_elements(v_requested_limits) AS l(value)
         WHERE l.value->>'scope' = 'entity'
    ) THEN
        RETURN system.subscription_validation_response(
            'rejected', 'operation_scope_cannot_extend_entity_cap',
            p_owner_entity_id, v_scope_type, p_plan_id, v_plan.plan_key,
            v_contract_kind, v_operation_type, p_operation_id,
            p_parent_subscription_id
        );
    END IF;

    v_existing_summary := jsonb_build_object(
        'capabilities', to_jsonb(v_existing_caps),
        'limits', v_existing_limits
    );
    v_requested_summary := jsonb_build_object(
        'capabilities', to_jsonb(v_requested_caps),
        'limits', v_requested_limits
    );

    -- Plan prerequisites must already be active before this purchase.
    FOR v_prereq IN
        SELECT requires_capability_key
          FROM system.plan_prerequisites
         WHERE plan_id = p_plan_id
    LOOP
        IF NOT (v_prereq.requires_capability_key = ANY (v_active_caps)) THEN
            v_prereq_failures := v_prereq_failures || jsonb_build_array(
                jsonb_build_object(
                    'type', 'plan_prerequisite',
                    'capability_key', v_prereq.requires_capability_key
                )
            );
        END IF;
    END LOOP;

    IF jsonb_array_length(v_prereq_failures) > 0 THEN
        RETURN system.subscription_validation_response(
            'rejected', 'plan_prerequisite_missing', p_owner_entity_id, v_scope_type,
            p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
            p_operation_id, p_parent_subscription_id, v_existing_summary,
            v_requested_summary, '[]'::jsonb, '[]'::jsonb, '[]'::jsonb,
            '[]'::jsonb, v_prereq_failures, NULL
        );
    END IF;

    -- Capability dependencies must be satisfiable by existing or requested coverage.
    v_candidate_caps := ARRAY(
        SELECT DISTINCT unnest(v_existing_caps || v_requested_caps)
    );
    v_valid_candidate := system.subscription_valid_capabilities(v_candidate_caps);
    v_valid_requested := ARRAY(
        SELECT unnest(v_requested_caps)
        INTERSECT
        SELECT unnest(v_valid_candidate)
    );
    v_invalid_requested := ARRAY(
        SELECT unnest(v_requested_caps)
        EXCEPT
        SELECT unnest(v_valid_requested)
    );

    IF coalesce(array_length(v_invalid_requested, 1), 0) > 0 THEN
        FOR v_cap IN SELECT unnest(v_invalid_requested) LOOP
            v_prereq_failures := v_prereq_failures || jsonb_build_array(
                jsonb_build_object(
                    'type', 'capability_dependency',
                    'capability_key', v_cap
                )
            );
        END LOOP;

        RETURN system.subscription_validation_response(
            'rejected', 'capability_dependency_missing', p_owner_entity_id, v_scope_type,
            p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
            p_operation_id, p_parent_subscription_id, v_existing_summary,
            v_requested_summary, '[]'::jsonb, '[]'::jsonb, '[]'::jsonb,
            '[]'::jsonb, v_prereq_failures, NULL
        );
    END IF;

    v_net_new_caps := ARRAY(
        SELECT unnest(v_valid_requested)
        EXCEPT
        SELECT unnest(v_existing_caps)
    );
    v_overlap_caps := ARRAY(
        SELECT unnest(v_valid_requested)
        INTERSECT
        SELECT unnest(v_existing_caps)
    );

    -- Pending contracts also protect limit coverage.
    IF v_scope_type = 'operation' THEN
        SELECT EXISTS (
            SELECT 1
              FROM system.subscription_contracts AS c
              JOIN system.plan_limits AS pl
                ON pl.plan_id = c.plan_id
              CROSS JOIN jsonb_array_elements(v_requested_limits) AS r(value)
             WHERE c.owner_entity_id = p_owner_entity_id
               AND c.status = 'pending'
               AND (
                   (c.scope_type = 'entity' AND c.contract_kind = 'base')
                   OR (c.scope_type = 'operation'
                       AND c.operation_type = v_operation_type
                       AND c.operation_id = p_operation_id)
               )
               AND pl.limit_key = r.value->>'limit_key'
               AND pl.limit_scope = r.value->>'scope'
        )
        INTO v_pending_limit_overlap;
    END IF;

    FOR v_limit_row IN
        SELECT (value->>'limit_key') AS limit_key,
               (value->>'scope') AS limit_scope,
               (value->>'amount')::numeric AS amount,
               (value->>'aggregation') AS aggregation
          FROM jsonb_array_elements(v_requested_limits) AS l(value)
    LOOP
        v_existing_amount := system.get_effective_limit(
            p_owner_entity_id,
            CASE WHEN v_scope_type = 'operation' THEN v_operation_type ELSE NULL END,
            CASE WHEN v_scope_type = 'operation' THEN p_operation_id ELSE NULL END,
            v_limit_row.limit_key,
            v_limit_row.limit_scope
        );

        IF v_scope_type = 'operation' AND v_limit_row.limit_scope = 'operation' THEN
            v_entity_cap := system.get_effective_limit(
                p_owner_entity_id,
                NULL,
                NULL,
                v_limit_row.limit_key,
                'entity'
            );

            IF v_entity_cap IS NOT NULL THEN
                IF v_limit_row.aggregation = 'additive' THEN
                    v_new_amount := coalesce(v_existing_amount, 0) + v_limit_row.amount;
                ELSIF v_limit_row.aggregation = 'max' THEN
                    v_new_amount := greatest(coalesce(v_existing_amount, 0), v_limit_row.amount);
                ELSE
                    v_new_amount := least(coalesce(v_existing_amount, v_limit_row.amount), v_limit_row.amount);
                END IF;

                IF v_new_amount > v_entity_cap THEN
                    RETURN system.subscription_validation_response(
                        'rejected', 'operation_allowance_exceeds_entity_cap',
                        p_owner_entity_id, v_scope_type, p_plan_id, v_plan.plan_key,
                        v_contract_kind, v_operation_type, p_operation_id,
                        p_parent_subscription_id, v_existing_summary,
                        v_requested_summary, '[]'::jsonb, '[]'::jsonb,
                        '[]'::jsonb, '[]'::jsonb, '[]'::jsonb, NULL
                    );
                END IF;
            END IF;
        END IF;

        IF v_existing_amount IS NULL THEN
            v_new_amount := v_limit_row.amount;
            IF v_limit_row.aggregation IN ('additive', 'max') THEN
                v_net_amount := v_limit_row.amount;
            ELSE
                v_net_amount := 0;
            END IF;
        ELSE
            IF v_limit_row.aggregation = 'additive' THEN
                v_new_amount := v_existing_amount + v_limit_row.amount;
                v_net_amount := v_limit_row.amount;
            ELSIF v_limit_row.aggregation = 'max' THEN
                v_new_amount := greatest(v_existing_amount, v_limit_row.amount);
                v_net_amount := greatest(0, v_limit_row.amount - v_existing_amount);
            ELSE
                v_new_amount := least(v_existing_amount, v_limit_row.amount);
                v_net_amount := 0;
            END IF;
        END IF;

        IF v_net_amount > 0 THEN
            v_net_new_limits := v_net_new_limits || jsonb_build_array(
                jsonb_build_object(
                    'limit_key', v_limit_row.limit_key,
                    'scope', v_limit_row.limit_scope,
                    'existing', v_existing_amount,
                    'requested', v_limit_row.amount,
                    'resulting', v_new_amount,
                    'net_new', v_net_amount,
                    'aggregation', v_limit_row.aggregation
                )
            );
        ELSE
            v_overlap_limits := v_overlap_limits || jsonb_build_array(
                jsonb_build_object(
                    'limit_key', v_limit_row.limit_key,
                    'scope', v_limit_row.limit_scope,
                    'existing', v_existing_amount,
                    'requested', v_limit_row.amount,
                    'resulting', v_new_amount,
                    'net_new', 0,
                    'aggregation', v_limit_row.aggregation,
                    'reason', 'no_increase'
                )
            );
        END IF;
    END LOOP;

    IF v_pending_limit_overlap THEN
        v_overlap_limits := v_overlap_limits || jsonb_build_array(
            jsonb_build_object(
                'source', 'pending_contract',
                'reason', 'pending_limit_coverage'
            )
        );
    END IF;

    IF coalesce(array_length(v_net_new_caps, 1), 0) = 0
       AND jsonb_array_length(v_net_new_limits) = 0 THEN
        RETURN system.subscription_validation_response(
            'rejected', 'no_net_new_coverage', p_owner_entity_id, v_scope_type,
            p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
            p_operation_id, p_parent_subscription_id, v_existing_summary,
            v_requested_summary, to_jsonb(v_net_new_caps), v_net_new_limits,
            to_jsonb(v_overlap_caps), v_overlap_limits, v_prereq_failures, NULL
        );
    END IF;

    IF v_operation_coverage_exists THEN
        RETURN system.subscription_validation_response(
            'review_required', 'operation_scope_coverage_exists',
            p_owner_entity_id, v_scope_type, p_plan_id, v_plan.plan_key,
            v_contract_kind, v_operation_type, p_operation_id,
            p_parent_subscription_id, v_existing_summary, v_requested_summary,
            to_jsonb(v_net_new_caps), v_net_new_limits, to_jsonb(v_overlap_caps),
            v_overlap_limits, v_prereq_failures, NULL
        );
    END IF;

    IF v_pending_limit_overlap THEN
        RETURN system.subscription_validation_response(
            'review_required', 'pending_contract_overlap', p_owner_entity_id,
            v_scope_type, p_plan_id, v_plan.plan_key, v_contract_kind,
            v_operation_type, p_operation_id, p_parent_subscription_id,
            v_existing_summary, v_requested_summary, to_jsonb(v_net_new_caps),
            v_net_new_limits, to_jsonb(v_overlap_caps), v_overlap_limits,
            v_prereq_failures, NULL
        );
    END IF;

    IF coalesce(array_length(v_overlap_caps, 1), 0) > 0
       OR jsonb_array_length(v_overlap_limits) > 0 THEN
        RETURN system.subscription_validation_response(
            'review_required', 'partial_overlap', p_owner_entity_id, v_scope_type,
            p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
            p_operation_id, p_parent_subscription_id, v_existing_summary,
            v_requested_summary, to_jsonb(v_net_new_caps), v_net_new_limits,
            to_jsonb(v_overlap_caps), v_overlap_limits, v_prereq_failures, NULL
        );
    END IF;

    RETURN system.subscription_validation_response(
        'allowed', 'valid_new_coverage', p_owner_entity_id, v_scope_type,
        p_plan_id, v_plan.plan_key, v_contract_kind, v_operation_type,
        p_operation_id, p_parent_subscription_id, v_existing_summary,
        v_requested_summary, to_jsonb(v_net_new_caps), v_net_new_limits,
        to_jsonb(v_overlap_caps), v_overlap_limits, v_prereq_failures, NULL
    );
END;
$function$;

REVOKE ALL ON FUNCTION "system"."validate_subscription_purchase"(
    text, text, uuid, uuid, text, uuid, uuid
) FROM PUBLIC, "anon", "authenticated", "service_role";

COMMIT;
