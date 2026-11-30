-- ============================================================================
-- 20261129000003_entity_owned_billing_phase3
-- ----------------------------------------------------------------------------
-- Phase 3: Entity-owned billing-account ownership and minimum contract
-- integration for the subscription purchase/activation path.
--
-- Scope:
--   * one billing account per Entity
--   * Entity/contract billing ownership validation
--   * Entity-scoped subscription cycle sequencing and locking
--   * contract-linked cycle creation
--   * contract activation from the authoritative Finance cycle activation
--   * Entity-authorized payment administration by any can_manage manager
--
-- Finance remains the only payment truth. No payment, settlement or journal
-- authority is moved into the subscription domain.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- Billing-account ownership constraints
-- ----------------------------------------------------------------------------
CREATE UNIQUE INDEX IF NOT EXISTS "billing_accounts_one_per_entity_idx"
    ON "system"."billing_accounts" ("entity_id")
    WHERE "entity_id" IS NOT NULL;

-- Supports the composite contract -> billing-account/entity foreign key.
CREATE UNIQUE INDEX IF NOT EXISTS "billing_accounts_id_entity_id_key"
    ON "system"."billing_accounts" ("id", "entity_id");

DO $do$
BEGIN
    IF NOT EXISTS (
        SELECT 1
          FROM pg_constraint
         WHERE conrelid = 'system.subscription_contracts'::regclass
           AND conname = 'subscription_contracts_billing_account_entity_fkey'
    ) THEN
        ALTER TABLE "system"."subscription_contracts"
            ADD CONSTRAINT "subscription_contracts_billing_account_entity_fkey"
            FOREIGN KEY ("billing_account_id", "owner_entity_id")
            REFERENCES "system"."billing_accounts" ("id", "entity_id")
            ON UPDATE RESTRICT
            ON DELETE RESTRICT;
    END IF;
END;
$do$;

