-- ============================================================================
-- 20261129000005_subscription_purchase_wrappers_phase4
-- ----------------------------------------------------------------------------
-- Phase 4 purchase creation wrappers. Every authenticated wrapper validates
-- scope, coverage and overlap before creating a contract or Finance cycle.
-- ============================================================================

BEGIN;

-- Entity-scoped sequence is not a per-contract initial indicator.
ALTER TABLE finance.subscription_cycles
    DROP CONSTRAINT IF EXISTS subscription_cycles_initial_sequence_check;

-- Replace billing-account/plan/period uniqueness with contract-scoped
-- uniqueness. Legacy contract-less cycles retain their own partial index.
DROP INDEX IF EXISTS finance.subscription_cycles_billing_plan_period_key;

CREATE UNIQUE INDEX IF NOT EXISTS subscription_cycles_subscription_plan_period_key
    ON finance.subscription_cycles (subscription_id, plan_id, period_start)
    WHERE subscription_id IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS subscription_cycles_legacy_billing_plan_period_key
    ON finance.subscription_cycles (billing_account_id, plan_id, period_start)
    WHERE subscription_id IS NULL;

CREATE OR REPLACE FUNCTION "finance"."create_scoped_subscription_cycle"(
    "p_subscription_id" uuid,
    "p_billing_account_id" uuid,
    "p_plan_id" uuid,
    "p_actor_profile_id" uuid,
    "p_invoice_number" text,
    "p_idempotency_key" text,
    "p_requested_start_date" date DEFAULT NULL,
    "p_due_at" timestamp with time zone DEFAULT NULL
)
RETURNS TABLE (
    "subscription_cycle_id" uuid,
    "subscription_id" uuid,
    "active_subscription_id" uuid,
    "invoice_id" uuid,
    "obligation_id" uuid,
    "annual_sequence" integer,
    "cycle_type" text,
    "period_start" date,
    "period_end" date,
    "amount" numeric,
    "currency" text,
    "status" text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, finance, system, core, users
AS $function$
DECLARE
    v_existing finance.subscription_cycles%ROWTYPE;
    v_existing_invoice_number text;
    v_contract system.subscription_contracts%ROWTYPE;
    v_account system.billing_accounts%ROWTYPE;
    v_plan system.subscription_plans%ROWTYPE;
    v_entity core.entities%ROWTYPE;
    v_prev finance.subscription_cycles%ROWTYPE;
    v_platform_entity_id uuid;
    v_cycle_id uuid;
    v_active_subscription_id uuid;
    v_invoice_id uuid;
    v_obligation_id uuid;
    v_annual_sequence integer;
    v_next_sequence integer;
    v_cycle_type text;
    v_frequency text;
    v_cycle_label text;
    v_period_start date;
    v_period_end date;
    v_amount numeric(20,4);
    v_currency text := 'KES';
    v_invoice_number text := nullif(btrim(p_invoice_number), '');
    v_idempotency_key text := nullif(btrim(p_idempotency_key), '');
    v_today date := (now() AT TIME ZONE 'Africa/Nairobi')::date;
    v_metadata jsonb;
BEGIN
    IF p_subscription_id IS NULL
       OR p_billing_account_id IS NULL
       OR p_plan_id IS NULL
       OR p_actor_profile_id IS NULL
       OR v_invoice_number IS NULL
       OR v_idempotency_key IS NULL THEN
        RAISE EXCEPTION 'Subscription, billing account, plan, actor, invoice number and idempotency key are required'
            USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_existing
      FROM finance.subscription_cycles
     WHERE idempotency_key = v_idempotency_key;

    IF FOUND THEN
        SELECT i.invoice_number INTO v_existing_invoice_number
          FROM system.invoices i
         WHERE i.id = v_existing.invoice_id;

        IF v_existing.subscription_id IS DISTINCT FROM p_subscription_id
           OR v_existing.billing_account_id IS DISTINCT FROM p_billing_account_id
           OR v_existing.plan_id IS DISTINCT FROM p_plan_id
           OR v_existing_invoice_number IS DISTINCT FROM v_invoice_number THEN
            RAISE EXCEPTION 'Idempotency key was already used with different subscription purchase data'
                USING ERRCODE = '23505';
        END IF;

        RETURN QUERY
        SELECT v_existing.id, v_existing.subscription_id, v_existing.active_subscription_id,
               v_existing.invoice_id, v_existing.obligation_id, v_existing.annual_sequence,
               v_existing.cycle_type, v_existing.period_start, v_existing.period_end,
               v_existing.amount, v_existing.currency, v_existing.status;
        RETURN;
    END IF;

    SELECT * INTO STRICT v_contract
      FROM system.subscription_contracts
     WHERE id = p_subscription_id
     FOR UPDATE;

    IF v_contract.scope_type NOT IN ('entity', 'operation') THEN
        RAISE EXCEPTION 'Subscription contract scope is not supported for cycle creation'
            USING ERRCODE = '22023';
    END IF;

    IF v_contract.status NOT IN ('pending', 'active') THEN
        RAISE EXCEPTION 'Subscription contract is not purchasable in status %', v_contract.status
            USING ERRCODE = '55000';
    END IF;

    IF v_contract.billing_account_id IS DISTINCT FROM p_billing_account_id
       OR v_contract.plan_id IS DISTINCT FROM p_plan_id THEN
        RAISE EXCEPTION 'Subscription contract does not match the billing account or plan'
            USING ERRCODE = '55000';
    END IF;

    SELECT * INTO STRICT v_account
      FROM system.billing_accounts
     WHERE id = p_billing_account_id;

    IF v_account.status <> 'active'
       OR v_account.currency <> 'KES'
       OR v_account.entity_id IS NULL
       OR v_account.account_type = 'platform_internal' THEN
        RAISE EXCEPTION 'Billing account is not an active KES Entity account'
            USING ERRCODE = '22023';
    END IF;

    IF v_account.entity_id IS DISTINCT FROM v_contract.owner_entity_id THEN
        RAISE EXCEPTION 'Billing account Entity does not match the subscription contract Entity'
            USING ERRCODE = '55000';
    END IF;

    SELECT * INTO STRICT v_entity
      FROM core.entities
     WHERE id = v_account.entity_id
       AND is_active IS TRUE;

    SELECT * INTO STRICT v_plan
      FROM system.subscription_plans
     WHERE id = p_plan_id
       AND is_active IS TRUE;

    IF v_plan.billing_cycle NOT IN ('monthly', 'quarterly', 'yearly')
       OR v_plan.currency <> 'KES'
       OR v_plan.amount <= 0 THEN
        RAISE EXCEPTION 'Plan must be an active positive-amount monthly, quarterly or yearly KES plan'
            USING ERRCODE = '22023';
    END IF;

    IF v_contract.contract_kind = 'base' AND v_plan.plan_kind <> 'base' THEN
        RAISE EXCEPTION 'Base subscription contract requires a base plan'
            USING ERRCODE = '22023';
    END IF;

    IF v_contract.contract_kind = 'addon' AND v_plan.plan_kind <> 'addon' THEN
        RAISE EXCEPTION 'Add-on subscription contract requires an add-on plan'
            USING ERRCODE = '22023';
    END IF;

    IF v_contract.scope_type = 'entity'
       AND v_plan.scope_eligibility NOT IN ('entity', 'both') THEN
        RAISE EXCEPTION 'Plan is not eligible for Entity-wide scope'
            USING ERRCODE = '22023';
    END IF;

    IF v_contract.scope_type = 'operation'
       AND v_plan.scope_eligibility NOT IN ('operation', 'both') THEN
        RAISE EXCEPTION 'Plan is not eligible for operation scope'
            USING ERRCODE = '22023';
    END IF;

    IF NOT EXISTS (
        SELECT 1
          FROM users.profiles AS p
         WHERE p.id = p_actor_profile_id
           AND p.is_active IS TRUE
           AND p.account_status = 'active'
    ) THEN
        RAISE EXCEPTION 'Purchasing/management profile is not active'
            USING ERRCODE = '42501';
    END IF;

    v_frequency := v_plan.billing_cycle;
    v_cycle_label := CASE v_frequency
        WHEN 'yearly' THEN 'annual'
        ELSE v_frequency
    END;

    SELECT id INTO STRICT v_platform_entity_id
      FROM core.entities
     WHERE is_active IS TRUE
       AND metadata->>'platform_entity' = 'true'
       AND metadata->>'purpose' = 'platform_administration';

    v_amount := v_plan.amount;

    PERFORM pg_advisory_xact_lock(
        hashtextextended('subscription-cycle-entity:' || v_contract.owner_entity_id::text, 0)
    );

    -- Period continuity is per contract; the billing sequence is per Entity.
    SELECT c.* INTO v_prev
      FROM finance.subscription_cycles AS c
     WHERE c.subscription_id = v_contract.id
     ORDER BY c.created_at DESC, c.id DESC
     LIMIT 1
     FOR UPDATE;

    SELECT COALESCE(max(c.annual_sequence), 0) + 1
      INTO v_next_sequence
      FROM finance.subscription_cycles AS c
     WHERE c.entity_id = v_contract.owner_entity_id;

    v_annual_sequence := v_next_sequence;

    IF v_prev.id IS NULL THEN
        v_cycle_type := 'initial_' || v_cycle_label;
        v_period_start := COALESCE(p_requested_start_date, v_today);
        IF v_period_start < v_today THEN
            RAISE EXCEPTION 'Initial subscription start cannot be in the past'
                USING ERRCODE = '22023';
        END IF;
    ELSE
        v_cycle_type := 'renewal_' || v_cycle_label;
        v_period_start := CASE
            WHEN v_today <= v_prev.period_end THEN v_prev.period_end + 1
            ELSE v_today
        END;
    END IF;

    v_period_end := CASE v_frequency
        WHEN 'monthly' THEN
            (v_period_start + interval '1 month' - interval '1 day')::date
        WHEN 'quarterly' THEN
            (v_period_start + interval '3 months' - interval '1 day')::date
        WHEN 'yearly' THEN
            (v_period_start + interval '1 year' - interval '1 day')::date
    END;

    IF EXISTS (
        SELECT 1
          FROM finance.subscription_cycles AS c
         WHERE c.subscription_id = v_contract.id
           AND c.plan_id = p_plan_id
           AND c.period_start = v_period_start
    ) THEN
        RAISE EXCEPTION 'A subscription cycle already exists for this contract, plan and period start'
            USING ERRCODE = '23505';
    END IF;

    IF EXISTS (
        SELECT 1 FROM system.invoices WHERE invoice_number = v_invoice_number
    ) THEN
        RAISE EXCEPTION 'Invoice number already exists: %', v_invoice_number
            USING ERRCODE = '23505';
    END IF;

    v_cycle_id := gen_random_uuid();

    INSERT INTO system.active_subscriptions (
        billing_account_id, plan_id, status, start_date, end_date,
        auto_renew, subscription_id
    ) VALUES (
        p_billing_account_id, p_plan_id, 'pending',
        v_period_start::timestamp AT TIME ZONE 'Africa/Nairobi',
        (v_period_end + 1)::timestamp AT TIME ZONE 'Africa/Nairobi',
        false, v_contract.id
    ) RETURNING id INTO v_active_subscription_id;

    INSERT INTO system.invoices (
        billing_account_id, invoice_number, module_name, reference_table,
        reference_id, status, total_amount, currency, due_date
    ) VALUES (
        p_billing_account_id, v_invoice_number, 'subscription',
        'finance.subscription_cycles', v_cycle_id, 'pending',
        v_amount, v_currency, p_due_at
    ) RETURNING id INTO v_invoice_id;

    INSERT INTO system.invoice_items (
        invoice_id, item_type, description, quantity, unit_price, total_amount
    ) VALUES (
        v_invoice_id, 'subscription', v_plan.plan_name, 1, v_amount, v_amount
    );

    v_metadata := jsonb_build_object(
        'finance_charge_code', 'subscription',
        'tax_treatment', 'not_applicable',
        'billing_cycle', v_frequency,
        'subscription_id', v_contract.id,
        'subscription_cycle_id', v_cycle_id,
        'owner_entity_id', v_contract.owner_entity_id,
        'plan_id', p_plan_id,
        'subscriber_profile_id', p_actor_profile_id
    );

    v_obligation_id := finance.create_obligation(
        v_contract.owner_entity_id,
        v_platform_entity_id,
        v_amount,
        v_currency,
        'subscription-obligation:' || v_cycle_id::text,
        'subscription',
        NULL,
        NULL,
        p_due_at,
        'Subscription cycle ' || v_cycle_id::text,
        v_metadata
    );

    INSERT INTO finance.subscription_cycles (
        id, subscription_id, billing_account_id, subscriber_profile_id, entity_id,
        plan_id, active_subscription_id, annual_sequence, cycle_type, previous_cycle_id,
        period_start, period_end, invoice_id, obligation_id,
        amount, currency, status, idempotency_key
    ) VALUES (
        v_cycle_id, v_contract.id, p_billing_account_id, p_actor_profile_id,
        v_contract.owner_entity_id, p_plan_id, v_active_subscription_id,
        v_annual_sequence, v_cycle_type, v_prev.id, v_period_start, v_period_end,
        v_invoice_id, v_obligation_id, v_amount, v_currency, 'pending', v_idempotency_key
    );

    RETURN QUERY
    SELECT v_cycle_id, v_contract.id, v_active_subscription_id, v_invoice_id,
           v_obligation_id, v_annual_sequence, v_cycle_type,
           v_period_start, v_period_end, v_amount, v_currency, 'pending'::text;
END;
$function$;

REVOKE ALL ON FUNCTION "finance"."create_scoped_subscription_cycle"(uuid, uuid, uuid, uuid, text, text, date, timestamp with time zone)
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "finance"."create_scoped_subscription_cycle"(uuid, uuid, uuid, uuid, text, text, date, timestamp with time zone)
    TO "service_role";

COMMENT ON FUNCTION "finance"."create_scoped_subscription_cycle"(uuid, uuid, uuid, uuid, text, text, date, timestamp with time zone)
    IS 'Creates a pending Entity-owned, contract-linked subscription cycle. Finance remains payment/obligation truth.';

-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."create_or_reuse_subscription_purchase"(
    "p_plan_id" uuid
)
RETURNS TABLE (
    "subscription_cycle_id" uuid,
    "plan_id" uuid,
    "plan_key" text,
    "plan_name" text,
    "billing_cycle" text,
    "amount" numeric,
    "currency" text,
    "period_start" date,
    "period_end" date,
    "status" text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, system, finance, core, auth, users
AS $function$
DECLARE
    v_profile_id uuid;
    v_entity_id uuid;
    v_billing record;
    v_plan system.subscription_plans%ROWTYPE;
    v_contract system.subscription_contracts%ROWTYPE;
    v_pending finance.subscription_cycles%ROWTYPE;
    v_active finance.subscription_cycles%ROWTYPE;
    v_created record;
    v_next_sequence integer;
    v_idempotency_key text;
    v_invoice_number text;
    v_validation jsonb;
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

    IF p_plan_id IS NULL THEN
        RAISE EXCEPTION 'Subscription plan is required'
            USING ERRCODE = '22023';
    END IF;

    v_entity_id := core.get_active_entity();

    IF v_entity_id IS NULL THEN
        PERFORM core.ensure_entity_for_profile(v_profile_id);

        SELECT e.id INTO v_entity_id
          FROM core.entities AS e
         WHERE e.owner_id = v_profile_id
           AND e.entity_type = 'individual_pro'
           AND e.is_active IS TRUE
         ORDER BY e.created_at, e.id
         LIMIT 1;
    END IF;

    IF v_entity_id IS NULL THEN
        RAISE EXCEPTION 'No active Entity context is available'
            USING ERRCODE = '55000';
    END IF;

    PERFORM system.assert_entity_billing_administrator(v_entity_id);

    PERFORM pg_advisory_xact_lock(
        hashtextextended('entity-subscription-contract:' || v_entity_id::text, 0)
    );

    v_validation := system.validate_subscription_purchase(
        'base', 'entity', p_plan_id, v_entity_id, NULL, NULL, NULL
    );

    IF coalesce(v_validation->>'decision', '') <> 'allowed' THEN
        RAISE EXCEPTION 'Subscription purchase is not allowed'
            USING ERRCODE = 'P0001',
                  DETAIL = coalesce(v_validation->>'reason_code', 'purchase_rejected'),
                  HINT = v_validation::text;
    END IF;

    SELECT * INTO STRICT v_plan
      FROM system.subscription_plans AS sp
     WHERE sp.id = p_plan_id
       AND sp.is_active IS TRUE
       AND sp.billing_cycle IN ('monthly', 'quarterly', 'yearly')
       AND sp.currency = 'KES'
       AND sp.amount > 0
       AND sp.plan_kind = 'base'
       AND sp.scope_eligibility IN ('entity', 'both')
     FOR SHARE;

    SELECT * INTO v_billing
      FROM system.ensure_entity_billing_account(v_entity_id);

    SELECT * INTO v_contract
      FROM system.subscription_contracts AS c
     WHERE c.owner_entity_id = v_entity_id
       AND c.contract_kind = 'base'
       AND c.scope_type = 'entity'
       AND c.status IN ('pending', 'active', 'suspended', 'requires_review', 'scope_detached')
     ORDER BY c.created_at DESC, c.id DESC
     LIMIT 1
     FOR UPDATE;

    IF FOUND THEN
        IF v_contract.plan_id IS DISTINCT FROM p_plan_id THEN
            RAISE EXCEPTION 'A different subscription plan is already pending or active'
                USING ERRCODE = '23505';
        END IF;

        IF v_contract.status NOT IN ('pending', 'active') THEN
            RAISE EXCEPTION 'Subscription contract is not purchasable in status %', v_contract.status
                USING ERRCODE = '55000';
        END IF;
    ELSE
        INSERT INTO system.subscription_contracts (
            billing_account_id, owner_entity_id, scope_type, plan_id,
            contract_kind, status, created_by_profile_id, coverage_snapshot
        ) VALUES (
            v_billing.billing_account_id, v_entity_id, 'entity', p_plan_id,
            'base', 'pending', v_profile_id, '{}'::jsonb
        ) RETURNING * INTO v_contract;
    END IF;

    SELECT * INTO v_pending
      FROM finance.subscription_cycles AS c
     WHERE c.subscription_id = v_contract.id
       AND c.status = 'pending'
     ORDER BY c.created_at DESC, c.id DESC
     LIMIT 1
     FOR UPDATE;

    IF FOUND THEN
        RETURN QUERY
        SELECT v_pending.id, v_plan.id, v_plan.plan_key, v_plan.plan_name,
               v_plan.billing_cycle, v_pending.amount, v_pending.currency,
               v_pending.period_start, v_pending.period_end, v_pending.status;
        RETURN;
    END IF;

    SELECT * INTO v_active
      FROM finance.subscription_cycles AS c
      JOIN system.active_subscriptions AS a
        ON a.id = c.active_subscription_id
     WHERE c.subscription_id = v_contract.id
       AND c.status = 'active'
       AND a.status = 'active'
       AND (a.end_date IS NULL OR a.end_date > now())
     ORDER BY c.created_at DESC, c.id DESC
     LIMIT 1
     FOR UPDATE OF c;

    IF FOUND THEN
        RETURN QUERY
        SELECT v_active.id, v_plan.id, v_plan.plan_key, v_plan.plan_name,
               v_plan.billing_cycle, v_active.amount, v_active.currency,
               v_active.period_start, v_active.period_end, v_active.status;
        RETURN;
    END IF;

    SELECT COALESCE(max(c.annual_sequence), 0) + 1
      INTO v_next_sequence
      FROM finance.subscription_cycles AS c
     WHERE c.entity_id = v_entity_id;

    v_idempotency_key := 'subscription-purchase:' ||
        v_entity_id::text || ':' ||
        p_plan_id::text || ':' || v_next_sequence::text;
    v_invoice_number := system.allocate_invoice_number();

    SELECT * INTO STRICT v_created
      FROM finance.create_scoped_subscription_cycle(
          v_contract.id,
          v_billing.billing_account_id,
          p_plan_id,
          v_profile_id,
          v_invoice_number,
          v_idempotency_key,
          NULL,
          NULL
      );

    RETURN QUERY
    SELECT v_created.subscription_cycle_id, v_plan.id, v_plan.plan_key,
           v_plan.plan_name, v_plan.billing_cycle, v_created.amount,
           v_created.currency, v_created.period_start, v_created.period_end,
           v_created.status;
END;
$function$;

REVOKE ALL ON FUNCTION "system"."create_or_reuse_subscription_purchase"(uuid)
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "system"."create_or_reuse_subscription_purchase"(uuid)
    TO "authenticated";

COMMENT ON FUNCTION "system"."create_or_reuse_subscription_purchase"(uuid)
    IS 'Authenticated Entity-owned create/reuse of a pending monthly, quarterly or yearly subscription cycle. The Entity is derived server-side from the active context or Personal Entity.';

-- ----------------------------------------------------------------------------
-- Internal operation/add-on contract and cycle creation
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."create_or_reuse_operation_contract_cycle"(
    "p_plan_id" uuid,
    "p_owner_entity_id" uuid,
    "p_operation_type" text,
    "p_operation_id" uuid,
    "p_contract_kind" text,
    "p_parent_subscription_id" uuid,
    "p_billing_account_id" uuid,
    "p_actor_profile_id" uuid
)
RETURNS TABLE (
    "subscription_cycle_id" uuid,
    "subscription_id" uuid,
    "plan_id" uuid,
    "plan_key" text,
    "plan_name" text,
    "billing_cycle" text,
    "amount" numeric,
    "currency" text,
    "period_start" date,
    "period_end" date,
    "status" text,
    "scope_type" text,
    "operation_type" text,
    "operation_id" uuid
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, system, finance, core, users
AS $function$
DECLARE
    v_contract_kind text := lower(btrim(coalesce(p_contract_kind, '')));
    v_operation_type text := lower(btrim(coalesce(p_operation_type, '')));
    v_plan system.subscription_plans%ROWTYPE;
    v_contract system.subscription_contracts%ROWTYPE;
    v_pending finance.subscription_cycles%ROWTYPE;
    v_active finance.subscription_cycles%ROWTYPE;
    v_created record;
    v_next_sequence integer;
    v_idempotency_key text;
    v_invoice_number text;
BEGIN
    IF v_contract_kind NOT IN ('base', 'addon')
       OR p_plan_id IS NULL
       OR p_owner_entity_id IS NULL
       OR v_operation_type = ''
       OR p_operation_id IS NULL
       OR p_billing_account_id IS NULL
       OR p_actor_profile_id IS NULL THEN
        RAISE EXCEPTION 'Invalid operation subscription creation request'
            USING ERRCODE = '22023';
    END IF;

    SELECT * INTO STRICT v_plan
      FROM system.subscription_plans AS sp
     WHERE sp.id = p_plan_id;

    IF v_contract_kind = 'base' THEN
        SELECT * INTO v_contract
          FROM system.subscription_contracts AS c
         WHERE c.owner_entity_id = p_owner_entity_id
           AND c.contract_kind = 'base'
           AND c.scope_type = 'operation'
           AND c.operation_type = v_operation_type
           AND c.operation_id = p_operation_id
           AND c.status IN ('pending', 'active', 'suspended', 'requires_review', 'scope_detached')
         ORDER BY c.created_at DESC, c.id DESC
         LIMIT 1
         FOR UPDATE;

        IF FOUND THEN
            IF v_contract.plan_id IS DISTINCT FROM p_plan_id THEN
                RAISE EXCEPTION 'A different operation subscription plan is already pending or active'
                    USING ERRCODE = '23505';
            END IF;

            IF v_contract.status NOT IN ('pending', 'active') THEN
                RAISE EXCEPTION 'Operation subscription contract is not purchasable in status %', v_contract.status
                    USING ERRCODE = '55000';
            END IF;
        ELSE
            INSERT INTO system.subscription_contracts(
                billing_account_id, owner_entity_id, scope_type,
                operation_type, operation_id, plan_id, contract_kind,
                parent_subscription_id, status, created_by_profile_id,
                coverage_snapshot
            ) VALUES (
                p_billing_account_id, p_owner_entity_id, 'operation',
                v_operation_type, p_operation_id, p_plan_id, 'base',
                NULL, 'pending', p_actor_profile_id, '{}'::jsonb
            ) RETURNING * INTO v_contract;
        END IF;
    ELSE
        SELECT * INTO v_contract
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
         LIMIT 1
         FOR UPDATE;

        IF FOUND THEN
            IF v_contract.status NOT IN ('pending', 'active') THEN
                RAISE EXCEPTION 'Operation add-on contract is not purchasable in status %', v_contract.status
                    USING ERRCODE = '55000';
            END IF;
        ELSE
            INSERT INTO system.subscription_contracts(
                billing_account_id, owner_entity_id, scope_type,
                operation_type, operation_id, plan_id, contract_kind,
                parent_subscription_id, status, created_by_profile_id,
                coverage_snapshot
            ) VALUES (
                p_billing_account_id, p_owner_entity_id, 'operation',
                v_operation_type, p_operation_id, p_plan_id, 'addon',
                p_parent_subscription_id, 'pending', p_actor_profile_id, '{}'::jsonb
            ) RETURNING * INTO v_contract;
        END IF;
    END IF;

    SELECT * INTO v_pending
      FROM finance.subscription_cycles AS c
     WHERE c.subscription_id = v_contract.id
       AND c.status = 'pending'
     ORDER BY c.created_at DESC, c.id DESC
     LIMIT 1
     FOR UPDATE;

    IF FOUND THEN
        RETURN QUERY
        SELECT v_pending.id, v_pending.subscription_id, v_plan.id,
               v_plan.plan_key, v_plan.plan_name, v_plan.billing_cycle,
               v_pending.amount, v_pending.currency, v_pending.period_start,
               v_pending.period_end, v_pending.status, v_contract.scope_type,
               v_contract.operation_type, v_contract.operation_id;
        RETURN;
    END IF;

    SELECT * INTO v_active
      FROM finance.subscription_cycles AS c
      JOIN system.active_subscriptions AS a
        ON a.id = c.active_subscription_id
     WHERE c.subscription_id = v_contract.id
       AND c.status = 'active'
       AND a.status = 'active'
       AND (a.end_date IS NULL OR a.end_date > now())
     ORDER BY c.created_at DESC, c.id DESC
     LIMIT 1
     FOR UPDATE OF c;

    IF FOUND THEN
        RETURN QUERY
        SELECT v_active.id, v_active.subscription_id, v_plan.id,
               v_plan.plan_key, v_plan.plan_name, v_plan.billing_cycle,
               v_active.amount, v_active.currency, v_active.period_start,
               v_active.period_end, v_active.status, v_contract.scope_type,
               v_contract.operation_type, v_contract.operation_id;
        RETURN;
    END IF;

    SELECT COALESCE(max(c.annual_sequence), 0) + 1
      INTO v_next_sequence
      FROM finance.subscription_cycles AS c
     WHERE c.entity_id = p_owner_entity_id;

    IF v_contract_kind = 'addon' THEN
        v_idempotency_key := 'subscription-purchase:addon:' ||
            p_parent_subscription_id::text || ':' ||
            p_owner_entity_id::text || ':' ||
            v_operation_type || ':' || p_operation_id::text || ':' ||
            p_plan_id::text || ':' || v_next_sequence::text;
    ELSE
        v_idempotency_key := 'subscription-purchase:operation:' ||
            p_owner_entity_id::text || ':' ||
            v_operation_type || ':' || p_operation_id::text || ':' ||
            p_plan_id::text || ':' || v_next_sequence::text;
    END IF;

    v_invoice_number := system.allocate_invoice_number();

    SELECT * INTO STRICT v_created
      FROM finance.create_scoped_subscription_cycle(
          v_contract.id,
          p_billing_account_id,
          p_plan_id,
          p_actor_profile_id,
          v_invoice_number,
          v_idempotency_key,
          NULL,
          NULL
      );

    RETURN QUERY
    SELECT v_created.subscription_cycle_id, v_created.subscription_id,
           v_plan.id, v_plan.plan_key, v_plan.plan_name, v_plan.billing_cycle,
           v_created.amount, v_created.currency, v_created.period_start,
           v_created.period_end, v_created.status, v_contract.scope_type,
           v_contract.operation_type, v_contract.operation_id;
END;
$function$;

REVOKE ALL ON FUNCTION "system"."create_or_reuse_operation_contract_cycle"(
    uuid, uuid, text, uuid, text, uuid, uuid, uuid
) FROM PUBLIC, "anon", "authenticated", "service_role";

-- ----------------------------------------------------------------------------
-- Authenticated operation-specific base purchase
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."create_or_reuse_operation_subscription_purchase"(
    "p_plan_id" uuid,
    "p_operation_type" text,
    "p_operation_id" uuid
)
RETURNS TABLE (
    "subscription_cycle_id" uuid,
    "subscription_id" uuid,
    "plan_id" uuid,
    "plan_key" text,
    "plan_name" text,
    "billing_cycle" text,
    "amount" numeric,
    "currency" text,
    "period_start" date,
    "period_end" date,
    "status" text,
    "scope_type" text,
    "operation_type" text,
    "operation_id" uuid
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, system, finance, core, auth, users
AS $function$
DECLARE
    v_profile_id uuid;
    v_operation_type text := lower(btrim(coalesce(p_operation_type, '')));
    v_operation record;
    v_entity_id uuid;
    v_billing record;
    v_validation jsonb;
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

    IF p_plan_id IS NULL OR p_operation_id IS NULL OR v_operation_type = '' THEN
        RAISE EXCEPTION 'Plan, operation type and operation id are required'
            USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_operation
      FROM system.resolve_subscription_operation(v_operation_type, p_operation_id);

    IF v_operation.is_eligible IS NOT TRUE THEN
        RAISE EXCEPTION 'Operation is not eligible for subscription scope'
            USING ERRCODE = 'P0001',
                  DETAIL = coalesce(v_operation.ineligibility_reason, 'operation_ineligible');
    END IF;

    v_entity_id := v_operation.owner_entity_id;

    PERFORM system.assert_entity_billing_administrator(v_entity_id);

    PERFORM pg_advisory_xact_lock(
        hashtextextended(
            'subscription-purchase-operation:' || v_entity_id::text || ':' ||
            v_operation_type || ':' || p_operation_id::text,
            0
        )
    );

    v_validation := system.validate_subscription_purchase(
        'base', 'operation', p_plan_id, v_entity_id,
        v_operation_type, p_operation_id, NULL
    );

    IF coalesce(v_validation->>'decision', '') <> 'allowed' THEN
        RAISE EXCEPTION 'Subscription purchase is not allowed'
            USING ERRCODE = 'P0001',
                  DETAIL = coalesce(v_validation->>'reason_code', 'purchase_rejected'),
                  HINT = v_validation::text;
    END IF;

    SELECT * INTO v_billing
      FROM system.ensure_entity_billing_account(v_entity_id);

    RETURN QUERY
    SELECT *
      FROM system.create_or_reuse_operation_contract_cycle(
          p_plan_id,
          v_entity_id,
          v_operation_type,
          p_operation_id,
          'base',
          NULL,
          v_billing.billing_account_id,
          v_profile_id
      );
END;
$function$;

REVOKE ALL ON FUNCTION "system"."create_or_reuse_operation_subscription_purchase"(uuid, text, uuid)
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "system"."create_or_reuse_operation_subscription_purchase"(uuid, text, uuid)
    TO "authenticated";

COMMENT ON FUNCTION "system"."create_or_reuse_operation_subscription_purchase"(uuid, text, uuid)
    IS 'Authenticated operation-specific base purchase with server-side coverage and overlap validation.';

-- ----------------------------------------------------------------------------
-- Authenticated operation-specific add-on purchase
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."create_or_reuse_operation_subscription_addon"(
    "p_parent_subscription_id" uuid,
    "p_plan_id" uuid,
    "p_operation_type" text,
    "p_operation_id" uuid
)
RETURNS TABLE (
    "subscription_cycle_id" uuid,
    "subscription_id" uuid,
    "plan_id" uuid,
    "plan_key" text,
    "plan_name" text,
    "billing_cycle" text,
    "amount" numeric,
    "currency" text,
    "period_start" date,
    "period_end" date,
    "status" text,
    "scope_type" text,
    "operation_type" text,
    "operation_id" uuid
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, system, finance, core, auth, users
AS $function$
DECLARE
    v_profile_id uuid;
    v_operation_type text := lower(btrim(coalesce(p_operation_type, '')));
    v_parent system.subscription_contracts%ROWTYPE;
    v_operation record;
    v_entity_id uuid;
    v_account system.billing_accounts%ROWTYPE;
    v_validation jsonb;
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

    IF p_parent_subscription_id IS NULL
       OR p_plan_id IS NULL
       OR p_operation_id IS NULL
       OR v_operation_type = '' THEN
        RAISE EXCEPTION 'Parent, plan, operation type and operation id are required'
            USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_parent
      FROM system.subscription_contracts AS c
     WHERE c.id = p_parent_subscription_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Parent subscription contract not found'
            USING ERRCODE = 'P0001',
                  DETAIL = 'parent_not_found';
    END IF;

    v_entity_id := v_parent.owner_entity_id;

    SELECT * INTO v_operation
      FROM system.resolve_subscription_operation(v_operation_type, p_operation_id);

    IF v_operation.is_eligible IS NOT TRUE THEN
        RAISE EXCEPTION 'Operation is not eligible for subscription scope'
            USING ERRCODE = 'P0001',
                  DETAIL = coalesce(v_operation.ineligibility_reason, 'operation_ineligible');
    END IF;

    IF v_operation.owner_entity_id IS DISTINCT FROM v_entity_id THEN
        RAISE EXCEPTION 'Operation does not belong to the parent contract Entity'
            USING ERRCODE = 'P0001',
                  DETAIL = 'operation_entity_mismatch';
    END IF;

    PERFORM system.assert_entity_billing_administrator(v_entity_id);

    PERFORM pg_advisory_xact_lock(
        hashtextextended(
            'subscription-purchase-addon:' || p_parent_subscription_id::text || ':' ||
            v_operation_type || ':' || p_operation_id::text,
            0
        )
    );

    v_validation := system.validate_subscription_purchase(
        'addon', 'operation', p_plan_id, v_entity_id,
        v_operation_type, p_operation_id, p_parent_subscription_id
    );

    IF coalesce(v_validation->>'decision', '') <> 'allowed' THEN
        RAISE EXCEPTION 'Subscription purchase is not allowed'
            USING ERRCODE = 'P0001',
                  DETAIL = coalesce(v_validation->>'reason_code', 'purchase_rejected'),
                  HINT = v_validation::text;
    END IF;

    SELECT * INTO v_account
      FROM system.billing_accounts AS ba
     WHERE ba.id = v_parent.billing_account_id;

    IF NOT FOUND
       OR v_account.status <> 'active'
       OR v_account.currency <> 'KES'
       OR v_account.entity_id IS DISTINCT FROM v_entity_id THEN
        RAISE EXCEPTION 'Parent billing account is not an active KES Entity account'
            USING ERRCODE = '55000';
    END IF;

    RETURN QUERY
    SELECT *
      FROM system.create_or_reuse_operation_contract_cycle(
          p_plan_id,
          v_entity_id,
          v_operation_type,
          p_operation_id,
          'addon',
          p_parent_subscription_id,
          v_account.id,
          v_profile_id
      );
END;
$function$;

REVOKE ALL ON FUNCTION "system"."create_or_reuse_operation_subscription_addon"(uuid, uuid, text, uuid)
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "system"."create_or_reuse_operation_subscription_addon"(uuid, uuid, text, uuid)
    TO "authenticated";

COMMENT ON FUNCTION "system"."create_or_reuse_operation_subscription_addon"(uuid, uuid, text, uuid)
    IS 'Authenticated operation-specific add-on purchase with prerequisite, coverage and overlap validation.';

COMMIT;