-- ----------------------------------------------------------------------------
-- Entity-owned billing account creation/reuse
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."ensure_entity_billing_account"(
    "p_entity_id" uuid
)
RETURNS TABLE (
    "billing_account_id" uuid,
    "entity_id" uuid,
    "profile_id" uuid,
    "account_type" text,
    "currency" text,
    "status" text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, auth, system, core, users
AS $function$
DECLARE
    v_auth_user_id uuid := auth.uid();
    v_profile_id uuid;
    v_entity core.entities%ROWTYPE;
    v_expected_account_type text;
    v_account system.billing_accounts%ROWTYPE;
    v_account_id uuid;
BEGIN
    IF v_auth_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required'
            USING ERRCODE = '42501';
    END IF;

    IF p_entity_id IS NULL THEN
        RAISE EXCEPTION 'Entity is required'
            USING ERRCODE = '22023';
    END IF;

    SELECT p.id INTO v_profile_id
      FROM users.profiles AS p
     WHERE p.auth_user_id = v_auth_user_id
       AND p.is_active IS TRUE
       AND p.account_status = 'active';

    IF v_profile_id IS NULL THEN
        RAISE EXCEPTION 'Active authenticated profile not found'
            USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_entity
      FROM core.entities AS e
     WHERE e.id = p_entity_id
       AND e.is_active IS TRUE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Active Entity not found'
            USING ERRCODE = '55000';
    END IF;

    IF NOT (
        v_entity.owner_id = v_profile_id
        OR EXISTS (
            SELECT 1
              FROM core.entity_members AS em
             WHERE em.entity_id = v_entity.id
               AND em.profile_id = v_profile_id
               AND em.is_active IS TRUE
               AND em.membership_status = 'active'
               AND em.can_manage IS TRUE
        )
    ) THEN
        RAISE EXCEPTION 'Caller cannot administer billing for this Entity'
            USING ERRCODE = '42501';
    END IF;

    v_expected_account_type := CASE v_entity.entity_type
        WHEN 'individual_pro' THEN 'individual'
        WHEN 'cooperative' THEN 'cooperative'
        ELSE 'business'
    END;

    PERFORM pg_advisory_xact_lock(
        hashtextextended('entity-billing-account:' || v_entity.id::text, 0)
    );

    SELECT * INTO v_account
      FROM system.billing_accounts AS ba
     WHERE ba.entity_id = v_entity.id
     FOR UPDATE;

    IF FOUND THEN
        IF v_account.currency <> 'KES'
           OR v_account.status <> 'active'
           OR v_account.account_type <> v_expected_account_type THEN
            RAISE EXCEPTION 'Existing billing account is not an active KES % account for this Entity',
                v_expected_account_type
                USING ERRCODE = '55000';
        END IF;

        RETURN QUERY
        SELECT v_account.id, v_account.entity_id, v_account.profile_id,
               v_account.account_type, v_account.currency, v_account.status;
        RETURN;
    END IF;

    INSERT INTO system.billing_accounts (
        entity_id, profile_id, account_type, currency, status
    ) VALUES (
        v_entity.id, v_profile_id, v_expected_account_type, 'KES', 'active'
    )
    ON CONFLICT DO NOTHING
    RETURNING id INTO v_account_id;

    IF v_account_id IS NULL THEN
        SELECT * INTO v_account
          FROM system.billing_accounts AS ba
         WHERE ba.entity_id = v_entity.id;

        IF NOT FOUND
           OR v_account.currency <> 'KES'
           OR v_account.status <> 'active'
           OR v_account.account_type <> v_expected_account_type THEN
            RAISE EXCEPTION 'Concurrent billing account is not an active KES % account for this Entity',
                v_expected_account_type
                USING ERRCODE = '55000';
        END IF;

        RETURN QUERY
        SELECT v_account.id, v_account.entity_id, v_account.profile_id,
               v_account.account_type, v_account.currency, v_account.status;
        RETURN;
    END IF;

    RETURN QUERY
    SELECT v_account_id, v_entity.id, v_profile_id,
           v_expected_account_type, 'KES'::text, 'active'::text;
END;
$function$;

REVOKE ALL ON FUNCTION "system"."ensure_entity_billing_account"(uuid)
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "system"."ensure_entity_billing_account"(uuid)
    TO "authenticated";

COMMENT ON FUNCTION "system"."ensure_entity_billing_account"(uuid)
    IS 'Entity-owned billing account creation/reuse. Requires owner or can_manage Entity authority. One account per Entity.';

CREATE OR REPLACE FUNCTION "system"."ensure_individual_billing_account"()
RETURNS TABLE (
    "billing_account_id" uuid,
    "entity_id" uuid,
    "profile_id" uuid,
    "account_type" text,
    "currency" text,
    "status" text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, auth, system, core, users
AS $function$
DECLARE
    v_auth_user_id uuid := auth.uid();
    v_profile_id uuid;
    v_entity_id uuid;
    v_account record;
BEGIN
    IF v_auth_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required'
            USING ERRCODE = '42501';
    END IF;

    SELECT p.id INTO v_profile_id
      FROM users.profiles AS p
     WHERE p.auth_user_id = v_auth_user_id
       AND p.is_active IS TRUE
       AND p.account_status = 'active';

    IF v_profile_id IS NULL THEN
        RAISE EXCEPTION 'Active authenticated profile not found'
            USING ERRCODE = '42501';
    END IF;

    PERFORM core.ensure_entity_for_profile(v_profile_id);

    SELECT e.id INTO v_entity_id
      FROM core.entities AS e
     WHERE e.owner_id = v_profile_id
       AND e.entity_type = 'individual_pro'
       AND e.is_active IS TRUE
     ORDER BY e.created_at, e.id
     LIMIT 1;

    IF v_entity_id IS NULL THEN
        RAISE EXCEPTION 'Canonical individual_pro entity not found'
            USING ERRCODE = '55000';
    END IF;

    SELECT * INTO v_account
      FROM system.ensure_entity_billing_account(v_entity_id);

    RETURN QUERY
    SELECT v_account.billing_account_id, v_account.entity_id, v_account.profile_id,
           v_account.account_type, v_account.currency, v_account.status;
END;
$function$;

REVOKE ALL ON FUNCTION "system"."ensure_individual_billing_account"()
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "system"."ensure_individual_billing_account"()
    TO "authenticated";

COMMENT ON FUNCTION "system"."ensure_individual_billing_account"()
    IS 'Self-scoped Personal Entity billing account creation/reuse through the Entity-owned billing invariant.';

-- ----------------------------------------------------------------------------
-- Contract-linked subscription cycle creation
-- ----------------------------------------------------------------------------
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

    IF v_contract.contract_kind <> 'base'
       OR v_contract.scope_type <> 'entity' THEN
        RAISE EXCEPTION 'Only an Entity-wide base contract can create this subscription cycle'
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
       OR v_plan.amount <= 0
       OR v_plan.plan_kind <> 'base'
       OR v_plan.scope_eligibility NOT IN ('entity', 'both') THEN
        RAISE EXCEPTION 'Plan must be an active KES base plan eligible for Entity scope'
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

    SELECT c.* INTO v_prev
      FROM finance.subscription_cycles AS c
     WHERE c.entity_id = v_contract.owner_entity_id
     ORDER BY c.annual_sequence DESC, c.created_at DESC
     LIMIT 1
     FOR UPDATE;

    v_annual_sequence := COALESCE(v_prev.annual_sequence, 0) + 1;

    IF v_annual_sequence = 1 THEN
        v_cycle_type := 'initial_' || v_cycle_label;
        v_period_start := COALESCE(p_requested_start_date, v_today);
        IF v_period_start < v_today THEN
            RAISE EXCEPTION 'Initial subscription start cannot be in the past'
                USING ERRCODE = '22023';
        END IF;
    ELSE
        v_cycle_type := 'renewal_' || v_cycle_label;
        IF v_prev.id IS NULL THEN
            RAISE EXCEPTION 'Renewal requires a previous subscription cycle'
                USING ERRCODE = '55000';
        END IF;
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
         WHERE c.billing_account_id = p_billing_account_id
           AND c.plan_id = p_plan_id
           AND c.period_start = v_period_start
    ) THEN
        RAISE EXCEPTION 'A subscription cycle already exists for this account, plan and period start'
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
-- Entity-scoped sequencing in the existing cycle functions
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "finance"."create_subscription_cycle"(
    "p_billing_account_id" uuid,
    "p_plan_id" uuid,
    "p_invoice_number" text,
    "p_idempotency_key" text,
    "p_requested_start_date" date DEFAULT NULL,
    "p_due_at" timestamp with time zone DEFAULT NULL
)
RETURNS TABLE (
    "subscription_cycle_id" uuid,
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
    v_account system.billing_accounts%ROWTYPE;
    v_plan system.subscription_plans%ROWTYPE;
    v_entity core.entities%ROWTYPE;
    v_prev finance.subscription_cycles%ROWTYPE;
    v_platform_entity_id uuid;
    v_subscriber_profile_id uuid;
    v_cycle_id uuid;
    v_active_subscription_id uuid;
    v_invoice_id uuid;
    v_obligation_id uuid;
    v_annual_sequence integer;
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
    IF v_invoice_number IS NULL OR v_idempotency_key IS NULL THEN
        RAISE EXCEPTION 'Invoice number and idempotency key are required'
            USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_existing
      FROM finance.subscription_cycles
     WHERE idempotency_key = v_idempotency_key;

    IF FOUND THEN
        SELECT i.invoice_number INTO v_existing_invoice_number
          FROM system.invoices i
         WHERE i.id = v_existing.invoice_id;

        IF v_existing.billing_account_id IS DISTINCT FROM p_billing_account_id
           OR v_existing.plan_id IS DISTINCT FROM p_plan_id
           OR v_existing_invoice_number IS DISTINCT FROM v_invoice_number THEN
            RAISE EXCEPTION 'Idempotency key was already used with different purchase data'
                USING ERRCODE = '23505';
        END IF;

        RETURN QUERY
        SELECT v_existing.id, v_existing.active_subscription_id, v_existing.invoice_id,
               v_existing.obligation_id, v_existing.annual_sequence, v_existing.cycle_type,
               v_existing.period_start, v_existing.period_end, v_existing.amount,
               v_existing.currency, v_existing.status;
        RETURN;
    END IF;

    SELECT * INTO STRICT v_account
      FROM system.billing_accounts
     WHERE id = p_billing_account_id;

    IF v_account.status <> 'active'
       OR v_account.account_type <> 'individual'
       OR v_account.currency <> 'KES'
       OR v_account.profile_id IS NULL
       OR v_account.entity_id IS NULL THEN
        RAISE EXCEPTION 'Only active KES personal/individual billing accounts can buy subscriptions'
            USING ERRCODE = '22023';
    END IF;

    SELECT * INTO STRICT v_entity
      FROM core.entities
     WHERE id = v_account.entity_id
       AND is_active IS TRUE;

    IF v_entity.entity_type <> 'individual_pro'
       OR v_entity.owner_id <> v_account.profile_id THEN
        RAISE EXCEPTION 'Billing account entity is not the owner individual_pro entity'
            USING ERRCODE = '22023';
    END IF;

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

    v_subscriber_profile_id := v_account.profile_id;
    v_amount := v_plan.amount;

    PERFORM pg_advisory_xact_lock(
        hashtextextended('subscription-cycle-entity:' || v_account.entity_id::text, 0)
    );

    SELECT c.* INTO v_prev
      FROM finance.subscription_cycles AS c
     WHERE c.entity_id = v_account.entity_id
     ORDER BY c.annual_sequence DESC, c.created_at DESC
     LIMIT 1
     FOR UPDATE;

    v_annual_sequence := COALESCE(v_prev.annual_sequence, 0) + 1;

    IF v_annual_sequence = 1 THEN
        v_cycle_type := 'initial_' || v_cycle_label;
        v_period_start := COALESCE(p_requested_start_date, v_today);
        IF v_period_start < v_today THEN
            RAISE EXCEPTION 'Initial subscription start cannot be in the past'
                USING ERRCODE = '22023';
        END IF;
    ELSE
        v_cycle_type := 'renewal_' || v_cycle_label;
        IF v_prev.id IS NULL THEN
            RAISE EXCEPTION 'Renewal requires a previous subscription cycle'
                USING ERRCODE = '55000';
        END IF;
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
         WHERE c.billing_account_id = p_billing_account_id
           AND c.plan_id = p_plan_id
           AND c.period_start = v_period_start
    ) THEN
        RAISE EXCEPTION 'A subscription cycle already exists for this account, plan and period start'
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
        billing_account_id, plan_id, status, start_date, end_date, auto_renew
    ) VALUES (
        p_billing_account_id, p_plan_id, 'pending',
        v_period_start::timestamp AT TIME ZONE 'Africa/Nairobi',
        (v_period_end + 1)::timestamp AT TIME ZONE 'Africa/Nairobi',
        false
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
        'subscription_cycle_id', v_cycle_id,
        'plan_id', p_plan_id,
        'subscriber_profile_id', v_subscriber_profile_id
    );

    v_obligation_id := finance.create_obligation(
        v_account.entity_id,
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
        id, billing_account_id, subscriber_profile_id, entity_id, plan_id,
        active_subscription_id, annual_sequence, cycle_type, previous_cycle_id,
        period_start, period_end, invoice_id, obligation_id,
        amount, currency, status, idempotency_key
    ) VALUES (
        v_cycle_id, p_billing_account_id, v_subscriber_profile_id, v_account.entity_id,
        p_plan_id, v_active_subscription_id, v_annual_sequence, v_cycle_type,
        v_prev.id, v_period_start, v_period_end, v_invoice_id, v_obligation_id,
        v_amount, v_currency, 'pending', v_idempotency_key
    );

    RETURN QUERY
    SELECT v_cycle_id, v_active_subscription_id, v_invoice_id, v_obligation_id,
           v_annual_sequence, v_cycle_type, v_period_start, v_period_end,
           v_amount, v_currency, 'pending'::text;
END;
$function$;

REVOKE ALL ON FUNCTION "finance"."create_subscription_cycle"(uuid, uuid, text, text, date, timestamp with time zone)
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "finance"."create_subscription_cycle"(uuid, uuid, text, text, date, timestamp with time zone)
    TO "service_role";

COMMENT ON FUNCTION "finance"."create_subscription_cycle"(uuid, uuid, text, text, date, timestamp with time zone)
    IS 'Creates/reuses a pending monthly, quarterly or yearly personal subscription cycle using Entity-scoped sequencing. No contract or entitlement activation.';

CREATE OR REPLACE FUNCTION "finance"."create_annual_subscription"(
    "p_billing_account_id" uuid,
    "p_plan_id" uuid,
    "p_invoice_number" text,
    "p_idempotency_key" text,
    "p_requested_start_date" date DEFAULT NULL,
    "p_due_at" timestamp with time zone DEFAULT NULL
)
RETURNS TABLE (
    "subscription_cycle_id" uuid,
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
    v_account system.billing_accounts%ROWTYPE;
    v_plan system.subscription_plans%ROWTYPE;
    v_entity core.entities%ROWTYPE;
    v_prev finance.subscription_cycles%ROWTYPE;
    v_platform_entity_id uuid;
    v_subscriber_profile_id uuid;
    v_cycle_id uuid;
    v_active_subscription_id uuid;
    v_invoice_id uuid;
    v_obligation_id uuid;
    v_annual_sequence integer;
    v_cycle_type text;
    v_period_start date;
    v_period_end date;
    v_amount numeric(20,4);
    v_currency text := 'KES';
    v_invoice_number text := nullif(btrim(p_invoice_number), '');
    v_idempotency_key text := nullif(btrim(p_idempotency_key), '');
    v_metadata jsonb;
BEGIN
    IF v_invoice_number IS NULL OR v_idempotency_key IS NULL THEN
        RAISE EXCEPTION 'Invoice number and idempotency key are required'
            USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_existing
      FROM finance.subscription_cycles
     WHERE idempotency_key = v_idempotency_key;

    IF FOUND THEN
        SELECT i.invoice_number INTO v_existing_invoice_number
          FROM system.invoices i
         WHERE i.id = v_existing.invoice_id;

        IF v_existing.billing_account_id IS DISTINCT FROM p_billing_account_id
           OR v_existing.plan_id IS DISTINCT FROM p_plan_id
           OR v_existing_invoice_number IS DISTINCT FROM v_invoice_number THEN
            RAISE EXCEPTION 'Idempotency key was already used with different purchase data'
                USING ERRCODE = '23505';
        END IF;

        RETURN QUERY
        SELECT v_existing.id, v_existing.active_subscription_id, v_existing.invoice_id,
               v_existing.obligation_id, v_existing.annual_sequence, v_existing.cycle_type,
               v_existing.period_start, v_existing.period_end, v_existing.amount,
               v_existing.currency, v_existing.status;
        RETURN;
    END IF;

    SELECT * INTO STRICT v_account
      FROM system.billing_accounts
     WHERE id = p_billing_account_id;

    IF v_account.status <> 'active'
       OR v_account.account_type <> 'individual'
       OR v_account.currency <> 'KES'
       OR v_account.profile_id IS NULL
       OR v_account.entity_id IS NULL THEN
        RAISE EXCEPTION 'Only active KES personal/individual billing accounts can buy annual subscriptions'
            USING ERRCODE = '22023';
    END IF;

    SELECT * INTO STRICT v_entity
      FROM core.entities
     WHERE id = v_account.entity_id
       AND is_active IS TRUE;

    IF v_entity.entity_type <> 'individual_pro'
       OR v_entity.owner_id <> v_account.profile_id THEN
        RAISE EXCEPTION 'Billing account entity is not the owner individual_pro entity'
            USING ERRCODE = '22023';
    END IF;

    SELECT * INTO STRICT v_plan
      FROM system.subscription_plans
     WHERE id = p_plan_id
       AND is_active IS TRUE;

    IF v_plan.billing_cycle <> 'yearly'
       OR v_plan.currency <> 'KES'
       OR v_plan.amount <= 0 THEN
        RAISE EXCEPTION 'Plan must be an active positive-amount yearly KES plan'
            USING ERRCODE = '22023';
    END IF;

    SELECT id INTO STRICT v_platform_entity_id
      FROM core.entities
     WHERE is_active IS TRUE
       AND metadata->>'platform_entity' = 'true'
       AND metadata->>'purpose' = 'platform_administration';

    v_subscriber_profile_id := v_account.profile_id;
    v_amount := v_plan.amount;

    PERFORM pg_advisory_xact_lock(
        hashtextextended('subscription-cycle-entity:' || v_account.entity_id::text, 0)
    );

    SELECT c.* INTO v_prev
      FROM finance.subscription_cycles AS c
     WHERE c.entity_id = v_account.entity_id
     ORDER BY c.annual_sequence DESC, c.created_at DESC
     LIMIT 1
     FOR UPDATE;

    v_annual_sequence := COALESCE(v_prev.annual_sequence, 0) + 1;

    IF v_annual_sequence = 1 THEN
        v_cycle_type := 'initial_annual';
        v_period_start := COALESCE(p_requested_start_date, current_date);
        IF v_period_start < current_date THEN
            RAISE EXCEPTION 'Initial annual subscription start cannot be in the past'
                USING ERRCODE = '22023';
        END IF;
    ELSE
        v_cycle_type := 'renewal_annual';
        IF v_prev.id IS NULL THEN
            RAISE EXCEPTION 'Renewal requires a previous annual cycle'
                USING ERRCODE = '55000';
        END IF;
        v_period_start := CASE
            WHEN current_date <= v_prev.period_end THEN v_prev.period_end + 1
            ELSE current_date
        END;
    END IF;

    v_period_end := (v_period_start + interval '1 year' - interval '1 day')::date;

    IF EXISTS (
        SELECT 1
          FROM finance.subscription_cycles AS c
         WHERE c.billing_account_id = p_billing_account_id
           AND c.plan_id = p_plan_id
           AND c.period_start = v_period_start
    ) THEN
        RAISE EXCEPTION 'An annual cycle already exists for this account, plan and period start'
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
        billing_account_id, plan_id, status, start_date, end_date, auto_renew
    ) VALUES (
        p_billing_account_id, p_plan_id, 'pending',
        v_period_start::timestamp AT TIME ZONE 'Africa/Nairobi',
        (v_period_end + 1)::timestamp AT TIME ZONE 'Africa/Nairobi',
        false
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
        'billing_cycle', 'yearly',
        'subscription_cycle_id', v_cycle_id,
        'plan_id', p_plan_id,
        'subscriber_profile_id', v_subscriber_profile_id
    );

    v_obligation_id := finance.create_obligation(
        v_account.entity_id,
        v_platform_entity_id,
        v_amount,
        v_currency,
        'subscription-obligation:' || v_cycle_id::text,
        'subscription',
        NULL,
        NULL,
        p_due_at,
        'Annual personal subscription cycle ' || v_cycle_id::text,
        v_metadata
    );

    INSERT INTO finance.subscription_cycles (
        id, billing_account_id, subscriber_profile_id, entity_id, plan_id,
        active_subscription_id, annual_sequence, cycle_type, previous_cycle_id,
        period_start, period_end, invoice_id, obligation_id,
        amount, currency, status, idempotency_key
    ) VALUES (
        v_cycle_id, p_billing_account_id, v_subscriber_profile_id, v_account.entity_id,
        p_plan_id, v_active_subscription_id, v_annual_sequence, v_cycle_type,
        v_prev.id, v_period_start, v_period_end, v_invoice_id, v_obligation_id,
        v_amount, v_currency, 'pending', v_idempotency_key
    );

    RETURN QUERY
    SELECT v_cycle_id, v_active_subscription_id, v_invoice_id, v_obligation_id,
           v_annual_sequence, v_cycle_type, v_period_start, v_period_end,
           v_amount, v_currency, 'pending'::text;
END;
$function$;

REVOKE ALL ON FUNCTION "finance"."create_annual_subscription"(uuid, uuid, text, text, date, timestamp with time zone)
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "finance"."create_annual_subscription"(uuid, uuid, text, text, date, timestamp with time zone)
    TO "service_role";

COMMENT ON FUNCTION "finance"."create_annual_subscription"(uuid, uuid, text, text, date, timestamp with time zone)
    IS 'Legacy annual subscription creation using Entity-scoped sequencing. Prefer contract-linked create_scoped_subscription_cycle.';

-- ----------------------------------------------------------------------------
-- Entity-scoped sequence uniqueness
-- ----------------------------------------------------------------------------
DROP INDEX IF EXISTS "finance"."subscription_cycles_subscriber_sequence_key";
CREATE UNIQUE INDEX IF NOT EXISTS "subscription_cycles_entity_sequence_key"
    ON "finance"."subscription_cycles" ("entity_id", "annual_sequence");

-- ----------------------------------------------------------------------------
-- Entity-authorized subscription payment initiation
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "finance"."request_annual_subscription_mpesa_attempt"(
    "p_subscription_cycle_id" uuid,
    "p_phone" text,
    "p_idempotency_key" text
)
RETURNS TABLE (
    "payment_attempt_id" uuid,
    "subscription_cycle_id" uuid,
    "obligation_id" uuid,
    "amount" numeric,
    "currency" text,
    "attempt_status" text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, finance, system, core, auth
AS $function$
DECLARE
    v_cycle finance.subscription_cycles%ROWTYPE;
    v_profile_id uuid := core.current_profile_id();
    v_attempt_id uuid;
BEGIN
    IF auth.uid() IS NULL OR v_profile_id IS NULL THEN
        RAISE EXCEPTION 'An active authenticated subscription administrator is required'
            USING ERRCODE = '42501';
    END IF;
    IF p_subscription_cycle_id IS NULL THEN
        RAISE EXCEPTION 'Subscription cycle id is required'
            USING ERRCODE = '22023';
    END IF;

    SELECT * INTO STRICT v_cycle
      FROM finance.subscription_cycles
     WHERE id = p_subscription_cycle_id
     FOR UPDATE;

    IF NOT EXISTS (
        SELECT 1
          FROM core.entities AS e
         WHERE e.id = v_cycle.entity_id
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
                      AND em.can_manage IS TRUE
               )
           )
    ) THEN
        RAISE EXCEPTION 'Caller cannot administer billing for this Entity'
            USING ERRCODE = '42501';
    END IF;

    IF v_cycle.status <> 'pending' THEN
        RAISE EXCEPTION 'Only a pending subscription cycle can start payment'
            USING ERRCODE = '55000';
    END IF;
    IF v_cycle.active_subscription_id IS NULL
       OR NOT EXISTS (
           SELECT 1
             FROM system.active_subscriptions AS a
            WHERE a.id = v_cycle.active_subscription_id
              AND a.billing_account_id = v_cycle.billing_account_id
              AND a.plan_id = v_cycle.plan_id
              AND a.status = 'pending'
       ) THEN
        RAISE EXCEPTION 'Pending subscription access row is missing or inconsistent'
            USING ERRCODE = '55000';
    END IF;
    IF NOT EXISTS (
        SELECT 1
          FROM system.invoices AS i
         WHERE i.id = v_cycle.invoice_id
           AND i.billing_account_id = v_cycle.billing_account_id
           AND i.status = 'pending'
           AND i.total_amount = v_cycle.amount
           AND i.currency = v_cycle.currency
    ) THEN
        RAISE EXCEPTION 'Pending subscription invoice is missing or inconsistent'
            USING ERRCODE = '55000';
    END IF;
    IF NOT EXISTS (
        SELECT 1
          FROM finance.obligations AS o
         WHERE o.id = v_cycle.obligation_id
           AND o.obligation_type = 'subscription'
           AND o.status IN ('open', 'partially_settled')
           AND o.amount = v_cycle.amount
           AND o.currency = v_cycle.currency
           AND o.metadata->>'finance_charge_code' = 'subscription'
           AND o.metadata->>'subscription_cycle_id' = v_cycle.id::text
    ) THEN
        RAISE EXCEPTION 'Subscription Finance obligation is missing or inconsistent'
            USING ERRCODE = '55000';
    END IF;

    v_attempt_id := finance.request_mpesa_attempt(
        v_cycle.obligation_id,
        v_cycle.amount,
        p_phone,
        p_idempotency_key
    );

    RETURN QUERY
    SELECT a.id, v_cycle.id, a.obligation_id, a.amount, a.currency, a.status
      FROM finance.payment_attempts AS a
     WHERE a.id = v_attempt_id;
END;
$function$;

REVOKE ALL ON FUNCTION "finance"."request_annual_subscription_mpesa_attempt"(uuid, text, text)
    FROM PUBLIC, "anon", "authenticated", "service_role";
GRANT EXECUTE ON FUNCTION "finance"."request_annual_subscription_mpesa_attempt"(uuid, text, text)
    TO "authenticated";

COMMENT ON FUNCTION "finance"."request_annual_subscription_mpesa_attempt"(uuid, text, text)
    IS 'Starts/reuses an M-Pesa attempt for a pending Entity-owned subscription cycle. Requires Entity owner or can_manage authority.';

-- ----------------------------------------------------------------------------
-- Contract activation from authoritative Finance cycle activation
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "system"."activate_subscription_contract_from_cycle"()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, system, finance, core
AS $function$
DECLARE
    v_contract system.subscription_contracts%ROWTYPE;
BEGIN
    IF NEW.status = 'active'
       AND NEW.subscription_id IS NOT NULL
       AND OLD.status IS DISTINCT FROM 'active' THEN
        SELECT * INTO v_contract
          FROM system.subscription_contracts
         WHERE id = NEW.subscription_id
         FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Activated cycle has no subscription contract'
                USING ERRCODE = '55000';
        END IF;

        IF v_contract.owner_entity_id IS DISTINCT FROM NEW.entity_id
           OR v_contract.billing_account_id IS DISTINCT FROM NEW.billing_account_id
           OR v_contract.plan_id IS DISTINCT FROM NEW.plan_id THEN
            RAISE EXCEPTION 'Activated cycle does not match its subscription contract'
                USING ERRCODE = '55000';
        END IF;

        UPDATE system.subscription_contracts
           SET status = 'active'
         WHERE id = v_contract.id
           AND status IN ('pending', 'active');

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Subscription contract is not activatable'
                USING ERRCODE = '55000';
        END IF;
    END IF;

    RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION "system"."activate_subscription_contract_from_cycle"()
    FROM PUBLIC, "anon", "authenticated", "service_role";

DROP TRIGGER IF EXISTS "trg_activate_subscription_contract_from_cycle"
    ON "finance"."subscription_cycles";
CREATE TRIGGER "trg_activate_subscription_contract_from_cycle"
AFTER UPDATE OF "status" ON "finance"."subscription_cycles"
FOR EACH ROW EXECUTE FUNCTION "system"."activate_subscription_contract_from_cycle"();

-- ----------------------------------------------------------------------------
-- Authenticated Entity-scoped purchase wrapper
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

    PERFORM pg_advisory_xact_lock(
        hashtextextended('entity-subscription-contract:' || v_entity_id::text, 0)
    );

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
-- Frequency-neutral comments on the existing Finance activation path
-- ----------------------------------------------------------------------------
COMMENT ON FUNCTION "finance"."request_annual_subscription_mpesa_attempt"(uuid, text, text)
    IS 'Starts/reuses an M-Pesa attempt for a pending Entity-owned subscription cycle. Requires Entity owner or can_manage authority.';
COMMENT ON FUNCTION "finance"."complete_annual_subscription"(uuid, uuid)
    IS 'Consumes a fully settled Finance subscription obligation and activates its subscription cycle. Finance remains the payment truth.';
COMMENT ON FUNCTION "finance"."confirm_annual_subscription_payment"(uuid, uuid)
    IS 'Service-role atomic Finance finalization plus subscription activation for any supported billing frequency.';

COMMIT;
