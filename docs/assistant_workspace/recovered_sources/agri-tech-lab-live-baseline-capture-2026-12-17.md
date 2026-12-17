# Live Agritech Lab baseline capture — 17 December 2026

**Source:** Supabase project `erbxiqdfjmqnoeyjupru`, schema `agri_tech_lab`  
**Method:** Read-only PostgreSQL catalog queries using `pg_get_functiondef`, `pg_get_triggerdef`, ownership, ACL and function configuration metadata.  
**Purpose:** Reconciliation evidence only. This file is not a migration and must not be executed.  
**Capture status:** 60 functions and 75 non-internal triggers captured with definitions.  
**Caution:** Point-in-time source capture. Re-run before any future migration if the live schema changes.

## Function definitions, owners, execution ACLs and configuration

### `agri_tech_lab._accept_sharing_agreement_version_impl(uuid,text,text)`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab._accept_sharing_agreement_version_impl(p_version_id uuid, p_terms_hash text, p_request_reference text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_version agri_tech_lab.sharing_agreement_versions%ROWTYPE;
  v_agreement agri_tech_lab.sharing_agreements%ROWTYPE;
  v_actor uuid;
  v_entity uuid;
  v_acceptance uuid;
  v_count integer;
  v_scope record;
BEGIN
  SELECT * INTO v_version FROM agri_tech_lab.sharing_agreement_versions WHERE id=p_version_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Version not found' USING ERRCODE='23503'; END IF;
  SELECT * INTO v_agreement FROM agri_tech_lab.sharing_agreements WHERE id=v_version.agreement_id FOR SHARE;
  IF v_version.status <> 'pending_acceptance' OR p_terms_hash IS DISTINCT FROM v_version.terms_hash
     OR p_request_reference IS NULL OR btrim(p_request_reference)='' THEN
    RAISE EXCEPTION 'Acceptance requires the exact pending version and terms hash' USING ERRCODE='42501';
  END IF;
  v_actor := core.current_profile_id();
  IF v_actor IS NULL THEN RAISE EXCEPTION 'Authenticated profile required' USING ERRCODE='42501'; END IF;
  IF EXISTS (SELECT 1 FROM agri_tech_lab.sharing_agreement_acceptances AS a
             WHERE a.version_id=p_version_id AND a.signatory_profile_id=v_actor AND a.terms_hash=v_version.terms_hash) THEN
    SELECT a.id INTO v_acceptance FROM agri_tech_lab.sharing_agreement_acceptances AS a
    WHERE a.version_id=p_version_id AND a.signatory_profile_id=v_actor;
    RETURN v_acceptance;
  END IF;
  IF EXISTS (SELECT 1 FROM core.entities AS e WHERE e.id=v_agreement.granting_entity_id AND e.owner_id=v_actor) THEN
    PERFORM agri_tech_lab.assert_sharing_signatory(v_agreement.granting_entity_id);
    v_entity := v_agreement.granting_entity_id;
  ELSIF EXISTS (SELECT 1 FROM core.entities AS e WHERE e.id=v_agreement.receiving_entity_id AND e.owner_id=v_actor) THEN
    PERFORM agri_tech_lab.assert_sharing_signatory(v_agreement.receiving_entity_id);
    v_entity := v_agreement.receiving_entity_id;
  ELSE
    RAISE EXCEPTION 'Actor cannot accept on behalf of either Entity' USING ERRCODE='42501';
  END IF;
  FOR v_scope IN
    SELECT s.device_id,s.resource_id FROM agri_tech_lab.sharing_agreement_version_scopes AS s WHERE s.version_id=p_version_id
  LOOP
    IF v_scope.device_id IS NOT NULL AND NOT agri_tech_lab.assert_sharing_subject_owner('device',v_scope.device_id,v_agreement.granting_entity_id) THEN
      RAISE EXCEPTION 'Granting Entity no longer owns an active scoped device' USING ERRCODE='42501';
    ELSIF v_scope.resource_id IS NOT NULL AND NOT agri_tech_lab.assert_sharing_subject_owner('resource',v_scope.resource_id,v_agreement.granting_entity_id) THEN
      RAISE EXCEPTION 'Granting Entity no longer owns an active scoped resource' USING ERRCODE='42501';
    END IF;
  END LOOP;
  INSERT INTO agri_tech_lab.sharing_agreement_acceptances
    (agreement_id,version_id,represented_entity_id,signatory_profile_id,terms_hash,request_reference)
  VALUES (v_agreement.id,p_version_id,v_entity,v_actor,v_version.terms_hash,p_request_reference)
  RETURNING id INTO v_acceptance;
  INSERT INTO agri_tech_lab.sharing_agreement_events
    (agreement_id,version_id,actor_profile_id,represented_entity_id,event_type,previous_state,new_state,terms_hash,authority_evidence,request_reference)
  VALUES (v_agreement.id,p_version_id,v_actor,v_entity,
    CASE WHEN v_entity=v_agreement.granting_entity_id THEN 'granting_acceptance' ELSE 'receiving_acceptance' END,
    'pending_acceptance','pending_acceptance',v_version.terms_hash,
    jsonb_build_object('signatory_rule','canonical_owner_active_member'),p_request_reference);
  SELECT count(*) INTO v_count FROM agri_tech_lab.sharing_agreement_acceptances AS a
  WHERE a.version_id=p_version_id AND a.terms_hash=v_version.terms_hash
    AND a.represented_entity_id IN (v_agreement.granting_entity_id,v_agreement.receiving_entity_id);
  IF v_count=2 THEN
    -- The activation trigger independently validates both recorded signatories.
    -- Do not test both entities against the current caller's identity here.
    UPDATE agri_tech_lab.sharing_agreement_versions
    SET status='active',row_version=row_version+1 WHERE id=p_version_id;
    INSERT INTO agri_tech_lab.sharing_agreement_events
      (agreement_id,version_id,actor_profile_id,represented_entity_id,event_type,previous_state,new_state,terms_hash,authority_evidence,request_reference)
    VALUES (v_agreement.id,p_version_id,v_actor,v_entity,'activated','pending_acceptance','active',v_version.terms_hash,
      jsonb_build_object('bilateral_acceptance_count',2,'ownership_revalidated',true),p_request_reference);
  END IF;
  RETURN v_acceptance;
END
$function$
```

### `agri_tech_lab._create_sharing_agreement_impl(uuid,uuid,timestamp with time zone,timestamp with time zone,jsonb,text)`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab._create_sharing_agreement_impl(p_granting_entity_id uuid, p_receiving_entity_id uuid, p_valid_from timestamp with time zone, p_valid_until timestamp with time zone, p_terms jsonb, p_request_reference text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_actor uuid; v_id uuid;
BEGIN
  IF p_granting_entity_id IS NULL OR p_receiving_entity_id IS NULL OR p_granting_entity_id = p_receiving_entity_id
     OR p_valid_from IS NULL OR (p_valid_until IS NOT NULL AND p_valid_until <= p_valid_from)
     OR jsonb_typeof(p_terms) <> 'object' OR p_request_reference IS NULL OR btrim(p_request_reference) = '' THEN
    RAISE EXCEPTION 'Invalid agreement parties, validity, terms, or request reference' USING ERRCODE = '23514';
  END IF;
  v_actor := agri_tech_lab.assert_sharing_signatory(p_granting_entity_id);
  PERFORM 1 FROM core.entities e WHERE e.id = p_receiving_entity_id AND e.is_active IS TRUE FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Receiving Entity must be active' USING ERRCODE = '42501'; END IF;
  INSERT INTO agri_tech_lab.sharing_agreements
    (granting_entity_id, receiving_entity_id, agreement_status, valid_from, valid_until, created_by_profile_id, agreement_metadata)
  VALUES (p_granting_entity_id, p_receiving_entity_id, 'draft', p_valid_from, p_valid_until, v_actor, p_terms)
  RETURNING id INTO v_id;
  INSERT INTO agri_tech_lab.sharing_agreement_events
    (agreement_id, actor_profile_id, represented_entity_id, event_type, previous_state, new_state, request_reference)
  VALUES (v_id, v_actor, p_granting_entity_id, 'agreement_created', NULL, 'draft', p_request_reference);
  RETURN v_id;
END
$function$
```

### `agri_tech_lab._publish_sharing_agreement_version_impl(uuid,timestamp with time zone,timestamp with time zone,jsonb,jsonb,text)`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab._publish_sharing_agreement_version_impl(p_agreement_id uuid, p_valid_from timestamp with time zone, p_valid_until timestamp with time zone, p_terms jsonb, p_scopes jsonb, p_request_reference text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_agreement agri_tech_lab.sharing_agreements%ROWTYPE; v_actor uuid; v_version uuid;
        v_previous agri_tech_lab.sharing_agreement_versions%ROWTYPE; v_number integer;
        v_scope record; v_scopes jsonb := '[]'::jsonb; v_snapshot jsonb; v_hash text;
BEGIN
  SELECT * INTO v_agreement FROM agri_tech_lab.sharing_agreements WHERE id = p_agreement_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Agreement not found' USING ERRCODE = '23503'; END IF;
  v_actor := agri_tech_lab.assert_sharing_signatory(v_agreement.granting_entity_id);
  IF p_valid_from IS NULL OR (p_valid_until IS NOT NULL AND p_valid_until <= p_valid_from)
     OR jsonb_typeof(p_terms) <> 'object' OR jsonb_typeof(p_scopes) <> 'array'
     OR jsonb_array_length(p_scopes) = 0 OR p_request_reference IS NULL OR btrim(p_request_reference) = '' THEN
    RAISE EXCEPTION 'Version requires object terms, nonempty typed scopes, valid dates, and request reference' USING ERRCODE = '23514';
  END IF;
  SELECT * INTO v_previous FROM agri_tech_lab.sharing_agreement_versions
  WHERE agreement_id = p_agreement_id ORDER BY version_number DESC LIMIT 1 FOR UPDATE;
  IF FOUND THEN
    IF v_previous.status IN ('pending_acceptance','active','suspended') THEN
      UPDATE agri_tech_lab.sharing_agreement_versions SET status='superseded', superseded_at=clock_timestamp(),
        supersession_evidence=jsonb_build_object('reason','new_version_published'), row_version=row_version+1
      WHERE id=v_previous.id;
      INSERT INTO agri_tech_lab.sharing_agreement_events
        (agreement_id,version_id,actor_profile_id,represented_entity_id,event_type,previous_state,new_state,terms_hash,authority_evidence,request_reference)
      VALUES (p_agreement_id,v_previous.id,v_actor,v_agreement.granting_entity_id,'superseded',v_previous.status,'superseded',v_previous.terms_hash,
        jsonb_build_object('ownership_rule','granting_entity_owns_exact_subjects'),p_request_reference);
    END IF;
    v_number := v_previous.version_number + 1;
  ELSE v_number := 1; END IF;
  FOR v_scope IN
    SELECT x.target_type, x.target_id, x.action
    FROM jsonb_to_recordset(p_scopes) AS x(target_type text,target_id uuid,action text)
    ORDER BY x.target_type, x.target_id, x.action
  LOOP
    IF v_scope.target_type NOT IN ('device','resource') OR v_scope.action NOT IN ('view','use','schedule','maintain')
       OR NOT agri_tech_lab.assert_sharing_subject_owner(v_scope.target_type,v_scope.target_id,v_agreement.granting_entity_id) THEN
      RAISE EXCEPTION 'Scope target must be an active, exactly owned device/resource and action must be view/use/schedule/maintain' USING ERRCODE = '42501';
    END IF;
    v_scopes := v_scopes || jsonb_build_array(jsonb_build_object('target_type',v_scope.target_type,'target_id',v_scope.target_id,'action',v_scope.action));
  END LOOP;
  IF jsonb_array_length(v_scopes) <> jsonb_array_length(p_scopes) THEN
    RAISE EXCEPTION 'Each scope must contain target_type, target_id and action' USING ERRCODE = '23514';
  END IF;
  v_snapshot := jsonb_build_object('agreement_id',p_agreement_id,'version_number',v_number,
    'granting_entity_id',v_agreement.granting_entity_id,'receiving_entity_id',v_agreement.receiving_entity_id,
    'valid_from',p_valid_from,'valid_until',p_valid_until,'terms',p_terms,'scopes',v_scopes);
  v_hash := encode(extensions.digest(convert_to(v_snapshot::text,'UTF8'),'sha256'),'hex');
  INSERT INTO agri_tech_lab.sharing_agreement_versions
    (agreement_id,version_number,previous_version_id,status,creator_profile_id,valid_from,valid_until,terms_snapshot,terms_hash,request_reference)
  VALUES (p_agreement_id,v_number,v_previous.id,'pending_acceptance',v_actor,p_valid_from,p_valid_until,v_snapshot,v_hash,p_request_reference)
  RETURNING id INTO v_version;
  FOR v_scope IN SELECT x.target_type,x.target_id,x.action FROM jsonb_to_recordset(v_scopes) AS x(target_type text,target_id uuid,action text)
  LOOP
    INSERT INTO agri_tech_lab.sharing_agreement_version_scopes(version_id,device_id,resource_id,action)
    VALUES (v_version,CASE WHEN v_scope.target_type='device' THEN v_scope.target_id END,
      CASE WHEN v_scope.target_type='resource' THEN v_scope.target_id END,v_scope.action);
  END LOOP;
  INSERT INTO agri_tech_lab.sharing_agreement_events
    (agreement_id,version_id,actor_profile_id,represented_entity_id,event_type,previous_state,new_state,terms_hash,authority_evidence,request_reference)
  VALUES (p_agreement_id,v_version,v_actor,v_agreement.granting_entity_id,'version_published',NULL,'pending_acceptance',v_hash,
    jsonb_build_object('authority_rule','owner_entity_id_exact_subject_match','verified_subject_count',jsonb_array_length(v_scopes)),p_request_reference);
  RETURN v_version;
END
$function$
```

### `agri_tech_lab._transition_sharing_version(uuid,text,jsonb,text)`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab._transition_sharing_version(p_version_id uuid, p_target text, p_evidence jsonb, p_request_reference text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v agri_tech_lab.sharing_agreement_versions%ROWTYPE;
  a agri_tech_lab.sharing_agreements%ROWTYPE;
  v_actor uuid;
  v_entity uuid;
BEGIN
  SELECT * INTO v FROM agri_tech_lab.sharing_agreement_versions WHERE id=p_version_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Version not found' USING ERRCODE='23503'; END IF;
  SELECT * INTO a FROM agri_tech_lab.sharing_agreements WHERE id=v.agreement_id FOR SHARE;
  IF core.current_profile_id()=(SELECT owner_id FROM core.entities WHERE id=a.granting_entity_id) THEN
    PERFORM agri_tech_lab.assert_sharing_signatory(a.granting_entity_id);
    v_entity:=a.granting_entity_id;
  ELSIF core.current_profile_id()=(SELECT owner_id FROM core.entities WHERE id=a.receiving_entity_id) THEN
    PERFORM agri_tech_lab.assert_sharing_signatory(a.receiving_entity_id);
    v_entity:=a.receiving_entity_id;
  ELSE
    RAISE EXCEPTION 'Only a current canonical Entity owner may change lifecycle' USING ERRCODE='42501';
  END IF;
  v_actor:=core.current_profile_id();
  IF p_request_reference IS NULL OR btrim(p_request_reference)='' OR jsonb_typeof(COALESCE(p_evidence,'{}'::jsonb))<>'object' THEN
    RAISE EXCEPTION 'Lifecycle evidence and request reference are required' USING ERRCODE='23514';
  END IF;
  IF p_target='revoked' AND v.status IN ('pending_acceptance','active','suspended') THEN
    UPDATE agri_tech_lab.sharing_agreement_versions
    SET status='revoked',revoked_at=clock_timestamp(),revocation_evidence=COALESCE(p_evidence,'{}'::jsonb),row_version=row_version+1
    WHERE id=p_version_id;
  ELSIF p_target='suspended' AND v.status IN ('pending_acceptance','active') THEN
    UPDATE agri_tech_lab.sharing_agreement_versions
    SET status='suspended',suspended_at=clock_timestamp(),suspension_evidence=COALESCE(p_evidence,'{}'::jsonb),row_version=row_version+1
    WHERE id=p_version_id;
  ELSIF p_target='active' AND v.status='suspended' AND (v.valid_until IS NULL OR v.valid_until>clock_timestamp()) THEN
    IF (SELECT count(*) FROM agri_tech_lab.sharing_agreement_acceptances AS x
        WHERE x.version_id=p_version_id AND x.terms_hash=v.terms_hash)=2 THEN
      -- The activation trigger validates both persisted signatories and all scopes.
      UPDATE agri_tech_lab.sharing_agreement_versions SET status='active',row_version=row_version+1 WHERE id=p_version_id;
    ELSE
      RAISE EXCEPTION 'Bilateral acceptance is required to resume' USING ERRCODE='42501';
    END IF;
  ELSE
    RAISE EXCEPTION 'Invalid or terminal lifecycle transition' USING ERRCODE='23514';
  END IF;
  INSERT INTO agri_tech_lab.sharing_agreement_events
    (agreement_id,version_id,actor_profile_id,represented_entity_id,event_type,previous_state,new_state,terms_hash,authority_evidence,request_reference)
  VALUES (v.agreement_id,p_version_id,v_actor,v_entity,
    CASE p_target WHEN 'revoked' THEN 'revoked' WHEN 'suspended' THEN 'suspended' ELSE 'resumed' END,
    v.status,p_target,v.terms_hash,COALESCE(p_evidence,'{}'::jsonb),p_request_reference);
END
$function$
```

### `agri_tech_lab.accept_sharing_agreement_version(uuid,text,text)`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres,authenticated=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.accept_sharing_agreement_version(p_version_id uuid, p_terms_hash text, p_request_reference text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v agri_tech_lab.sharing_agreement_versions%ROWTYPE; a agri_tech_lab.sharing_agreements%ROWTYPE;
        actor uuid; represented uuid; acceptance uuid;
BEGIN
  SELECT * INTO v FROM agri_tech_lab.sharing_agreement_versions WHERE id=p_version_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Version not found' USING ERRCODE='23503'; END IF;
  actor:=core.current_profile_id();
  SELECT * INTO a FROM agri_tech_lab.sharing_agreements WHERE id=v.agreement_id FOR SHARE;
  SELECT x.id,x.represented_entity_id INTO acceptance,represented FROM agri_tech_lab.sharing_agreement_acceptances x
  WHERE x.version_id=p_version_id AND x.signatory_profile_id=actor;
  IF FOUND THEN
    PERFORM agri_tech_lab.assert_sharing_signatory(represented);
    IF p_terms_hash IS DISTINCT FROM v.terms_hash OR p_terms_hash IS DISTINCT FROM
       (SELECT x.terms_hash FROM agri_tech_lab.sharing_agreement_acceptances x WHERE x.id=acceptance) THEN
      RAISE EXCEPTION 'Idempotent acceptance retry has a mismatched hash' USING ERRCODE='23514';
    END IF;
    RETURN acceptance;
  END IF;
  RETURN agri_tech_lab._accept_sharing_agreement_version_impl(p_version_id,p_terms_hash,p_request_reference);
END
$function$
```

### `agri_tech_lab.assert_sharing_signatory(uuid)`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.assert_sharing_signatory(p_entity_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_actor uuid; v_owner uuid; v_active boolean;
BEGIN
  v_actor := core.current_profile_id();
  IF v_actor IS NULL THEN RAISE EXCEPTION 'Authenticated profile required' USING ERRCODE = '42501'; END IF;
  SELECT e.owner_id, e.is_active INTO v_owner, v_active
  FROM core.entities e WHERE e.id = p_entity_id FOR SHARE;
  IF NOT FOUND OR v_active IS DISTINCT FROM TRUE OR v_owner IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION 'Only the active canonical owner may sign for this active Entity' USING ERRCODE = '42501';
  END IF;
  PERFORM 1 FROM users.profiles p
  WHERE p.id = v_actor AND p.auth_user_id = auth.uid() AND p.is_active IS TRUE
    AND p.account_status = 'active' AND p.deleted_at IS NULL FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Signatory profile is not active' USING ERRCODE = '42501'; END IF;
  PERFORM 1 FROM core.entity_members em
  WHERE em.entity_id = p_entity_id AND em.profile_id = v_actor
    AND em.is_active IS TRUE AND em.membership_status = 'active' FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Canonical owner must also have active Entity membership' USING ERRCODE = '42501'; END IF;
  RETURN v_actor;
END
$function$
```

### `agri_tech_lab.assert_sharing_subject_owner(text,uuid,uuid)`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.assert_sharing_subject_owner(p_kind text, p_subject uuid, p_entity uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_owner uuid;
  v_status text;
BEGIN
  IF p_kind = 'device' THEN
    SELECT d.owner_entity_id, d.lifecycle_status INTO v_owner, v_status
    FROM agri_tech_lab.device_registry AS d WHERE d.id = p_subject FOR SHARE;
    RETURN FOUND AND v_owner = p_entity AND v_status = 'active';
  ELSIF p_kind = 'resource' THEN
    SELECT r.owner_entity_id, r.lifecycle_status INTO v_owner, v_status
    FROM agri_tech_lab.resource_registry AS r WHERE r.id = p_subject FOR SHARE;
    RETURN FOUND AND v_owner = p_entity AND v_status = 'active';
  END IF;
  RETURN FALSE;
END
$function$
```

### `agri_tech_lab.capture_authority_scope_audit()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.capture_authority_scope_audit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  INSERT INTO agri_tech_lab.audit_events
    (authority_assignment_id, actor_profile_id, action_type, old_state, new_state)
  VALUES
    (NEW.authority_assignment_id, core.current_profile_id(), 'INSERT', NULL, to_jsonb(NEW));
  RETURN NEW;
END;
$function$
```

### `agri_tech_lab.capture_dataset_classification_catalog_audit()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.capture_dataset_classification_catalog_audit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_actor_profile_id uuid := core.current_profile_id();
BEGIN
  IF v_actor_profile_id IS NULL THEN
    RAISE EXCEPTION 'Classification catalogue changes require an authenticated governance actor for audit'
      USING ERRCODE = '42501';
  END IF;
  INSERT INTO agri_tech_lab.dataset_classification_catalog_audit
    (classification_key, actor_profile_id, operation, previous_state, new_state)
  VALUES (NEW.classification_key, v_actor_profile_id, TG_OP, to_jsonb(OLD), to_jsonb(NEW));
  RETURN NEW;
END;
$function$
```

### `agri_tech_lab.capture_dataset_governance_audit()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.capture_dataset_governance_audit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_new jsonb := CASE WHEN TG_OP = 'DELETE' THEN NULL ELSE to_jsonb(NEW) END;
  v_old jsonb := CASE WHEN TG_OP = 'INSERT' THEN NULL ELSE to_jsonb(OLD) END;
  v_dataset_id uuid;
  v_actor_profile_id uuid;
BEGIN
  v_dataset_id := CASE
    WHEN TG_TABLE_NAME = 'dataset_registry'
      THEN COALESCE((v_new->>'id')::uuid, (v_old->>'id')::uuid)
    ELSE COALESCE((v_new->>'dataset_id')::uuid, (v_old->>'dataset_id')::uuid)
  END;
  v_actor_profile_id := core.current_profile_id();
  IF v_dataset_id IS NULL OR v_actor_profile_id IS NULL THEN
    RAISE EXCEPTION 'Dataset governance changes require a dataset subject and authenticated profile for audit'
      USING ERRCODE = '42501';
  END IF;
  INSERT INTO agri_tech_lab.audit_events
    (dataset_id, actor_profile_id, actor_entity_id, action_type, old_state, new_state, supporting_evidence)
  VALUES
    (v_dataset_id, v_actor_profile_id, core.current_entity_id(), TG_OP, v_old, v_new,
     COALESCE(v_new->'authority_evidence', v_new->'evidence', v_new->'decision_evidence', v_new->'revocation_evidence',
              v_old->'authority_evidence', v_old->'evidence', v_old->'decision_evidence', v_old->'revocation_evidence', '{}'::jsonb));
  RETURN CASE WHEN TG_OP = 'DELETE' THEN OLD ELSE NEW END;
END;
$function$
```

### `agri_tech_lab.capture_foundation_audit()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=pg_catalog"]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.capture_foundation_audit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_new jsonb:=CASE WHEN TG_OP='DELETE' THEN NULL ELSE to_jsonb(NEW) END; v_old jsonb:=CASE WHEN TG_OP='INSERT' THEN NULL ELSE to_jsonb(OLD) END;
 v_id uuid:=COALESCE((v_new->>'id')::uuid,(v_old->>'id')::uuid); v_subject uuid; v_actor uuid; v_dataset uuid;
BEGIN
 v_actor:=core.current_profile_id();
 CASE TG_TABLE_NAME
 WHEN 'device_registry' THEN INSERT INTO agri_tech_lab.audit_events(device_id,actor_profile_id,action_type,old_state,new_state) VALUES(v_id,v_actor,TG_OP,v_old,v_new);
 WHEN 'device_identifiers','device_capabilities','device_resource_links' THEN v_subject:=COALESCE((v_new->>'device_id')::uuid,(v_old->>'device_id')::uuid); INSERT INTO agri_tech_lab.audit_events(device_id,actor_profile_id,action_type,old_state,new_state) VALUES(v_subject,v_actor,TG_OP,v_old,v_new);
 WHEN 'resource_registry' THEN INSERT INTO agri_tech_lab.audit_events(resource_id,actor_profile_id,action_type,old_state,new_state) VALUES(v_id,v_actor,TG_OP,v_old,v_new);
 WHEN 'resource_canonical_links','resource_relations' THEN v_subject:=COALESCE((v_new->>'resource_id')::uuid,(v_new->>'source_resource_id')::uuid,(v_old->>'resource_id')::uuid,(v_old->>'source_resource_id')::uuid); INSERT INTO agri_tech_lab.audit_events(resource_id,actor_profile_id,action_type,old_state,new_state) VALUES(v_subject,v_actor,TG_OP,v_old,v_new);
 WHEN 'capability_versions' THEN INSERT INTO agri_tech_lab.audit_events(capability_version_id,actor_profile_id,action_type,old_state,new_state) VALUES(v_id,v_actor,TG_OP,v_old,v_new);
 WHEN 'operational_locations' THEN INSERT INTO agri_tech_lab.audit_events(operational_location_id,actor_profile_id,action_type,old_state,new_state) VALUES(v_id,v_actor,TG_OP,v_old,v_new);
 WHEN 'location_canonical_links' THEN v_subject:=COALESCE((v_new->>'operational_location_id')::uuid,(v_old->>'operational_location_id')::uuid); INSERT INTO agri_tech_lab.audit_events(operational_location_id,actor_profile_id,action_type,old_state,new_state) VALUES(v_subject,v_actor,TG_OP,v_old,v_new);
 WHEN 'installation_episodes' THEN INSERT INTO agri_tech_lab.audit_events(installation_episode_id,actor_profile_id,action_type,old_state,new_state) VALUES(v_id,v_actor,TG_OP,v_old,v_new);
 WHEN 'authority_assignments' THEN INSERT INTO agri_tech_lab.audit_events(authority_assignment_id,actor_profile_id,action_type,old_state,new_state) VALUES(v_id,v_actor,TG_OP,v_old,v_new);
 WHEN 'sharing_agreements' THEN INSERT INTO agri_tech_lab.audit_events(sharing_agreement_id,actor_profile_id,action_type,old_state,new_state) VALUES(v_id,v_actor,TG_OP,v_old,v_new);
 WHEN 'sharing_agreement_scopes' THEN v_subject:=COALESCE((v_new->>'agreement_id')::uuid,(v_old->>'agreement_id')::uuid); INSERT INTO agri_tech_lab.audit_events(sharing_agreement_id,actor_profile_id,action_type,old_state,new_state) VALUES(v_subject,v_actor,TG_OP,v_old,v_new);
 WHEN 'data_stewardship_links' THEN v_dataset:=COALESCE((v_new->>'dataset_id')::uuid,(v_old->>'dataset_id')::uuid); IF v_dataset IS NULL THEN INSERT INTO agri_tech_lab.audit_events(data_stewardship_link_id,actor_profile_id,action_type,old_state,new_state) VALUES(v_id,v_actor,TG_OP,v_old,v_new); ELSE INSERT INTO agri_tech_lab.audit_events(dataset_id,data_stewardship_link_id,actor_profile_id,actor_entity_id,action_type,old_state,new_state,supporting_evidence) VALUES(v_dataset,v_id,v_actor,core.current_entity_id(),TG_OP,v_old,v_new,COALESCE(v_new->'revocation_evidence',v_old->'revocation_evidence','{}'::jsonb)); END IF;
 ELSE RAISE EXCEPTION 'No audit subject mapping for relation %',TG_TABLE_NAME USING ERRCODE='55000'; END CASE;
 RETURN CASE WHEN TG_OP='DELETE' THEN OLD ELSE NEW END;
END;$function$
```

### `agri_tech_lab.create_sharing_agreement(uuid,uuid,timestamp with time zone,timestamp with time zone,jsonb,text)`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres,authenticated=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.create_sharing_agreement(p_granting_entity_id uuid, p_receiving_entity_id uuid, p_valid_from timestamp with time zone, p_valid_until timestamp with time zone, p_terms jsonb, p_request_reference text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_actor uuid; v_existing uuid; v_receiver uuid; v_terms jsonb;
BEGIN
  v_actor:=agri_tech_lab.assert_sharing_signatory(p_granting_entity_id);
  IF p_request_reference IS NULL OR btrim(p_request_reference)='' THEN RAISE EXCEPTION 'Request reference required' USING ERRCODE='23514'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(p_granting_entity_id::text||':'||p_request_reference,0));
  SELECT ev.agreement_id INTO v_existing FROM agri_tech_lab.sharing_agreement_events ev
  WHERE ev.event_type='agreement_created' AND ev.represented_entity_id=p_granting_entity_id AND ev.request_reference=p_request_reference;
  IF FOUND THEN
    SELECT a.receiving_entity_id,a.agreement_metadata INTO v_receiver,v_terms FROM agri_tech_lab.sharing_agreements a WHERE a.id=v_existing;
    IF v_receiver IS DISTINCT FROM p_receiving_entity_id OR v_terms IS DISTINCT FROM p_terms THEN
      RAISE EXCEPTION 'Idempotency reference was already used with different agreement inputs' USING ERRCODE='23505';
    END IF;
    RETURN v_existing;
  END IF;
  RETURN agri_tech_lab._create_sharing_agreement_impl(p_granting_entity_id,p_receiving_entity_id,p_valid_from,p_valid_until,p_terms,p_request_reference);
END
$function$
```

### `agri_tech_lab.direct_authority_action_compatible(uuid,uuid,text)`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.direct_authority_action_compatible(p_device_id uuid, p_resource_id uuid, p_action text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  SELECT CASE
    WHEN p_action IN ('view', 'use', 'schedule', 'maintain', 'manage', 'physical_access')
      THEN num_nonnulls(p_device_id, p_resource_id) = 1
    WHEN p_action = 'command' AND p_device_id IS NOT NULL AND p_resource_id IS NULL
      THEN EXISTS (
        SELECT 1
        FROM agri_tech_lab.device_capabilities dc
        JOIN agri_tech_lab.capability_versions cv ON cv.id = dc.capability_version_id
        WHERE dc.device_id = p_device_id
          AND cv.governance_status = 'published'
          AND cv.interaction_kind IN ('control', 'combined')
      )
    ELSE false
  END
$function$
```

### `agri_tech_lab.direct_authority_prerequisites_valid(uuid)`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.direct_authority_prerequisites_valid(p_assignment_id uuid)
 RETURNS boolean
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM agri_tech_lab.authority_assignments aa
    JOIN core.entities e ON e.id = aa.authority_entity_id AND e.is_active IS TRUE
    JOIN agri_tech_lab.role_assignments ra
      ON ra.id = aa.grantor_role_assignment_id
     AND ra.entity_id = aa.authority_entity_id
     AND ra.recipient_profile_id = aa.granted_by_profile_id
     AND ra.role_id = '6f905d92-1c42-4e1a-beb0-fd9e7b7ab712'::uuid
     AND ra.status = 'active'
     AND ra.accepted_at IS NOT NULL
     AND ra.accepted_terms_hash = ra.offered_terms_hash
     AND ra.effective_from <= clock_timestamp()
     AND (ra.expires_at IS NULL OR ra.expires_at > clock_timestamp())
    JOIN core.user_roles ur ON ur.id = ra.role_id AND ur.is_active IS TRUE
    JOIN core.role_permissions rp ON rp.role_id = ur.id AND rp.is_active IS TRUE
    JOIN core.permissions p
      ON p.id = rp.permission_id
     AND p.code = 'agritech.authority.grant'
     AND p.module = 'agri_tech_lab'
     AND p.scope_type = 'module'
    JOIN users.profiles gp
      ON gp.id = aa.granted_by_profile_id
     AND gp.is_active IS TRUE
     AND gp.account_status = 'active'
     AND gp.deleted_at IS NULL
    JOIN users.profiles rp_profile
      ON rp_profile.id = aa.recipient_profile_id
     AND rp_profile.is_active IS TRUE
     AND rp_profile.account_status = 'active'
     AND rp_profile.deleted_at IS NULL
    WHERE aa.id = p_assignment_id
      AND aa.authority_role = 'direct_authority'
      AND aa.parent_authority_assignment_id IS NULL
      AND (
        (aa.device_id IS NOT NULL AND EXISTS (
          SELECT 1 FROM agri_tech_lab.device_registry d
          WHERE d.id = aa.device_id
            AND d.owner_entity_id = aa.authority_entity_id
            AND d.lifecycle_status = 'active'
            AND d.security_status = 'provisioned'
        ))
        OR
        (aa.resource_id IS NOT NULL AND EXISTS (
          SELECT 1 FROM agri_tech_lab.resource_registry r
          WHERE r.id = aa.resource_id
            AND r.owner_entity_id = aa.authority_entity_id
            AND r.lifecycle_status = 'active'
        ))
      )
      AND EXISTS (
        SELECT 1 FROM core.entity_members em
        WHERE em.entity_id = aa.authority_entity_id
          AND em.profile_id = aa.granted_by_profile_id
          AND em.is_active IS TRUE
          AND em.membership_status = 'active'
      )
      AND EXISTS (
        SELECT 1 FROM core.entity_members em
        WHERE em.entity_id = aa.authority_entity_id
          AND em.profile_id = aa.recipient_profile_id
          AND em.is_active IS TRUE
          AND em.membership_status = 'active'
      )
  )
$function$
```

### `agri_tech_lab.evaluate_authorization(agri_tech_lab.authorization_request)`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.evaluate_authorization(p_request agri_tech_lab.authorization_request)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_now timestamptz := clock_timestamp(); v_auth_user_id uuid := auth.uid();
  v_profile_id uuid; v_entity_id uuid; v_context_id uuid; v_context_count bigint;
  v_membership_count bigint; v_assignment_ids uuid[] := ARRAY[]::uuid[];
  v_permission_ids uuid[] := ARRAY[]::uuid[]; v_direct_id uuid; v_direct_count bigint := 0;
  v_agreement_id uuid; v_version_id uuid; v_terms_hash text; v_agreement_count bigint := 0;
  v_subject_owner_entity_id uuid; v_subject_status text; v_classification text;
  v_rights_status text; v_rights_holder_entity_id uuid; v_dataset_lifecycle text;
  v_dataset_grant_id uuid; v_dataset_grant_count bigint := 0; v_stewardship_id uuid;
  v_retention_state jsonb := jsonb_build_object('result','not_applicable');
  v_location_state jsonb := jsonb_build_object('result','not_applicable');
  v_scope_state jsonb := jsonb_build_object('result','not_applicable');
  v_agreement_state jsonb := jsonb_build_object('result','not_applicable');
  v_dataset_state jsonb := jsonb_build_object('result','not_applicable');
  v_authority_source text; v_subject_action text; v_reason text := 'ALLOW'; v_allowed boolean := false; v_decision jsonb;
BEGIN
  <<evaluation>>
  BEGIN
    IF p_request.request_id IS NULL OR p_request.requested_permission IS NULL
       OR btrim(p_request.requested_permission)='' OR p_request.action IS NULL
       OR btrim(p_request.action)='' OR p_request.subject_id IS NULL
       OR p_request.subject_type IS NULL OR p_request.subject_type NOT IN ('device','resource')
       OR p_request.purpose IS NULL OR btrim(p_request.purpose)='' THEN
      v_reason := 'INVALID_REQUEST'; EXIT evaluation;
    END IF;
    IF v_auth_user_id IS NULL THEN v_reason := 'UNAUTHENTICATED'; EXIT evaluation; END IF;

    SELECT p.id INTO v_profile_id FROM users.profiles p
    WHERE p.auth_user_id=v_auth_user_id AND p.is_active IS TRUE
      AND p.account_status='active' AND p.deleted_at IS NULL FOR SHARE;
    IF v_profile_id IS NULL THEN v_reason := 'PROFILE_INACTIVE_OR_MISSING'; EXIT evaluation; END IF;

    SELECT count(DISTINCT ecs.id),min(ecs.id),min(ecs.entity_id)
      INTO v_context_count,v_context_id,v_entity_id
    FROM core.entity_context_sessions ecs
    JOIN core.entities e ON e.id=ecs.entity_id AND e.is_active IS TRUE
    JOIN core.entity_members em ON em.entity_id=ecs.entity_id AND em.profile_id=v_profile_id
      AND em.is_active IS TRUE AND em.membership_status='active'
    WHERE ecs.user_id=v_profile_id AND ecs.session_status='active';
    IF v_context_count<>1 OR v_entity_id IS NULL THEN
      v_reason := CASE WHEN v_context_count=0 THEN 'ACTIVE_ENTITY_CONTEXT_MISSING' ELSE 'ACTIVE_ENTITY_CONTEXT_AMBIGUOUS' END;
      EXIT evaluation;
    END IF;
    SELECT count(*) INTO v_membership_count FROM core.entity_members em
    WHERE em.entity_id=v_entity_id AND em.profile_id=v_profile_id
      AND em.is_active IS TRUE AND em.membership_status='active';
    IF v_membership_count<>1 THEN v_reason := 'ACTIVE_MEMBERSHIP_MISSING_OR_AMBIGUOUS'; EXIT evaluation; END IF;
    PERFORM 1 FROM core.entity_context_sessions ecs JOIN core.entities e ON e.id=ecs.entity_id
      WHERE ecs.id=v_context_id AND ecs.session_status='active' AND e.is_active IS TRUE FOR SHARE OF ecs,e;
    PERFORM 1 FROM core.entity_members em WHERE em.entity_id=v_entity_id AND em.profile_id=v_profile_id
      AND em.is_active IS TRUE AND em.membership_status='active' FOR SHARE;

    SELECT coalesce(array_agg(DISTINCT ra.id),ARRAY[]::uuid[]),coalesce(array_agg(DISTINCT p.id),ARRAY[]::uuid[])
      INTO v_assignment_ids,v_permission_ids
    FROM agri_tech_lab.role_assignments ra
    JOIN core.user_roles ur ON ur.id=ra.role_id AND ur.is_active IS TRUE AND ur.type='agritech'
    JOIN core.role_permissions rp ON rp.role_id=ra.role_id AND rp.is_active IS TRUE
    JOIN core.permissions p ON p.id=rp.permission_id AND p.code=p_request.requested_permission
      AND p.module='agri_tech_lab' AND p.scope_type='module'
    WHERE ra.entity_id=v_entity_id AND ra.recipient_profile_id=v_profile_id AND ra.status='active'
      AND ra.accepted_at IS NOT NULL AND ra.accepted_terms_hash=ra.offered_terms_hash
      AND ra.effective_from<=v_now AND (ra.expires_at IS NULL OR ra.expires_at>v_now)
      AND ra.revoked_at IS NULL AND ra.suspended_at IS NULL;
    IF cardinality(v_assignment_ids)=0 OR cardinality(v_permission_ids)=0 THEN
      v_reason := 'AGRITECH_PERMISSION_OR_ASSIGNMENT_MISSING'; EXIT evaluation;
    END IF;
    PERFORM 1 FROM agri_tech_lab.role_assignments ra WHERE ra.id=ANY(v_assignment_ids) FOR SHARE;
    PERFORM 1 FROM core.role_permissions rp JOIN core.permissions p ON p.id=rp.permission_id
      WHERE rp.permission_id=ANY(v_permission_ids) AND rp.is_active IS TRUE
        AND p.code=p_request.requested_permission AND p.module='agri_tech_lab'
        AND p.scope_type='module' FOR SHARE OF rp,p;
    PERFORM 1 FROM core.user_roles ur WHERE ur.id IN
      (SELECT ra.role_id FROM agri_tech_lab.role_assignments ra WHERE ra.id=ANY(v_assignment_ids))
      AND ur.is_active IS TRUE AND ur.type='agritech' FOR SHARE;

    IF p_request.action IN ('export','command') THEN
      v_reason := CASE WHEN p_request.action='export' THEN 'EXPORT_DISABLED_BY_POLICY' ELSE 'COMMAND_ACTION_NOT_ENABLED' END;
      EXIT evaluation;
    END IF;

    IF p_request.subject_type='device' THEN
      SELECT d.owner_entity_id,d.lifecycle_status||':'||d.security_status INTO v_subject_owner_entity_id,v_subject_status
      FROM agri_tech_lab.device_registry d WHERE d.id=p_request.subject_id FOR SHARE;
      IF NOT FOUND OR v_subject_status<>'active:provisioned' THEN v_reason:='DEVICE_MISSING_OR_NOT_OPERATIONAL'; EXIT evaluation; END IF;
    ELSE
      SELECT r.owner_entity_id,r.lifecycle_status INTO v_subject_owner_entity_id,v_subject_status
      FROM agri_tech_lab.resource_registry r WHERE r.id=p_request.subject_id FOR SHARE;
      IF NOT FOUND OR v_subject_status<>'active' OR v_subject_owner_entity_id IS NULL THEN
        v_reason:='RESOURCE_MISSING_OR_NOT_ACTIVE'; EXIT evaluation;
      END IF;
    END IF;

    IF p_request.installation_episode_id IS NOT NULL OR p_request.operational_location_id IS NOT NULL THEN
      IF p_request.installation_episode_id IS NULL OR p_request.operational_location_id IS NULL OR p_request.subject_type<>'device' THEN
        v_reason:='INSTALLATION_LOCATION_CONTEXT_INCOMPLETE';
        v_location_state:=jsonb_build_object('result','invalid','installation_episode_id',p_request.installation_episode_id,'operational_location_id',p_request.operational_location_id);
        EXIT evaluation;
      END IF;
      PERFORM 1 FROM agri_tech_lab.installation_episodes ie
      JOIN agri_tech_lab.operational_locations ol ON ol.id=ie.operational_location_id
      WHERE ie.id=p_request.installation_episode_id AND ie.device_id=p_request.subject_id
        AND ie.operational_location_id=p_request.operational_location_id AND ie.lifecycle_status='operational'
        AND ie.started_at IS NOT NULL AND ie.started_at<=v_now AND ie.ended_at IS NULL AND ol.lifecycle_status='active'
        FOR SHARE OF ie,ol;
      IF NOT FOUND THEN
        v_reason:='INSTALLATION_OR_LOCATION_INVALID';
        v_location_state:=jsonb_build_object('result','invalid','installation_episode_id',p_request.installation_episode_id,'operational_location_id',p_request.operational_location_id);
        EXIT evaluation;
      END IF;
      v_location_state:=jsonb_build_object('result','valid','installation_episode_id',p_request.installation_episode_id,'operational_location_id',p_request.operational_location_id);
    END IF;

    v_subject_action:=CASE WHEN p_request.dataset_id IS NOT NULL THEN 'view' ELSE p_request.action END;
    SELECT count(*),min(aa.id) INTO v_direct_count,v_direct_id
    FROM agri_tech_lab.authority_assignments aa
    JOIN agri_tech_lab.authority_assignment_scopes aas ON aas.authority_assignment_id=aa.id
    WHERE aa.authority_entity_id=v_entity_id AND aa.recipient_profile_id=v_profile_id
      AND aa.authority_role='direct_authority' AND aa.lifecycle_status='active'
      AND aa.accepted_at IS NOT NULL AND aa.accepted_terms_hash=aa.offered_terms_hash
      AND aa.valid_from<=v_now AND (aa.valid_until IS NULL OR aa.valid_until>v_now)
      AND aa.revoked_at IS NULL AND aa.suspended_at IS NULL AND aas.action=v_subject_action
      AND ((p_request.subject_type='device' AND aa.device_id=p_request.subject_id AND aa.resource_id IS NULL)
        OR (p_request.subject_type='resource' AND aa.resource_id=p_request.subject_id AND aa.device_id IS NULL));
    IF v_direct_count=1 THEN
      PERFORM 1 FROM agri_tech_lab.authority_assignments aa
      WHERE aa.id=v_direct_id AND agri_tech_lab.direct_authority_prerequisites_valid(aa.id) FOR SHARE;
      IF FOUND THEN
        v_authority_source:='direct_authority';
        v_scope_state:=jsonb_build_object('result','exact_subject_action_match','authority_assignment_id',v_direct_id,'subject_type',p_request.subject_type,'subject_id',p_request.subject_id,'action',p_request.action,'subject_authority_action',v_subject_action);
      ELSE v_direct_count:=0; END IF;
    ELSIF v_direct_count>1 THEN v_reason:='DIRECT_AUTHORITY_AMBIGUOUS'; EXIT evaluation;
    END IF;

    IF v_direct_count=0 THEN
      SELECT count(DISTINCT v.id),min(v.id),min(v.agreement_id),min(v.terms_hash)
        INTO v_agreement_count,v_version_id,v_agreement_id,v_terms_hash
      FROM agri_tech_lab.sharing_agreement_versions v
      JOIN agri_tech_lab.sharing_agreements a ON a.id=v.agreement_id
      JOIN agri_tech_lab.sharing_agreement_version_scopes s ON s.version_id=v.id
      WHERE a.granting_entity_id=v_subject_owner_entity_id AND a.receiving_entity_id=v_entity_id
        AND a.agreement_status='active' AND a.revoked_at IS NULL AND a.valid_from<=v_now
        AND (a.valid_until IS NULL OR a.valid_until>v_now)
        AND v.status='active' AND v.revoked_at IS NULL AND v.superseded_at IS NULL
        AND v.valid_from<=v_now AND (v.valid_until IS NULL OR v.valid_until>v_now)
        AND s.action=v_subject_action
        AND ((p_request.subject_type='device' AND s.device_id=p_request.subject_id AND s.resource_id IS NULL)
          OR (p_request.subject_type='resource' AND s.resource_id=p_request.subject_id AND s.device_id IS NULL))
        AND (SELECT count(DISTINCT x.represented_entity_id)
          FROM agri_tech_lab.sharing_agreement_acceptances x
          JOIN core.entities e ON e.id=x.represented_entity_id
          JOIN users.profiles sp ON sp.id=x.signatory_profile_id
          JOIN core.entity_members sm ON sm.entity_id=x.represented_entity_id AND sm.profile_id=x.signatory_profile_id
          WHERE x.version_id=v.id AND x.agreement_id=v.agreement_id AND x.terms_hash=v.terms_hash
            AND x.represented_entity_id IN(a.granting_entity_id,a.receiving_entity_id)
            AND e.owner_id=x.signatory_profile_id AND e.is_active IS TRUE
            AND sp.is_active IS TRUE AND sp.account_status='active' AND sp.deleted_at IS NULL AND sp.auth_user_id IS NOT NULL
            AND sm.is_active IS TRUE AND sm.membership_status='active')=2;
      IF v_agreement_count=1 THEN
        PERFORM 1 FROM agri_tech_lab.sharing_agreement_versions v
        JOIN agri_tech_lab.sharing_agreements a ON a.id=v.agreement_id
        WHERE v.id=v_version_id AND a.id=v_agreement_id FOR SHARE OF v,a;
        PERFORM 1 FROM agri_tech_lab.sharing_agreement_acceptances x
          WHERE x.version_id=v_version_id AND x.terms_hash=v_terms_hash FOR SHARE;
        v_authority_source:='sharing_agreement';
        v_scope_state:=jsonb_build_object('result','exact_subject_action_match','subject_type',p_request.subject_type,'subject_id',p_request.subject_id,'action',p_request.action,'subject_authority_action',v_subject_action);
        v_agreement_state:=jsonb_build_object('result','active_exact_version_both_parties_accepted','agreement_id',v_agreement_id,'version_id',v_version_id,'terms_hash',v_terms_hash);
      ELSIF v_agreement_count>1 THEN v_reason:='AGREEMENT_EVIDENCE_AMBIGUOUS'; EXIT evaluation;
      END IF;
    END IF;
    IF v_authority_source IS NULL THEN v_reason:='EXACT_SUBJECT_AUTHORITY_MISSING'; EXIT evaluation; END IF;

    IF p_request.dataset_id IS NOT NULL THEN
      IF p_request.requested_range IS NOT NULL THEN v_reason:='DATA_RANGE_SCOPE_UNSUPPORTED'; EXIT evaluation; END IF;
      IF p_request.action NOT IN ('view_metadata','view_data','analyze') THEN v_reason:='DATA_ACTION_UNSUPPORTED'; EXIT evaluation; END IF;
      SELECT d.classification_key,d.rights_status,d.rights_holder_entity_id,d.lifecycle_status
        INTO v_classification,v_rights_status,v_rights_holder_entity_id,v_dataset_lifecycle
      FROM agri_tech_lab.dataset_registry d WHERE d.id=p_request.dataset_id
        AND ((p_request.subject_type='device' AND d.originating_device_id=p_request.subject_id)
          OR (p_request.subject_type='resource' AND d.originating_resource_id=p_request.subject_id)) FOR SHARE;
      IF NOT FOUND OR v_classification IS NULL OR v_dataset_lifecycle NOT IN ('registered','active') THEN
        v_reason:='DATASET_MISSING_UNCLASSIFIED_OR_MISMATCHED'; EXIT evaluation;
      END IF;
      IF v_rights_status<>'verified' OR v_rights_holder_entity_id IS NULL THEN v_reason:='DATASET_RIGHTS_UNVERIFIED'; EXIT evaluation; END IF;
      IF NOT EXISTS(SELECT 1 FROM agri_tech_lab.dataset_classification_catalog c
        WHERE c.classification_key=v_classification AND p_request.action=ANY(c.default_access_actions)) THEN
        v_reason:='DATASET_CLASSIFICATION_ACTION_NOT_ALLOWED'; EXIT evaluation;
      END IF;
      SELECT sl.id INTO v_stewardship_id FROM agri_tech_lab.data_stewardship_links sl
      WHERE sl.dataset_id=p_request.dataset_id AND (sl.participant_entity_id=v_entity_id OR sl.participant_profile_id=v_profile_id)
        AND sl.relationship_role IN('controller_or_steward','data_viewer','authorized_recipient')
        AND sl.lifecycle_status='active' AND sl.revoked_at IS NULL AND sl.valid_from<=v_now
        AND (sl.valid_until IS NULL OR sl.valid_until>v_now) FOR SHARE;
      IF v_stewardship_id IS NULL THEN v_reason:='DATASET_STEWARDSHIP_MISSING_OR_EXPIRED'; EXIT evaluation; END IF;
      PERFORM 1 FROM agri_tech_lab.dataset_retention_controls rc WHERE rc.dataset_id=p_request.dataset_id
        AND (rc.deletion_eligibility IN('hold','eligible')
          OR (rc.legal_or_operational_hold_reference IS NOT NULL AND btrim(rc.legal_or_operational_hold_reference)<>'')
          OR (rc.retention_review_at IS NOT NULL AND rc.retention_review_at<=v_now)
          OR (rc.retention_duration IS NOT NULL AND rc.retention_started_at IS NOT NULL AND rc.retention_started_at+rc.retention_duration<=v_now));
      IF FOUND THEN
        v_reason:='DATASET_RETENTION_OR_HOLD_RESTRICTION';
        v_retention_state:=jsonb_build_object('result','restricted','dataset_id',p_request.dataset_id); EXIT evaluation;
      END IF;
      v_retention_state:=jsonb_build_object('result','current_or_no_restriction','dataset_id',p_request.dataset_id);

      SELECT count(*),min(g.id) INTO v_dataset_grant_count,v_dataset_grant_id
      FROM agri_tech_lab.dataset_access_grants g
      WHERE g.dataset_id=p_request.dataset_id AND g.action=p_request.action AND g.purpose=p_request.purpose
        AND g.enabled IS TRUE AND g.lifecycle_status='active' AND g.revoked_at IS NULL
        AND g.valid_from<=v_now AND (g.valid_until IS NULL OR g.valid_until>v_now)
        AND g.granting_entity_id=v_rights_holder_entity_id
        AND (g.recipient_entity_id IS NULL OR g.recipient_entity_id=v_entity_id) AND (g.recipient_profile_id IS NULL OR g.recipient_profile_id=v_profile_id) AND num_nonnulls(g.recipient_entity_id,g.recipient_profile_id)>0 AND g.grant_basis IN ('direct_authority','sharing_agreement')
        AND EXISTS(SELECT 1 FROM agri_tech_lab.role_assignments gra
          JOIN core.user_roles gur ON gur.id=gra.role_id AND gur.is_active IS TRUE AND gur.type='agritech'
          JOIN core.role_permissions grp ON grp.role_id=gra.role_id AND grp.is_active IS TRUE
          JOIN core.permissions gp ON gp.id=grp.permission_id AND gp.code='agritech.data.stewardship.manage'
            AND gp.module='agri_tech_lab' AND gp.scope_type='module'
          WHERE gra.id=g.grantor_role_assignment_id AND gra.entity_id=g.granting_entity_id
            AND gra.recipient_profile_id=g.grantor_profile_id AND gra.status='active'
            AND gra.accepted_at IS NOT NULL AND gra.accepted_terms_hash=gra.offered_terms_hash
            AND gra.effective_from<=v_now AND (gra.expires_at IS NULL OR gra.expires_at>v_now)
            AND gra.revoked_at IS NULL AND gra.suspended_at IS NULL)
        AND (g.grant_basis<>'sharing_agreement' OR EXISTS(
          SELECT 1 FROM agri_tech_lab.sharing_agreement_versions gv
          JOIN agri_tech_lab.sharing_agreements ga ON ga.id=gv.agreement_id
          JOIN agri_tech_lab.dataset_agreement_version_scopes gs ON gs.version_id=gv.id
          WHERE gv.id=g.agreement_version_id AND gv.status='active' AND gv.revoked_at IS NULL AND gv.superseded_at IS NULL
            AND gv.valid_from<=v_now AND (gv.valid_until IS NULL OR gv.valid_until>v_now)
            AND ga.agreement_status='active' AND ga.revoked_at IS NULL
            AND ga.granting_entity_id=g.granting_entity_id AND ga.receiving_entity_id=v_entity_id
            AND ga.valid_from<=v_now AND (ga.valid_until IS NULL OR ga.valid_until>v_now)
            AND gs.dataset_id=p_request.dataset_id AND gs.action=p_request.action
            AND (SELECT count(DISTINCT ax.represented_entity_id)
              FROM agri_tech_lab.sharing_agreement_acceptances ax
              JOIN core.entities ae ON ae.id=ax.represented_entity_id
              JOIN users.profiles ap ON ap.id=ax.signatory_profile_id
              JOIN core.entity_members am ON am.entity_id=ax.represented_entity_id AND am.profile_id=ax.signatory_profile_id
              WHERE ax.version_id=gv.id AND ax.terms_hash=gv.terms_hash
                AND ax.represented_entity_id IN(ga.granting_entity_id,ga.receiving_entity_id)
                AND ae.owner_id=ax.signatory_profile_id AND ae.is_active IS TRUE
                AND ap.is_active IS TRUE AND ap.account_status='active' AND ap.deleted_at IS NULL AND ap.auth_user_id IS NOT NULL
                AND am.is_active IS TRUE AND am.membership_status='active')=2));
      IF v_dataset_grant_count<>1 THEN
        v_reason:=CASE WHEN v_dataset_grant_count=0 THEN 'DATASET_GRANT_MISSING_OR_INVALID' ELSE 'DATASET_GRANT_AMBIGUOUS' END;
        EXIT evaluation;
      END IF;
      PERFORM 1 FROM agri_tech_lab.dataset_access_grants g WHERE g.id=v_dataset_grant_id FOR SHARE;
      v_dataset_state:=jsonb_build_object('result','classification_rights_stewardship_exact_grant_valid','dataset_id',p_request.dataset_id,
        'classification',v_classification,'rights_status',v_rights_status,'rights_holder_entity_id',v_rights_holder_entity_id,
        'stewardship_link_id',v_stewardship_id,'dataset_access_grant_id',v_dataset_grant_id,'action',p_request.action);
    END IF;
    v_allowed:=true; v_reason:='ALLOW';
  END evaluation;

  v_decision:=jsonb_build_object('decision',CASE WHEN v_allowed THEN 'allow' ELSE 'deny' END,'allow',v_allowed,'reason_code',v_reason,
    'actor_auth_user_id',v_auth_user_id,'actor_profile_id',v_profile_id,'entity_id',v_entity_id,'context_id',v_context_id,
    'subject',jsonb_build_object('type',p_request.subject_type,'id',p_request.subject_id),
    'action',p_request.action,'requested_permission',p_request.requested_permission,
    'assignment_references',to_jsonb(v_assignment_ids),'permission_mapping_references',to_jsonb(v_permission_ids),
    'authority_source',v_authority_source,'direct_authority_assignment_id',v_direct_id,'agreement',v_agreement_state,
    'scope_result',v_scope_state,'dataset',v_dataset_state,'retention_result',v_retention_state,'location_result',v_location_state,
    'requested_range',CASE WHEN p_request.requested_range IS NULL THEN NULL ELSE to_jsonb(p_request.requested_range::text) END,
    'purpose',p_request.purpose,'request_id',p_request.request_id,'policy_version','A2.7-v1','evaluated_at',v_now);
  RETURN v_decision;
EXCEPTION WHEN OTHERS THEN
  RETURN jsonb_build_object('decision','deny','allow',false,'reason_code','EVALUATION_ERROR',
    'actor_auth_user_id',v_auth_user_id,'actor_profile_id',v_profile_id,'entity_id',v_entity_id,
    'subject',jsonb_build_object('type',p_request.subject_type,'id',p_request.subject_id),
    'action',p_request.action,'requested_permission',p_request.requested_permission,
    'request_id',p_request.request_id,'policy_version','A2.7-v1','evaluated_at',clock_timestamp());
END;
$function$
```

### `agri_tech_lab.expire_sharing_agreement_version(uuid,text)`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres,authenticated=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.expire_sharing_agreement_version(p_version_id uuid, p_request_reference text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v agri_tech_lab.sharing_agreement_versions%ROWTYPE;
  a agri_tech_lab.sharing_agreements%ROWTYPE;
  v_actor uuid;
  v_entity uuid;
  v_now timestamptz := clock_timestamp();
BEGIN
  SELECT * INTO v FROM agri_tech_lab.sharing_agreement_versions WHERE id=p_version_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Version not found' USING ERRCODE='23503'; END IF;
  IF v.status NOT IN ('pending_acceptance','active','suspended') OR v.valid_until IS NULL OR v.valid_until>v_now THEN
    RAISE EXCEPTION 'Only a due, nonterminal version can be marked expired' USING ERRCODE='23514';
  END IF;
  SELECT * INTO a FROM agri_tech_lab.sharing_agreements WHERE id=v.agreement_id FOR SHARE;
  IF core.current_profile_id()=(SELECT owner_id FROM core.entities WHERE id=a.granting_entity_id) THEN
    PERFORM agri_tech_lab.assert_sharing_signatory(a.granting_entity_id);
    v_entity:=a.granting_entity_id;
  ELSIF core.current_profile_id()=(SELECT owner_id FROM core.entities WHERE id=a.receiving_entity_id) THEN
    PERFORM agri_tech_lab.assert_sharing_signatory(a.receiving_entity_id);
    v_entity:=a.receiving_entity_id;
  ELSE
    RAISE EXCEPTION 'Only a current canonical Entity owner may record expiry' USING ERRCODE='42501';
  END IF;
  v_actor:=core.current_profile_id();
  IF p_request_reference IS NULL OR btrim(p_request_reference)='' THEN RAISE EXCEPTION 'Request reference required' USING ERRCODE='23514'; END IF;
  UPDATE agri_tech_lab.sharing_agreement_versions
  SET status='expired',expired_at=v_now,expiry_evidence=jsonb_build_object('valid_until',v.valid_until,'checked_at',v_now),row_version=row_version+1
  WHERE id=p_version_id;
  INSERT INTO agri_tech_lab.sharing_agreement_events
    (agreement_id,version_id,actor_profile_id,represented_entity_id,event_type,previous_state,new_state,terms_hash,authority_evidence,request_reference)
  VALUES (v.agreement_id,p_version_id,v_actor,v_entity,'expired',v.status,'expired',v.terms_hash,
    jsonb_build_object('validity_checked_at',v_now),p_request_reference);
END
$function$
```

### `agri_tech_lab.guard_authority_assignment_scope()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.guard_authority_assignment_scope()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_assignment agri_tech_lab.authority_assignments%ROWTYPE;
  v_actor_profile_id uuid;
BEGIN
  IF TG_OP = 'UPDATE' OR TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Direct authority action scopes are immutable; replace the assignment instead'
      USING ERRCODE = '42501';
  END IF;

  SELECT p.id INTO v_actor_profile_id
  FROM users.profiles p
  WHERE p.auth_user_id = auth.uid()
    AND p.is_active IS TRUE
    AND p.account_status = 'active'
    AND p.deleted_at IS NULL;
  IF v_actor_profile_id IS NULL THEN
    RAISE EXCEPTION 'Authenticated active grantor profile is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT aa.* INTO v_assignment
  FROM agri_tech_lab.authority_assignments aa
  WHERE aa.id = NEW.authority_assignment_id
  FOR UPDATE;

  IF NOT FOUND
     OR v_assignment.authority_role <> 'direct_authority'
     OR v_assignment.lifecycle_status <> 'pending_acceptance'
     OR v_assignment.granted_by_profile_id <> v_actor_profile_id
     OR NOT (v_assignment.offered_terms->'actions' ? NEW.action)
     OR NOT agri_tech_lab.direct_authority_action_compatible(
       v_assignment.device_id, v_assignment.resource_id, NEW.action
     ) THEN
    RAISE EXCEPTION 'Scope must be an explicitly offered, compatible action on a pending direct-authority assignment'
      USING ERRCODE = '42501';
  END IF;

  NEW.scope_channel := CASE
    WHEN NEW.action = 'physical_access' THEN 'physical'
    WHEN NEW.action = 'command' THEN 'device_command'
    WHEN NEW.action = 'export' THEN 'data'
    ELSE 'operational'
  END;
  RETURN NEW;
END;
$function$
```

### `agri_tech_lab.guard_dataset_access_grant()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.guard_dataset_access_grant()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE d agri_tech_lab.dataset_registry%ROWTYPE; r agri_tech_lab.role_assignments%ROWTYPE; v agri_tech_lab.sharing_agreement_versions%ROWTYPE; a agri_tech_lab.sharing_agreements%ROWTYPE;
BEGIN
 IF TG_OP='UPDATE' THEN
 IF NEW.id IS DISTINCT FROM OLD.id OR NEW.dataset_id IS DISTINCT FROM OLD.dataset_id OR NEW.recipient_entity_id IS DISTINCT FROM OLD.recipient_entity_id OR NEW.recipient_profile_id IS DISTINCT FROM OLD.recipient_profile_id OR NEW.granting_entity_id IS DISTINCT FROM OLD.granting_entity_id OR NEW.grantor_profile_id IS DISTINCT FROM OLD.grantor_profile_id OR NEW.grantor_role_assignment_id IS DISTINCT FROM OLD.grantor_role_assignment_id OR NEW.action IS DISTINCT FROM OLD.action OR NEW.purpose IS DISTINCT FROM OLD.purpose OR NEW.grant_basis IS DISTINCT FROM OLD.grant_basis OR NEW.agreement_version_id IS DISTINCT FROM OLD.agreement_version_id OR NEW.authority_reference IS DISTINCT FROM OLD.authority_reference OR NEW.authority_evidence IS DISTINCT FROM OLD.authority_evidence OR NEW.valid_from IS DISTINCT FROM OLD.valid_from OR NEW.valid_until IS DISTINCT FROM OLD.valid_until OR NEW.enabled IS DISTINCT FROM OLD.enabled OR OLD.lifecycle_status NOT IN('active','pending','suspended') OR NEW.lifecycle_status NOT IN('suspended','revoked','expired') OR (NEW.lifecycle_status='revoked' AND (NEW.revoked_at IS NULL OR NEW.revoked_by_profile_id IS NULL OR NEW.revocation_evidence='{}'::jsonb)) THEN RAISE EXCEPTION 'Grant terms are immutable; revoke/suspend with evidence' USING ERRCODE='42501'; END IF; RETURN NEW; END IF;
 SELECT * INTO d FROM agri_tech_lab.dataset_registry WHERE id=NEW.dataset_id FOR SHARE;
 IF NOT FOUND OR d.classification_key IS NULL OR d.lifecycle_status NOT IN('registered','active') THEN RAISE EXCEPTION 'Unclassified or inactive dataset: fail closed' USING ERRCODE='42501'; END IF;
 IF NEW.action='export' THEN IF NEW.enabled OR NEW.lifecycle_status<>'disabled' THEN RAISE EXCEPTION 'Export is disabled in this stage' USING ERRCODE='42501'; END IF; ELSIF NOT NEW.enabled OR NEW.lifecycle_status='disabled' THEN RAISE EXCEPTION 'Only export may be disabled' USING ERRCODE='23514'; END IF;
 IF NEW.valid_from>clock_timestamp() OR (NEW.valid_until IS NOT NULL AND NEW.valid_until<=clock_timestamp()) THEN RAISE EXCEPTION 'Grant is outside its current validity window' USING ERRCODE='42501'; END IF;
 SELECT * INTO r FROM agri_tech_lab.role_assignments WHERE id=NEW.grantor_role_assignment_id FOR SHARE;
 IF NOT FOUND OR r.entity_id IS DISTINCT FROM NEW.granting_entity_id OR r.recipient_profile_id IS DISTINCT FROM NEW.grantor_profile_id OR r.status<>'active' OR r.accepted_at IS NULL OR r.effective_from>clock_timestamp() OR (r.expires_at IS NOT NULL AND r.expires_at<=clock_timestamp()) OR r.revoked_at IS NOT NULL OR r.suspended_at IS NOT NULL THEN RAISE EXCEPTION 'Grantor must have a current accepted Agritech Entity assignment' USING ERRCODE='42501'; END IF;
 IF NEW.grant_basis='sharing_agreement' THEN
 SELECT * INTO v FROM agri_tech_lab.sharing_agreement_versions WHERE id=NEW.agreement_version_id FOR SHARE;
 IF NOT FOUND OR v.status<>'active' OR v.valid_from>clock_timestamp() OR (v.valid_until IS NOT NULL AND v.valid_until<=clock_timestamp()) OR v.revoked_at IS NOT NULL OR v.superseded_at IS NOT NULL THEN RAISE EXCEPTION 'Exact agreement version is not active' USING ERRCODE='42501'; END IF;
 SELECT * INTO a FROM agri_tech_lab.sharing_agreements WHERE id=v.agreement_id FOR SHARE;
 IF a.agreement_status<>'active' OR a.revoked_at IS NOT NULL OR a.valid_from>clock_timestamp() OR (a.valid_until IS NOT NULL AND a.valid_until<=clock_timestamp()) OR a.granting_entity_id IS DISTINCT FROM NEW.granting_entity_id OR a.receiving_entity_id IS DISTINCT FROM NEW.recipient_entity_id THEN RAISE EXCEPTION 'Agreement parties or expiry do not match grant' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM agri_tech_lab.dataset_agreement_version_scopes s WHERE s.version_id=v.id AND s.dataset_id=NEW.dataset_id AND s.action=NEW.action) OR (SELECT count(*) FROM agri_tech_lab.sharing_agreement_acceptances x WHERE x.version_id=v.id AND x.terms_hash=v.terms_hash AND x.represented_entity_id IN(a.granting_entity_id,a.receiving_entity_id))<>2 THEN RAISE EXCEPTION 'Exact version must accept and scope this dataset/action' USING ERRCODE='42501'; END IF;
 END IF; RETURN NEW; END;$function$
```

### `agri_tech_lab.guard_dataset_access_grant_agreement_integrity()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.guard_dataset_access_grant_agreement_integrity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_dataset agri_tech_lab.dataset_registry%ROWTYPE;
  v_version agri_tech_lab.sharing_agreement_versions%ROWTYPE;
  v_agreement agri_tech_lab.sharing_agreements%ROWTYPE;
  v_acceptance_count integer;
BEGIN
  IF TG_OP = 'UPDATE' THEN
    RETURN NEW;
  END IF;
  SELECT * INTO v_dataset FROM agri_tech_lab.dataset_registry d WHERE d.id = NEW.dataset_id FOR SHARE;
  IF NOT FOUND OR v_dataset.classification_key IS NULL OR v_dataset.rights_status = 'unknown' THEN
    RAISE EXCEPTION 'Unknown ownership or unclassified dataset: access grants fail closed' USING ERRCODE = '42501';
  END IF;
  IF NEW.grant_basis <> 'sharing_agreement' THEN
    RETURN NEW;
  END IF;

  SELECT * INTO v_version FROM agri_tech_lab.sharing_agreement_versions v WHERE v.id = NEW.agreement_version_id FOR SHARE;
  IF NOT FOUND OR v_version.status <> 'active'
     OR v_version.valid_from > clock_timestamp()
     OR (v_version.valid_until IS NOT NULL AND v_version.valid_until <= clock_timestamp())
     OR v_version.revoked_at IS NOT NULL OR v_version.superseded_at IS NOT NULL THEN
    RAISE EXCEPTION 'The exact agreement version must be currently active and within its validity window' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO v_agreement FROM agri_tech_lab.sharing_agreements a WHERE a.id = v_version.agreement_id FOR SHARE;
  IF NOT FOUND OR v_agreement.agreement_status <> 'active'
     OR v_agreement.revoked_at IS NOT NULL
     OR v_agreement.valid_from > clock_timestamp()
     OR (v_agreement.valid_until IS NOT NULL AND v_agreement.valid_until <= clock_timestamp())
     OR v_agreement.granting_entity_id IS DISTINCT FROM NEW.granting_entity_id
     OR v_agreement.receiving_entity_id IS DISTINCT FROM NEW.recipient_entity_id THEN
    RAISE EXCEPTION 'Agreement parties, status, or validity do not match this dataset grant' USING ERRCODE = '42501';
  END IF;
  SELECT count(*) INTO v_acceptance_count
  FROM agri_tech_lab.sharing_agreement_acceptances x
  JOIN core.entities e ON e.id = x.represented_entity_id
  JOIN users.profiles p ON p.id = x.signatory_profile_id
  JOIN core.entity_members m ON m.entity_id = x.represented_entity_id AND m.profile_id = x.signatory_profile_id
  WHERE x.version_id = v_version.id
    AND x.agreement_id = v_version.agreement_id
    AND x.terms_hash = v_version.terms_hash
    AND x.represented_entity_id IN (v_agreement.granting_entity_id, v_agreement.receiving_entity_id)
    AND e.owner_id = x.signatory_profile_id AND e.is_active IS TRUE
    AND p.is_active IS TRUE AND p.account_status = 'active' AND p.deleted_at IS NULL
    AND m.is_active IS TRUE AND m.membership_status = 'active';
  IF v_acceptance_count <> 2 THEN
    RAISE EXCEPTION 'Both current entity owners must accept the exact version terms before a dataset grant' USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM agri_tech_lab.dataset_agreement_version_scopes s
    WHERE s.version_id = v_version.id AND s.dataset_id = NEW.dataset_id AND s.action = NEW.action
  ) THEN
    RAISE EXCEPTION 'The exact agreement version must explicitly scope this dataset and action' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$function$
```

### `agri_tech_lab.guard_dataset_agreement_scope_insert()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.guard_dataset_agreement_scope_insert()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v agri_tech_lab.sharing_agreement_versions%ROWTYPE; BEGIN
 SELECT * INTO v FROM agri_tech_lab.sharing_agreement_versions WHERE id=NEW.version_id FOR SHARE;
 IF NOT FOUND OR v.status<>'pending_acceptance' OR EXISTS(SELECT 1 FROM agri_tech_lab.sharing_agreement_acceptances WHERE version_id=NEW.version_id) THEN RAISE EXCEPTION 'Scope requires a pending, not-yet-accepted exact version' USING ERRCODE='42501'; END IF;
 IF jsonb_typeof(v.terms_snapshot->'scopes') IS DISTINCT FROM 'array' OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v.terms_snapshot->'scopes') x(scope) WHERE x.scope->>'target_type'='dataset' AND x.scope->>'target_id'=NEW.dataset_id::text AND x.scope->>'action'=NEW.action) THEN RAISE EXCEPTION 'Dataset/action must exactly match immutable version terms' USING ERRCODE='23514'; END IF; RETURN NEW; END;$function$
```

### `agri_tech_lab.guard_dataset_classification_catalog()`

- Owner: `postgres`
- SECURITY DEFINER: `false`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.guard_dataset_classification_catalog()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Classification catalogue rows cannot be deleted; the four-level catalogue is fixed' USING ERRCODE = '55000';
  ELSIF TG_OP = 'INSERT' THEN
    RAISE EXCEPTION 'Classification levels are fixed; additional catalogue rows are not permitted' USING ERRCODE = '55000';
  END IF;
  IF NEW.classification_key IS DISTINCT FROM OLD.classification_key
     OR NEW.rank IS DISTINCT FROM OLD.rank
     OR NEW.meaning IS DISTINCT FROM OLD.meaning
     OR NEW.created_at IS DISTINCT FROM OLD.created_at
     OR NEW.default_export_enabled IS DISTINCT FROM FALSE
     OR NOT (NEW.default_access_actions <@ OLD.default_access_actions)
     OR NEW.default_access_actions IS NOT DISTINCT FROM OLD.default_access_actions THEN
    RAISE EXCEPTION 'Catalogue identity and meaning are fixed; only a strict reduction of default actions is permitted, never export enablement'
      USING ERRCODE = '42501';
  END IF;
  IF core.current_profile_id() IS NULL THEN
    RAISE EXCEPTION 'Catalogue changes require an authenticated governance actor' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$function$
```

### `agri_tech_lab.guard_dataset_classification_change()`

- Owner: `postgres`
- SECURITY DEFINER: `false`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.guard_dataset_classification_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
  v_old_rank smallint;
  v_new_rank smallint;
BEGIN
  IF TG_OP = 'UPDATE' AND NEW.classification_key IS DISTINCT FROM OLD.classification_key THEN
    IF core.current_profile_id() IS NULL THEN
      RAISE EXCEPTION 'Classification changes require an authenticated governance actor' USING ERRCODE = '42501';
    END IF;
    IF OLD.classification_key IS NULL THEN
      IF NEW.classification_key IS NULL THEN
        RAISE EXCEPTION 'No classification change supplied' USING ERRCODE = '23514';
      END IF;
    ELSE
      SELECT c.rank INTO v_old_rank
      FROM agri_tech_lab.dataset_classification_catalog c
      WHERE c.classification_key = OLD.classification_key;
      SELECT c.rank INTO v_new_rank
      FROM agri_tech_lab.dataset_classification_catalog c
      WHERE c.classification_key = NEW.classification_key;
      IF v_new_rank IS NULL OR v_old_rank IS NULL OR v_new_rank <= v_old_rank THEN
        RAISE EXCEPTION 'Classification may only be raised; lowering or clearing requires a governance process not enabled in this stage'
          USING ERRCODE = '42501';
      END IF;
    END IF;
  END IF;
  NEW.updated_at := clock_timestamp();
  RETURN NEW;
END;
$function$
```

### `agri_tech_lab.guard_dataset_deletion_request()`

- Owner: `postgres`
- SECURITY DEFINER: `false`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.guard_dataset_deletion_request()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$ BEGIN
 IF TG_OP='UPDATE' AND (NEW.id IS DISTINCT FROM OLD.id OR NEW.dataset_id IS DISTINCT FROM OLD.dataset_id OR NEW.requested_by_entity_id IS DISTINCT FROM OLD.requested_by_entity_id OR NEW.requested_by_profile_id IS DISTINCT FROM OLD.requested_by_profile_id OR NEW.request_reference IS DISTINCT FROM OLD.request_reference OR NEW.request_reason IS DISTINCT FROM OLD.request_reason OR NEW.requested_at IS DISTINCT FROM OLD.requested_at) THEN RAISE EXCEPTION 'Deletion request identity is immutable' USING ERRCODE='42501'; END IF;
 IF NEW.request_status='fulfilled' THEN RAISE EXCEPTION 'Deletion execution is outside this stage' USING ERRCODE='42501'; END IF; NEW.updated_at:=clock_timestamp(); RETURN NEW; END;$function$
```

### `agri_tech_lab.guard_dataset_deletion_request_lifecycle()`

- Owner: `postgres`
- SECURITY DEFINER: `false`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.guard_dataset_deletion_request_lifecycle()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
  v_actor_profile_id uuid := core.current_profile_id();
  v_retention agri_tech_lab.dataset_retention_controls%ROWTYPE;
  v_steward agri_tech_lab.data_stewardship_links%ROWTYPE;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.request_status <> 'requested' OR v_actor_profile_id IS NULL THEN
      RAISE EXCEPTION 'Deletion requests must begin requested and have an authenticated actor' USING ERRCODE = '42501';
    END IF;
    IF NEW.requested_by_profile_id IS NOT NULL AND NEW.requested_by_profile_id IS DISTINCT FROM v_actor_profile_id THEN
      RAISE EXCEPTION 'A profile may only submit a deletion request as itself' USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  END IF;

  IF v_actor_profile_id IS NULL
     OR NEW.id IS DISTINCT FROM OLD.id
     OR NEW.dataset_id IS DISTINCT FROM OLD.dataset_id
     OR NEW.requested_by_entity_id IS DISTINCT FROM OLD.requested_by_entity_id
     OR NEW.requested_by_profile_id IS DISTINCT FROM OLD.requested_by_profile_id
     OR NEW.responsible_stewardship_link_id IS DISTINCT FROM OLD.responsible_stewardship_link_id
     OR NEW.request_reference IS DISTINCT FROM OLD.request_reference
     OR NEW.request_reason IS DISTINCT FROM OLD.request_reason
     OR NEW.requested_at IS DISTINCT FROM OLD.requested_at
     OR NEW.request_status = OLD.request_status THEN
    RAISE EXCEPTION 'Deletion request identity is immutable and lifecycle updates require an authenticated state transition' USING ERRCODE = '42501';
  END IF;

  IF NOT (
    (OLD.request_status = 'requested' AND NEW.request_status IN ('under_review','cancelled'))
    OR (OLD.request_status = 'under_review' AND NEW.request_status IN ('approved','rejected','cancelled'))
  ) THEN
    RAISE EXCEPTION 'Illegal deletion-request transition: % -> %', OLD.request_status, NEW.request_status USING ERRCODE = '23514';
  END IF;
  IF NEW.request_status = 'cancelled' AND NEW.requested_by_profile_id IS DISTINCT FROM v_actor_profile_id THEN
    RAISE EXCEPTION 'Only the requesting profile may cancel its request' USING ERRCODE = '42501';
  END IF;
  IF NEW.request_status IN ('approved','rejected') THEN
    IF NEW.reviewed_by_profile_id IS DISTINCT FROM v_actor_profile_id OR NEW.decision_evidence = '{}'::jsonb THEN
      RAISE EXCEPTION 'A decision requires the authenticated reviewer and non-empty decision evidence' USING ERRCODE = '42501';
    END IF;
  ELSIF NEW.reviewed_by_profile_id IS DISTINCT FROM OLD.reviewed_by_profile_id
        OR NEW.decision_evidence IS DISTINCT FROM OLD.decision_evidence
        OR NEW.deletion_evidence_reference IS DISTINCT FROM OLD.deletion_evidence_reference THEN
    RAISE EXCEPTION 'Decision and processing evidence may only change with a review decision' USING ERRCODE = '42501';
  END IF;

  IF NEW.request_status = 'approved' THEN
    SELECT * INTO v_retention
    FROM agri_tech_lab.dataset_retention_controls r
    WHERE r.dataset_id = NEW.dataset_id
    FOR SHARE;
    IF NOT FOUND
       OR v_retention.deletion_eligibility <> 'eligible'
       OR v_retention.legal_or_operational_hold_reference IS NOT NULL
       OR v_retention.responsible_stewardship_link_id IS NULL
       OR NEW.responsible_stewardship_link_id IS DISTINCT FROM v_retention.responsible_stewardship_link_id THEN
      RAISE EXCEPTION 'Deletion approval requires an eligible retention record, no legal/operational hold, and the recorded responsible steward' USING ERRCODE = '42501';
    END IF;
    SELECT * INTO v_steward
    FROM agri_tech_lab.data_stewardship_links s
    WHERE s.id = v_retention.responsible_stewardship_link_id
      AND s.dataset_id = NEW.dataset_id
      AND s.relationship_role = 'controller_or_steward'
      AND s.lifecycle_status = 'active'
      AND s.valid_from <= clock_timestamp()
      AND (s.valid_until IS NULL OR s.valid_until > clock_timestamp())
    FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Deletion approval requires the active recorded dataset steward' USING ERRCODE = '42501';
    END IF;
  END IF;

  NEW.updated_at := clock_timestamp();
  RETURN NEW;
END;
$function$
```

### `agri_tech_lab.guard_dataset_retention_control()`

- Owner: `postgres`
- SECURITY DEFINER: `false`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.guard_dataset_retention_control()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$ BEGIN
 IF NEW.deletion_eligibility='eligible' AND (NEW.legal_or_operational_hold_reference IS NOT NULL OR NEW.responsible_stewardship_link_id IS NULL OR (NEW.retention_policy_identifier IS NULL AND NEW.retention_review_at IS NULL)) THEN RAISE EXCEPTION 'Eligibility requires no hold, a steward and documented policy/review' USING ERRCODE='23514'; END IF; NEW.updated_at:=clock_timestamp(); RETURN NEW; END;$function$
```

### `agri_tech_lab.guard_dataset_rights_assertion()`

- Owner: `postgres`
- SECURITY DEFINER: `false`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.guard_dataset_rights_assertion()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Data-rights assertions cannot be deleted; revoke or dispute them with evidence' USING ERRCODE = '55000';
  ELSIF TG_OP = 'INSERT' THEN
    IF core.current_profile_id() IS NULL THEN
      RAISE EXCEPTION 'Rights assertions require an authenticated actor for audit' USING ERRCODE = '42501';
    END IF;
    IF NEW.asserting_profile_id IS NOT NULL AND NEW.asserting_profile_id IS DISTINCT FROM core.current_profile_id() THEN
      RAISE EXCEPTION 'A profile assertion must identify the authenticated asserting profile' USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  END IF;

  IF NEW.id IS DISTINCT FROM OLD.id
     OR NEW.dataset_id IS DISTINCT FROM OLD.dataset_id
     OR NEW.asserting_entity_id IS DISTINCT FROM OLD.asserting_entity_id
     OR NEW.asserting_profile_id IS DISTINCT FROM OLD.asserting_profile_id
     OR NEW.rights_basis_reference IS DISTINCT FROM OLD.rights_basis_reference
     OR NEW.provenance_reference IS DISTINCT FROM OLD.provenance_reference
     OR NEW.asserted_at IS DISTINCT FROM OLD.asserted_at THEN
    RAISE EXCEPTION 'Rights assertion identity and basis are immutable; append a new assertion instead' USING ERRCODE = '42501';
  END IF;
  IF core.current_profile_id() IS NULL
     OR NEW.assertion_status = OLD.assertion_status
     OR NEW.evidence IS NOT DISTINCT FROM OLD.evidence
     OR NEW.evidence = '{}'::jsonb
     OR NOT (
       (OLD.assertion_status = 'asserted' AND NEW.assertion_status IN ('verified','disputed','revoked'))
       OR (OLD.assertion_status = 'verified' AND NEW.assertion_status IN ('disputed','revoked'))
       OR (OLD.assertion_status = 'disputed' AND NEW.assertion_status IN ('verified','revoked'))
     ) THEN
    RAISE EXCEPTION 'Rights assertions may only make a documented non-terminal lifecycle transition' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$function$
```

### `agri_tech_lab.guard_dataset_stewardship_mutation()`

- Owner: `postgres`
- SECURITY DEFINER: `false`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.guard_dataset_stewardship_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
 IF TG_OP='DELETE' THEN RAISE EXCEPTION 'Revoke stewardship with evidence; do not delete history' USING ERRCODE='55000'; END IF;
 IF NEW.id IS DISTINCT FROM OLD.id OR NEW.device_id IS DISTINCT FROM OLD.device_id OR NEW.resource_id IS DISTINCT FROM OLD.resource_id OR NEW.dataset_id IS DISTINCT FROM OLD.dataset_id OR NEW.participant_entity_id IS DISTINCT FROM OLD.participant_entity_id OR NEW.participant_profile_id IS DISTINCT FROM OLD.participant_profile_id OR NEW.relationship_role IS DISTINCT FROM OLD.relationship_role OR NEW.valid_from IS DISTINCT FROM OLD.valid_from OR NEW.valid_until IS DISTINCT FROM OLD.valid_until OR NEW.relationship_metadata IS DISTINCT FROM OLD.relationship_metadata OR NEW.created_at IS DISTINCT FROM OLD.created_at OR OLD.lifecycle_status<>'active' OR NEW.lifecycle_status NOT IN('revoked','expired') OR (NEW.lifecycle_status='revoked' AND (NEW.revoked_at IS NULL OR NEW.revoked_by_profile_id IS NULL OR NEW.revocation_evidence='{}'::jsonb)) THEN RAISE EXCEPTION 'Stewardship terms are immutable; end an active link with evidence' USING ERRCODE='42501'; END IF; RETURN NEW; END;$function$
```

### `agri_tech_lab.guard_direct_authority_assignment()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.guard_direct_authority_assignment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_actor_profile_id uuid;
  v_now timestamptz := clock_timestamp();
  v_subject_owner_entity_id uuid;
  v_role_assignment_id uuid;
  v_membership_id uuid;
  v_profile_id uuid;
  v_permission_mapping_id uuid;
  v_actions jsonb;
  v_action_count integer;
  v_distinct_action_count integer;
  v_subject_type text;
BEGIN
  IF TG_OP = 'UPDATE' AND OLD.authority_role <> 'direct_authority' THEN
    RETURN NEW;
  END IF;
  IF TG_OP = 'INSERT' AND NEW.authority_role <> 'direct_authority' THEN
    RETURN NEW;
  END IF;

  SELECT p.id INTO v_actor_profile_id
  FROM users.profiles p
  WHERE p.auth_user_id = auth.uid()
    AND p.is_active IS TRUE
    AND p.account_status = 'active'
    AND p.deleted_at IS NULL;
  IF v_actor_profile_id IS NULL THEN
    RAISE EXCEPTION 'Authenticated active profile required for direct authority'
      USING ERRCODE = '42501';
  END IF;

  IF TG_OP = 'INSERT' THEN
    IF NEW.parent_authority_assignment_id IS NOT NULL THEN
      RAISE EXCEPTION 'Delegated direct authority is disabled in this stage'
        USING ERRCODE = '42501';
    END IF;
    IF NEW.granted_by_profile_id IS DISTINCT FROM v_actor_profile_id
       OR NEW.recipient_profile_id = v_actor_profile_id THEN
      RAISE EXCEPTION 'Grantor must be the authenticated Authority Steward and cannot self-grant'
        USING ERRCODE = '42501';
    END IF;
    IF NEW.authority_entity_id IS NULL
       OR num_nonnulls(NEW.device_id, NEW.resource_id) <> 1 THEN
      RAISE EXCEPTION 'A direct grant must name exactly one device or one resource'
        USING ERRCODE = '23514';
    END IF;
    IF NEW.offer_expires_at IS NOT NULL AND NEW.offer_expires_at <= v_now THEN
      RAISE EXCEPTION 'Offer expiry must be in the future'
        USING ERRCODE = '23514';
    END IF;
    IF NEW.valid_until IS NOT NULL AND NEW.valid_until <= v_now THEN
      RAISE EXCEPTION 'Authority validity must not already have expired'
        USING ERRCODE = '23514';
    END IF;
    IF NEW.idempotency_key IS NULL OR btrim(NEW.idempotency_key) = '' THEN
      RAISE EXCEPTION 'A non-empty idempotency key is required'
        USING ERRCODE = '23514';
    END IF;

    SELECT p.id INTO v_profile_id
    FROM users.profiles p
    WHERE p.id = v_actor_profile_id
      AND p.is_active IS TRUE
      AND p.account_status = 'active'
      AND p.deleted_at IS NULL
    FOR SHARE;
    SELECT p.id INTO v_profile_id
    FROM users.profiles p
    WHERE p.id = NEW.recipient_profile_id
      AND p.is_active IS TRUE
      AND p.account_status = 'active'
      AND p.deleted_at IS NULL
    FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Recipient profile must be active'
        USING ERRCODE = '42501';
    END IF;

    PERFORM 1 FROM core.entities e
    WHERE e.id = NEW.authority_entity_id AND e.is_active IS TRUE
    FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Granting Entity must be active'
        USING ERRCODE = '42501';
    END IF;

    SELECT em.id INTO v_membership_id
    FROM core.entity_members em
    WHERE em.entity_id = NEW.authority_entity_id
      AND em.profile_id = v_actor_profile_id
      AND em.is_active IS TRUE
      AND em.membership_status = 'active'
    ORDER BY em.assigned_at
    LIMIT 1
    FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Grantor must have active membership in the granting Entity'
        USING ERRCODE = '42501';
    END IF;

    SELECT em.id INTO v_membership_id
    FROM core.entity_members em
    WHERE em.entity_id = NEW.authority_entity_id
      AND em.profile_id = NEW.recipient_profile_id
      AND em.is_active IS TRUE
      AND em.membership_status = 'active'
    ORDER BY em.assigned_at
    LIMIT 1
    FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Recipient must have active membership in the same Entity'
        USING ERRCODE = '42501';
    END IF;

    SELECT ra.id INTO v_role_assignment_id
    FROM agri_tech_lab.role_assignments ra
    WHERE ra.id = NEW.grantor_role_assignment_id
      AND ra.entity_id = NEW.authority_entity_id
      AND ra.recipient_profile_id = v_actor_profile_id
      AND ra.role_id = '6f905d92-1c42-4e1a-beb0-fd9e7b7ab712'::uuid
      AND ra.status = 'active'
      AND ra.accepted_at IS NOT NULL
      AND ra.accepted_terms_hash = ra.offered_terms_hash
      AND ra.effective_from <= v_now
      AND (ra.expires_at IS NULL OR ra.expires_at > v_now)
    FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Grantor needs an active Authority Steward assignment for this Entity'
        USING ERRCODE = '42501';
    END IF;

    SELECT rp.id INTO v_permission_mapping_id
    FROM core.role_permissions rp
    JOIN core.user_roles ur ON ur.id = rp.role_id AND ur.is_active IS TRUE
    JOIN core.permissions p ON p.id = rp.permission_id
    WHERE rp.role_id = '6f905d92-1c42-4e1a-beb0-fd9e7b7ab712'::uuid
      AND rp.is_active IS TRUE
      AND p.code = 'agritech.authority.grant'
      AND p.module = 'agri_tech_lab'
      AND p.scope_type = 'module'
    LIMIT 1
    FOR SHARE OF rp, ur, p;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Authority Steward does not currently confer agritech.authority.grant'
        USING ERRCODE = '42501';
    END IF;

    IF NEW.device_id IS NOT NULL THEN
      v_subject_type := 'device';
      SELECT d.owner_entity_id INTO v_subject_owner_entity_id
      FROM agri_tech_lab.device_registry d
      WHERE d.id = NEW.device_id
        AND d.lifecycle_status = 'active'
        AND d.security_status = 'provisioned'
      FOR SHARE;
      IF NOT FOUND THEN
        RAISE EXCEPTION 'Device must be active and provisioned for direct authority'
          USING ERRCODE = '42501';
      END IF;
      NEW.source_evidence_reference := 'agri_tech_lab.device_registry.owner_entity_id';
    ELSE
      v_subject_type := 'resource';
      SELECT r.owner_entity_id INTO v_subject_owner_entity_id
      FROM agri_tech_lab.resource_registry r
      WHERE r.id = NEW.resource_id
        AND r.lifecycle_status = 'active'
      FOR SHARE;
      IF NOT FOUND OR v_subject_owner_entity_id IS NULL THEN
        RAISE EXCEPTION 'Resource must be active and have a recorded owner Entity'
          USING ERRCODE = '42501';
      END IF;
      NEW.source_evidence_reference := 'agri_tech_lab.resource_registry.owner_entity_id';
    END IF;

    IF v_subject_owner_entity_id IS DISTINCT FROM NEW.authority_entity_id THEN
      RAISE EXCEPTION 'Only the Entity recorded in the exact subject owner_entity_id may grant direct authority'
        USING ERRCODE = '42501';
    END IF;

    IF jsonb_typeof(NEW.offered_terms->'actions') <> 'array' THEN
      RAISE EXCEPTION 'Offered terms must contain an actions array'
        USING ERRCODE = '23514';
    END IF;
    SELECT count(*), count(DISTINCT x.action)
      INTO v_action_count, v_distinct_action_count
    FROM jsonb_array_elements_text(NEW.offered_terms->'actions') AS x(action);
    IF v_action_count = 0 OR v_action_count <> v_distinct_action_count THEN
      RAISE EXCEPTION 'At least one distinct action scope is required'
        USING ERRCODE = '23514';
    END IF;
    SELECT jsonb_agg(to_jsonb(x.action) ORDER BY x.action)
      INTO v_actions
    FROM jsonb_array_elements_text(NEW.offered_terms->'actions') AS x(action);
    IF EXISTS (
      SELECT 1
      FROM jsonb_array_elements_text(v_actions) AS x(action)
      WHERE NOT agri_tech_lab.direct_authority_action_compatible(
        NEW.device_id, NEW.resource_id, x.action
      )
    ) THEN
      RAISE EXCEPTION 'One or more requested actions are unsupported for this exact subject'
        USING ERRCODE = '23514';
    END IF;

    NEW.authority_source := 'recorded_subject_owner_entity';
    NEW.source_evidence := jsonb_build_object(
      'subject_type', v_subject_type,
      'subject_id', COALESCE(NEW.device_id, NEW.resource_id),
      'owner_entity_id', v_subject_owner_entity_id,
      'owner_column', NEW.source_evidence_reference
    );
    NEW.offered_terms := jsonb_build_object(
      'assignment_id', NEW.id,
      'subject_type', v_subject_type,
      'subject_id', COALESCE(NEW.device_id, NEW.resource_id),
      'authority_entity_id', NEW.authority_entity_id,
      'recipient_profile_id', NEW.recipient_profile_id,
      'granted_by_profile_id', v_actor_profile_id,
      'grantor_role_assignment_id', NEW.grantor_role_assignment_id,
      'authority_source', NEW.authority_source,
      'source_evidence_reference', NEW.source_evidence_reference,
      'source_evidence', NEW.source_evidence,
      'actions', v_actions,
      'valid_from', NEW.valid_from,
      'valid_until', NEW.valid_until,
      'offer_expires_at', NEW.offer_expires_at
    );
    NEW.offered_terms_hash := encode(
      extensions.digest(convert_to(NEW.offered_terms::text, 'UTF8'), 'sha256'), 'hex'
    );
    NEW.lifecycle_status := 'pending_acceptance';
    NEW.accepted_at := NULL;
    NEW.accepted_by_profile_id := NULL;
    NEW.accepted_terms_hash := NULL;
    NEW.suspended_at := NULL;
    NEW.suspended_by_profile_id := NULL;
    NEW.suspension_evidence := NULL;
    NEW.revoked_by_profile_id := NULL;
    NEW.revocation_evidence := NULL;
    NEW.row_version := 1;
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.device_id IS DISTINCT FROM OLD.device_id
       OR NEW.resource_id IS DISTINCT FROM OLD.resource_id
       OR NEW.authority_entity_id IS DISTINCT FROM OLD.authority_entity_id
       OR NEW.authority_role IS DISTINCT FROM OLD.authority_role
       OR NEW.recipient_profile_id IS DISTINCT FROM OLD.recipient_profile_id
       OR NEW.granted_by_profile_id IS DISTINCT FROM OLD.granted_by_profile_id
       OR NEW.grantor_role_assignment_id IS DISTINCT FROM OLD.grantor_role_assignment_id
       OR NEW.parent_authority_assignment_id IS DISTINCT FROM OLD.parent_authority_assignment_id
       OR NEW.authority_source IS DISTINCT FROM OLD.authority_source
       OR NEW.source_evidence_reference IS DISTINCT FROM OLD.source_evidence_reference
       OR NEW.source_evidence IS DISTINCT FROM OLD.source_evidence
       OR NEW.valid_from IS DISTINCT FROM OLD.valid_from
       OR NEW.valid_until IS DISTINCT FROM OLD.valid_until
       OR NEW.offer_expires_at IS DISTINCT FROM OLD.offer_expires_at
       OR NEW.offered_terms IS DISTINCT FROM OLD.offered_terms
       OR NEW.offered_terms_hash IS DISTINCT FROM OLD.offered_terms_hash
       OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
      RAISE EXCEPTION 'Direct authority subject, lineage, source, validity and offered scopes are immutable'
        USING ERRCODE = '23514';
    END IF;

    IF NEW.lifecycle_status = OLD.lifecycle_status THEN
      RAISE EXCEPTION 'Direct authority updates must perform a permitted lifecycle transition'
        USING ERRCODE = '23514';
    END IF;

    IF pg_trigger_depth() > 1
       AND NEW.lifecycle_status = 'suspended'
       AND NEW.suspension_evidence->>'invalidation_reason' IS NOT NULL THEN
      IF agri_tech_lab.direct_authority_prerequisites_valid(OLD.id) THEN
        RAISE EXCEPTION 'Internal invalidation requested while direct authority prerequisites remain valid'
          USING ERRCODE = '42501';
      END IF;
      NEW.suspended_at := v_now;
      NEW.suspended_by_profile_id := v_actor_profile_id;
      NEW.row_version := OLD.row_version + 1;
      RETURN NEW;
    END IF;

    IF NOT (
      (OLD.lifecycle_status = 'pending_acceptance' AND NEW.lifecycle_status IN ('active', 'revoked', 'expired'))
      OR (OLD.lifecycle_status = 'active' AND NEW.lifecycle_status IN ('suspended', 'revoked', 'expired'))
      OR (OLD.lifecycle_status = 'suspended' AND NEW.lifecycle_status IN ('active', 'revoked', 'expired'))
    ) THEN
      RAISE EXCEPTION 'Illegal direct authority transition: % -> %', OLD.lifecycle_status, NEW.lifecycle_status
        USING ERRCODE = '23514';
    END IF;

    IF OLD.lifecycle_status = 'pending_acceptance' AND NEW.lifecycle_status = 'active' THEN
      IF v_actor_profile_id <> OLD.recipient_profile_id
         OR NEW.accepted_terms_hash IS DISTINCT FROM OLD.offered_terms_hash
         OR (OLD.offer_expires_at IS NOT NULL AND OLD.offer_expires_at <= v_now)
         OR (OLD.valid_until IS NOT NULL AND OLD.valid_until <= v_now)
         OR NOT agri_tech_lab.direct_authority_prerequisites_valid(OLD.id) THEN
        RAISE EXCEPTION 'Acceptance requires the authenticated recipient, exact unchanged terms, unexpired offer, active membership, current grantor authority and eligible subject'
          USING ERRCODE = '42501';
      END IF;
      NEW.accepted_at := v_now;
      NEW.accepted_by_profile_id := v_actor_profile_id;
    ELSE
      IF v_actor_profile_id <> OLD.granted_by_profile_id THEN
        RAISE EXCEPTION 'Only the original authenticated grantor may manage this direct authority lifecycle'
          USING ERRCODE = '42501';
      END IF;

      IF NEW.lifecycle_status = 'expired' THEN
        IF (OLD.lifecycle_status = 'pending_acceptance'
            AND (OLD.offer_expires_at IS NULL OR OLD.offer_expires_at > v_now))
           OR (OLD.lifecycle_status IN ('active', 'suspended')
            AND (OLD.valid_until IS NULL OR OLD.valid_until > v_now)) THEN
          RAISE EXCEPTION 'Direct authority cannot be marked expired before its configured expiry'
            USING ERRCODE = '23514';
        END IF;
      ELSIF NOT agri_tech_lab.direct_authority_prerequisites_valid(OLD.id) THEN
        RAISE EXCEPTION 'Lifecycle management requires current Entity membership, subject ownership, active Authority Steward assignment and permission mapping'
          USING ERRCODE = '42501';
      END IF;

      IF NEW.lifecycle_status = 'active' AND OLD.lifecycle_status = 'suspended' THEN
        IF OLD.accepted_terms_hash IS DISTINCT FROM OLD.offered_terms_hash
           OR (OLD.valid_from > v_now)
           OR (OLD.valid_until IS NOT NULL AND OLD.valid_until <= v_now) THEN
          RAISE EXCEPTION 'Reactivation requires previously accepted unchanged terms and a currently valid authority window'
            USING ERRCODE = '42501';
        END IF;
      ELSIF NEW.lifecycle_status = 'suspended' THEN
        NEW.suspended_at := v_now;
        NEW.suspended_by_profile_id := v_actor_profile_id;
        NEW.suspension_evidence := COALESCE(NEW.suspension_evidence, '{}'::jsonb);
      ELSIF NEW.lifecycle_status = 'revoked' THEN
        NEW.revoked_at := v_now;
        NEW.revoked_by_profile_id := v_actor_profile_id;
        NEW.revocation_evidence := COALESCE(NEW.revocation_evidence, '{}'::jsonb);
      END IF;
    END IF;

    NEW.row_version := OLD.row_version + 1;
    RETURN NEW;
  END IF;

  RAISE EXCEPTION 'Unsupported direct authority operation';
END;
$function$
```

### `agri_tech_lab.guard_role_assignment()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.guard_role_assignment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_actor_profile_id uuid;
  v_entity_owner_id uuid;
  v_actor_is_active boolean;
  v_entity_is_active boolean;
  v_actor_is_member boolean;
  v_recipient_is_active boolean;
  v_recipient_is_member boolean;
  v_role_is_active boolean;
  v_now timestamptz := clock_timestamp();
BEGIN
  SELECT p.id
    INTO v_actor_profile_id
  FROM users.profiles AS p
  WHERE p.auth_user_id = auth.uid()
    AND p.is_active IS TRUE
    AND p.account_status = 'active'
    AND p.deleted_at IS NULL;

  IF v_actor_profile_id IS NULL THEN
    RAISE EXCEPTION 'Authenticated active profile is required for Agritech role assignment lifecycle operations'
      USING ERRCODE = '42501';
  END IF;

  IF TG_OP = 'INSERT' THEN
    IF NEW.status <> 'pending_acceptance' THEN
      RAISE EXCEPTION 'New Agritech assignments must begin pending_acceptance'
        USING ERRCODE = '23514';
    END IF;
    IF NEW.created_by_profile_id <> v_actor_profile_id
       OR NEW.granted_by_profile_id <> v_actor_profile_id
       OR NEW.parent_assignment_id IS NOT NULL
       OR NEW.grant_authority_source <> 'entity_owner'
       OR NEW.recipient_profile_id = v_actor_profile_id THEN
      RAISE EXCEPTION 'Only the non-recipient canonical Entity owner may issue a root Agritech role offer'
        USING ERRCODE = '42501';
    END IF;

    SELECT e.owner_id, e.is_active
      INTO v_entity_owner_id, v_entity_is_active
    FROM core.entities AS e
    WHERE e.id = NEW.entity_id;
    IF NOT FOUND OR v_entity_owner_id <> v_actor_profile_id OR v_entity_is_active IS NOT TRUE THEN
      RAISE EXCEPTION 'Grantor must be the active owner of the target Entity'
        USING ERRCODE = '42501';
    END IF;

    SELECT p.is_active IS TRUE AND p.account_status = 'active' AND p.deleted_at IS NULL
      INTO v_actor_is_active
    FROM users.profiles AS p
    WHERE p.id = v_actor_profile_id;
    SELECT EXISTS (
      SELECT 1 FROM core.entity_members AS em
      WHERE em.entity_id = NEW.entity_id
        AND em.profile_id = v_actor_profile_id
        AND em.is_active IS TRUE
        AND em.membership_status = 'active'
    ) INTO v_actor_is_member;
    SELECT p.is_active IS TRUE AND p.account_status = 'active' AND p.deleted_at IS NULL
      INTO v_recipient_is_active
    FROM users.profiles AS p
    WHERE p.id = NEW.recipient_profile_id;
    SELECT r.is_active IS TRUE
      INTO v_role_is_active
    FROM core.user_roles AS r
    WHERE r.id = NEW.role_id;

    IF v_actor_is_active IS NOT TRUE OR v_actor_is_member IS NOT TRUE
       OR v_recipient_is_active IS NOT TRUE OR v_role_is_active IS NOT TRUE THEN
      RAISE EXCEPTION 'Entity, owner membership, recipient profile, and Agritech role must be active'
        USING ERRCODE = '42501';
    END IF;

    NEW.updated_at := v_now;
    NEW.row_version := 1;
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.entity_id IS DISTINCT FROM OLD.entity_id
       OR NEW.recipient_profile_id IS DISTINCT FROM OLD.recipient_profile_id
       OR NEW.role_id IS DISTINCT FROM OLD.role_id
       OR NEW.granted_by_profile_id IS DISTINCT FROM OLD.granted_by_profile_id
       OR NEW.grant_authority_source IS DISTINCT FROM OLD.grant_authority_source
       OR NEW.parent_assignment_id IS DISTINCT FROM OLD.parent_assignment_id
       OR NEW.created_at IS DISTINCT FROM OLD.created_at
       OR NEW.offer_expires_at IS DISTINCT FROM OLD.offer_expires_at
       OR NEW.offered_terms_hash IS DISTINCT FROM OLD.offered_terms_hash
       OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
       OR NEW.created_by_profile_id IS DISTINCT FROM OLD.created_by_profile_id THEN
      RAISE EXCEPTION 'Assignment offer identity and terms are immutable'
        USING ERRCODE = '23514';
    END IF;

    IF NEW.status = OLD.status THEN
      RAISE EXCEPTION 'Lifecycle updates must perform a permitted status transition'
        USING ERRCODE = '23514';
    END IF;
    IF NOT (
      (OLD.status = 'pending_acceptance' AND NEW.status IN ('active', 'revoked', 'expired'))
      OR (OLD.status = 'active' AND NEW.status IN ('suspended', 'revoked', 'expired'))
      OR (OLD.status = 'suspended' AND NEW.status IN ('active', 'revoked', 'expired'))
    ) THEN
      RAISE EXCEPTION 'Illegal Agritech role assignment state transition: % -> %', OLD.status, NEW.status
        USING ERRCODE = '23514';
    END IF;

    IF OLD.status = 'pending_acceptance' AND NEW.status = 'active' THEN
      IF v_actor_profile_id <> OLD.recipient_profile_id
         OR NEW.accepted_terms_hash IS DISTINCT FROM OLD.offered_terms_hash THEN
        RAISE EXCEPTION 'Only the authenticated recipient may accept the exact offered terms'
          USING ERRCODE = '42501';
      END IF;
      SELECT p.is_active IS TRUE AND p.account_status = 'active' AND p.deleted_at IS NULL
        INTO v_recipient_is_active
      FROM users.profiles AS p
      WHERE p.id = OLD.recipient_profile_id;
      SELECT EXISTS (
        SELECT 1 FROM core.entity_members AS em
        WHERE em.entity_id = OLD.entity_id
          AND em.profile_id = OLD.recipient_profile_id
          AND em.is_active IS TRUE
          AND em.membership_status = 'active'
      ) INTO v_recipient_is_member;
      IF v_recipient_is_active IS NOT TRUE OR v_recipient_is_member IS NOT TRUE
         OR (OLD.offer_expires_at IS NOT NULL AND OLD.offer_expires_at <= v_now) THEN
        RAISE EXCEPTION 'Recipient must remain active, be an active Entity member, and accept before offer expiry'
          USING ERRCODE = '42501';
      END IF;
      NEW.accepted_at := v_now;
    ELSE
      SELECT e.owner_id, e.is_active
        INTO v_entity_owner_id, v_entity_is_active
      FROM core.entities AS e
      WHERE e.id = OLD.entity_id;
      SELECT EXISTS (
        SELECT 1 FROM core.entity_members AS em
        WHERE em.entity_id = OLD.entity_id
          AND em.profile_id = v_actor_profile_id
          AND em.is_active IS TRUE
          AND em.membership_status = 'active'
      ) INTO v_actor_is_member;
      IF v_actor_profile_id <> v_entity_owner_id OR v_entity_is_active IS NOT TRUE
         OR v_actor_is_member IS NOT TRUE THEN
        RAISE EXCEPTION 'Lifecycle authority requires the current active Entity owner with active membership'
          USING ERRCODE = '42501';
      END IF;

      IF NEW.status = 'active' AND OLD.status = 'suspended' THEN
        SELECT p.is_active IS TRUE AND p.account_status = 'active' AND p.deleted_at IS NULL
          INTO v_recipient_is_active
        FROM users.profiles AS p
        WHERE p.id = OLD.recipient_profile_id;
        SELECT EXISTS (
          SELECT 1 FROM core.entity_members AS em
          WHERE em.entity_id = OLD.entity_id
            AND em.profile_id = OLD.recipient_profile_id
            AND em.is_active IS TRUE
            AND em.membership_status = 'active'
        ) INTO v_recipient_is_member;
        SELECT r.is_active IS TRUE
          INTO v_role_is_active
        FROM core.user_roles AS r
        WHERE r.id = OLD.role_id;
        IF v_recipient_is_active IS NOT TRUE OR v_recipient_is_member IS NOT TRUE
           OR v_role_is_active IS NOT TRUE THEN
          RAISE EXCEPTION 'Reactivation requires current owner authority and active recipient, membership, and role'
            USING ERRCODE = '42501';
        END IF;
      END IF;

      IF NEW.status = 'expired' THEN
        IF (OLD.status = 'pending_acceptance' AND (OLD.offer_expires_at IS NULL OR OLD.offer_expires_at > v_now))
           OR (OLD.status IN ('active', 'suspended') AND (OLD.expires_at IS NULL OR OLD.expires_at > v_now)) THEN
          RAISE EXCEPTION 'Assignment cannot be marked expired before its configured expiry timestamp'
            USING ERRCODE = '23514';
        END IF;
      END IF;

      IF NEW.status = 'suspended' THEN
        NEW.suspended_at := v_now;
        NEW.suspended_by_profile_id := v_actor_profile_id;
      ELSIF NEW.status = 'revoked' THEN
        NEW.revoked_at := v_now;
        NEW.revoked_by_profile_id := v_actor_profile_id;
      END IF;
    END IF;

    NEW.row_version := OLD.row_version + 1;
    NEW.updated_at := v_now;
    RETURN NEW;
  END IF;

  RAISE EXCEPTION 'Unsupported operation for Agritech role assignment';
END;
$function$
```

### `agri_tech_lab.guard_role_assignment_current_issuer()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.guard_role_assignment_current_issuer()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_owner_id uuid;
  v_entity_active boolean;
  v_owner_active boolean;
  v_owner_member boolean;
  v_role_active boolean;
BEGIN
  IF OLD.status = 'pending_acceptance' AND NEW.status = 'active' THEN
    SELECT e.owner_id, e.is_active
      INTO v_owner_id, v_entity_active
    FROM core.entities AS e
    WHERE e.id = OLD.entity_id;

    SELECT p.is_active IS TRUE AND p.account_status = 'active' AND p.deleted_at IS NULL
      INTO v_owner_active
    FROM users.profiles AS p
    WHERE p.id = v_owner_id;

    SELECT EXISTS (
      SELECT 1 FROM core.entity_members AS em
      WHERE em.entity_id = OLD.entity_id
        AND em.profile_id = v_owner_id
        AND em.is_active IS TRUE
        AND em.membership_status = 'active'
    ) INTO v_owner_member;

    SELECT r.is_active IS TRUE
      INTO v_role_active
    FROM core.user_roles AS r
    WHERE r.id = OLD.role_id;

    IF v_owner_id IS DISTINCT FROM OLD.granted_by_profile_id
       OR v_entity_active IS NOT TRUE
       OR v_owner_active IS NOT TRUE
       OR v_owner_member IS NOT TRUE
       OR v_role_active IS NOT TRUE THEN
      RAISE EXCEPTION 'Offer acceptance requires the original issuance authority and role to remain valid'
        USING ERRCODE = '42501';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$
```

### `agri_tech_lab.guard_role_assignment_terms()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.guard_role_assignment_terms()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  IF NEW.offered_terms IS DISTINCT FROM OLD.offered_terms THEN
    RAISE EXCEPTION 'Offered terms are immutable after issuance'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$function$
```

### `agri_tech_lab.guard_sharing_agreement_identity()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `default`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.guard_sharing_agreement_identity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  IF TG_OP='DELETE' AND EXISTS (SELECT 1 FROM agri_tech_lab.sharing_agreement_versions v WHERE v.agreement_id=OLD.id) THEN
    RAISE EXCEPTION 'Versioned agreement identity cannot be deleted' USING ERRCODE='42501';
  END IF;
  IF TG_OP='UPDATE' AND EXISTS (SELECT 1 FROM agri_tech_lab.sharing_agreement_versions v WHERE v.agreement_id=OLD.id) AND
    (NEW.id IS DISTINCT FROM OLD.id OR NEW.granting_entity_id IS DISTINCT FROM OLD.granting_entity_id OR
     NEW.receiving_entity_id IS DISTINCT FROM OLD.receiving_entity_id OR NEW.created_by_profile_id IS DISTINCT FROM OLD.created_by_profile_id OR
     NEW.agreement_metadata IS DISTINCT FROM OLD.agreement_metadata OR NEW.created_at IS DISTINCT FROM OLD.created_at) THEN
    RAISE EXCEPTION 'Agreement parties and draft terms are immutable after version publication' USING ERRCODE='42501';
  END IF;
  RETURN CASE WHEN TG_OP='DELETE' THEN OLD ELSE NEW END;
END
$function$
```

### `agri_tech_lab.guard_sharing_version_activation()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `default`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.guard_sharing_version_activation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE a agri_tech_lab.sharing_agreements%ROWTYPE; s record;
BEGIN
  IF NEW.status='active' AND OLD.status IS DISTINCT FROM 'active' THEN
    IF NEW.valid_until IS NOT NULL AND NEW.valid_until<=clock_timestamp() THEN
      RAISE EXCEPTION 'An expired version cannot activate' USING ERRCODE='42501';
    END IF;
    SELECT * INTO a FROM agri_tech_lab.sharing_agreements WHERE id=NEW.agreement_id FOR SHARE;
    IF (SELECT count(*) FROM agri_tech_lab.sharing_agreement_acceptances x
        WHERE x.version_id=NEW.id AND x.terms_hash=NEW.terms_hash
          AND x.represented_entity_id IN (a.granting_entity_id,a.receiving_entity_id)) <> 2 OR
       EXISTS (
        SELECT 1 FROM agri_tech_lab.sharing_agreement_acceptances x
        LEFT JOIN core.entities e ON e.id=x.represented_entity_id
        LEFT JOIN users.profiles p ON p.id=x.signatory_profile_id
        LEFT JOIN core.entity_members m ON m.entity_id=x.represented_entity_id AND m.profile_id=x.signatory_profile_id
        WHERE x.version_id=NEW.id AND (x.terms_hash IS DISTINCT FROM NEW.terms_hash OR
          x.represented_entity_id NOT IN (a.granting_entity_id,a.receiving_entity_id) OR
          e.owner_id IS DISTINCT FROM x.signatory_profile_id OR e.is_active IS DISTINCT FROM TRUE OR
          p.auth_user_id IS NULL OR p.is_active IS DISTINCT FROM TRUE OR p.account_status IS DISTINCT FROM 'active' OR p.deleted_at IS NOT NULL OR
          m.is_active IS DISTINCT FROM TRUE OR m.membership_status IS DISTINCT FROM 'active')
       ) THEN RAISE EXCEPTION 'Activation requires two current canonical-owner acceptances for the exact hash' USING ERRCODE='42501'; END IF;
    FOR s IN SELECT device_id,resource_id FROM agri_tech_lab.sharing_agreement_version_scopes WHERE version_id=NEW.id LOOP
      IF s.device_id IS NOT NULL AND NOT agri_tech_lab.assert_sharing_subject_owner('device',s.device_id,a.granting_entity_id) THEN
        RAISE EXCEPTION 'Granting Entity no longer owns an active scoped device' USING ERRCODE='42501';
      ELSIF s.resource_id IS NOT NULL AND NOT agri_tech_lab.assert_sharing_subject_owner('resource',s.resource_id,a.granting_entity_id) THEN
        RAISE EXCEPTION 'Granting Entity no longer owns an active scoped resource' USING ERRCODE='42501';
      END IF;
    END LOOP;
  END IF;
  RETURN NEW;
END
$function$
```

### `agri_tech_lab.guard_sharing_version_scope_insert()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `default`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.guard_sharing_version_scope_insert()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_version agri_tech_lab.sharing_agreement_versions%ROWTYPE;
  v_granting_entity_id uuid;
  v_target_type text;
  v_target_id uuid;
BEGIN
  SELECT v.* INTO v_version
  FROM agri_tech_lab.sharing_agreement_versions AS v
  WHERE v.id = NEW.version_id
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Version not found' USING ERRCODE = '23503';
  END IF;
  SELECT a.granting_entity_id INTO v_granting_entity_id
  FROM agri_tech_lab.sharing_agreements AS a
  WHERE a.id = v_version.agreement_id
  FOR SHARE;

  IF v_version.status <> 'pending_acceptance' THEN
    RAISE EXCEPTION 'Scopes may only be added to a pending, unpublished version' USING ERRCODE = '42501';
  END IF;
  IF EXISTS (SELECT 1 FROM agri_tech_lab.sharing_agreement_acceptances AS a WHERE a.version_id = NEW.version_id) THEN
    RAISE EXCEPTION 'A version scope cannot change after acceptance begins' USING ERRCODE = '42501';
  END IF;
  IF jsonb_typeof(v_version.terms_snapshot->'scopes') IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'Version snapshot must contain a typed scopes array' USING ERRCODE = '23514';
  END IF;

  IF NEW.device_id IS NOT NULL AND NEW.resource_id IS NULL THEN
    v_target_type := 'device';
    v_target_id := NEW.device_id;
  ELSIF NEW.resource_id IS NOT NULL AND NEW.device_id IS NULL THEN
    v_target_type := 'resource';
    v_target_id := NEW.resource_id;
  ELSE
    RAISE EXCEPTION 'Each scope must identify exactly one device or resource' USING ERRCODE = '23514';
  END IF;
  IF NEW.action NOT IN ('view', 'use', 'schedule', 'maintain') THEN
    RAISE EXCEPTION 'Unsupported sharing action' USING ERRCODE = '23514';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM jsonb_array_elements(v_version.terms_snapshot->'scopes') AS item(scope)
    WHERE item.scope->>'target_type' = v_target_type
      AND item.scope->>'target_id' = v_target_id::text
      AND item.scope->>'action' = NEW.action
  ) THEN
    RAISE EXCEPTION 'Scope must exactly match a typed target and action in the immutable terms snapshot' USING ERRCODE = '23514';
  END IF;
  IF NOT agri_tech_lab.assert_sharing_subject_owner(v_target_type, v_target_id, v_granting_entity_id) THEN
    RAISE EXCEPTION 'Granting Entity must own the exact active scoped subject' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END
$function$
```

### `agri_tech_lab.guard_sharing_version_update()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `default`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.guard_sharing_version_update()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  IF NEW.id IS DISTINCT FROM OLD.id OR NEW.agreement_id IS DISTINCT FROM OLD.agreement_id
     OR NEW.version_number IS DISTINCT FROM OLD.version_number
     OR NEW.previous_version_id IS DISTINCT FROM OLD.previous_version_id
     OR NEW.creator_profile_id IS DISTINCT FROM OLD.creator_profile_id
     OR NEW.created_at IS DISTINCT FROM OLD.created_at
     OR NEW.valid_from IS DISTINCT FROM OLD.valid_from
     OR NEW.valid_until IS DISTINCT FROM OLD.valid_until
     OR NEW.terms_snapshot IS DISTINCT FROM OLD.terms_snapshot
     OR NEW.terms_hash IS DISTINCT FROM OLD.terms_hash
     OR NEW.request_reference IS DISTINCT FROM OLD.request_reference
     OR NEW.row_version <> OLD.row_version + 1 THEN
    RAISE EXCEPTION 'Version terms, parties, validity, scopes, hash and lineage are immutable' USING ERRCODE = '42501';
  END IF;
  IF NOT (
    (OLD.status = 'pending_acceptance' AND NEW.status IN ('active','suspended','revoked','expired','superseded')) OR
    (OLD.status = 'active' AND NEW.status IN ('suspended','revoked','expired','superseded')) OR
    (OLD.status = 'suspended' AND NEW.status IN ('active','revoked','expired','superseded'))
  ) THEN
    RAISE EXCEPTION 'Illegal sharing agreement version transition: % -> %', OLD.status, NEW.status USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END
$function$
```

### `agri_tech_lab.invalidate_direct_authority_after_change()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.invalidate_direct_authority_after_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_row_id uuid;
  v_profile_id uuid;
  v_entity_id uuid;
  v_role_id uuid;
  v_permission_id uuid;
  v_reason text := 'authority_prerequisite_changed';
BEGIN
  IF TG_OP = 'DELETE' THEN
    v_row_id := (to_jsonb(OLD)->>'id')::uuid;
  ELSE
    v_row_id := (to_jsonb(NEW)->>'id')::uuid;
  END IF;

  IF TG_TABLE_SCHEMA = 'agri_tech_lab' AND TG_TABLE_NAME = 'device_registry' THEN
    v_reason := 'device_owner_or_eligibility_changed';
  ELSIF TG_TABLE_SCHEMA = 'agri_tech_lab' AND TG_TABLE_NAME = 'resource_registry' THEN
    v_reason := 'resource_owner_or_eligibility_changed';
  ELSIF TG_TABLE_SCHEMA = 'core' AND TG_TABLE_NAME = 'entity_members' THEN
    v_profile_id := COALESCE((to_jsonb(OLD)->>'profile_id')::uuid, (to_jsonb(NEW)->>'profile_id')::uuid);
    v_entity_id := COALESCE((to_jsonb(OLD)->>'entity_id')::uuid, (to_jsonb(NEW)->>'entity_id')::uuid);
    v_reason := 'entity_membership_changed';
    IF EXISTS (
      SELECT 1 FROM core.entity_members em
      WHERE em.entity_id = v_entity_id AND em.profile_id = v_profile_id
        AND em.is_active IS TRUE AND em.membership_status = 'active'
    ) THEN
      RETURN COALESCE(NEW, OLD);
    END IF;
  ELSIF TG_TABLE_SCHEMA = 'agri_tech_lab' AND TG_TABLE_NAME = 'role_assignments' THEN
    v_reason := 'grantor_role_assignment_changed';
  ELSIF TG_TABLE_SCHEMA = 'core' AND TG_TABLE_NAME = 'user_roles' THEN
    v_role_id := v_row_id;
    v_reason := 'grantor_role_definition_changed';
  ELSIF TG_TABLE_SCHEMA = 'core' AND TG_TABLE_NAME = 'role_permissions' THEN
    v_role_id := COALESCE((to_jsonb(OLD)->>'role_id')::uuid, (to_jsonb(NEW)->>'role_id')::uuid);
    v_permission_id := COALESCE((to_jsonb(OLD)->>'permission_id')::uuid, (to_jsonb(NEW)->>'permission_id')::uuid);
    v_reason := 'grant_permission_mapping_changed';
  ELSIF TG_TABLE_SCHEMA = 'core' AND TG_TABLE_NAME = 'permissions' THEN
    v_permission_id := v_row_id;
    v_reason := 'grant_permission_definition_changed';
  ELSIF TG_TABLE_SCHEMA = 'core' AND TG_TABLE_NAME = 'entities' THEN
    v_reason := 'granting_entity_inactive';
    IF (to_jsonb(NEW)->>'is_active')::boolean IS TRUE THEN
      RETURN NEW;
    END IF;
  ELSIF TG_TABLE_SCHEMA = 'users' AND TG_TABLE_NAME = 'profiles' THEN
    v_profile_id := v_row_id;
    v_reason := 'profile_inactive';
  ELSE
    RETURN COALESCE(NEW, OLD);
  END IF;

  UPDATE agri_tech_lab.authority_assignments aa
  SET lifecycle_status = 'suspended',
      suspended_at = clock_timestamp(),
      suspended_by_profile_id = core.current_profile_id(),
      suspension_evidence = jsonb_build_object(
        'invalidation_reason', v_reason,
        'source_table', TG_TABLE_SCHEMA || '.' || TG_TABLE_NAME,
        'source_row_id', v_row_id,
        'observed_at', clock_timestamp()
      )
  WHERE aa.authority_role = 'direct_authority'
    AND aa.lifecycle_status IN ('pending_acceptance', 'active')
    AND NOT agri_tech_lab.direct_authority_prerequisites_valid(aa.id)
    AND (
      (TG_TABLE_SCHEMA = 'agri_tech_lab' AND TG_TABLE_NAME = 'device_registry' AND aa.device_id = v_row_id)
      OR (TG_TABLE_SCHEMA = 'agri_tech_lab' AND TG_TABLE_NAME = 'resource_registry' AND aa.resource_id = v_row_id)
      OR (TG_TABLE_SCHEMA = 'core' AND TG_TABLE_NAME = 'entity_members'
          AND aa.authority_entity_id = v_entity_id
          AND (aa.granted_by_profile_id = v_profile_id OR aa.recipient_profile_id = v_profile_id))
      OR (TG_TABLE_SCHEMA = 'agri_tech_lab' AND TG_TABLE_NAME = 'role_assignments'
          AND aa.grantor_role_assignment_id = v_row_id)
      OR (TG_TABLE_SCHEMA = 'core' AND TG_TABLE_NAME = 'entities'
          AND aa.authority_entity_id = v_row_id)
      OR (TG_TABLE_SCHEMA = 'users' AND TG_TABLE_NAME = 'profiles'
          AND (aa.granted_by_profile_id = v_profile_id OR aa.recipient_profile_id = v_profile_id))
      OR (TG_TABLE_SCHEMA = 'core' AND TG_TABLE_NAME = 'user_roles'
          AND EXISTS (SELECT 1 FROM agri_tech_lab.role_assignments ra
                      WHERE ra.id = aa.grantor_role_assignment_id AND ra.role_id = v_role_id))
      OR (TG_TABLE_SCHEMA = 'core' AND TG_TABLE_NAME = 'role_permissions'
          AND EXISTS (SELECT 1 FROM agri_tech_lab.role_assignments ra
                      WHERE ra.id = aa.grantor_role_assignment_id AND ra.role_id = v_role_id)
          AND v_permission_id = 'e7fe8ced-3ff0-4686-953b-86852e1d70dd'::uuid)
      OR (TG_TABLE_SCHEMA = 'core' AND TG_TABLE_NAME = 'permissions'
          AND v_permission_id = 'e7fe8ced-3ff0-4686-953b-86852e1d70dd'::uuid)
    );

  RETURN COALESCE(NEW, OLD);
END;
$function$
```

### `agri_tech_lab.populate_authority_assignment_scopes()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.populate_authority_assignment_scopes()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  IF NEW.authority_role <> 'direct_authority' THEN
    RETURN NEW;
  END IF;

  INSERT INTO agri_tech_lab.authority_assignment_scopes
    (authority_assignment_id, action, scope_channel)
  SELECT NEW.id, a.action, 'operational'
  FROM jsonb_array_elements_text(NEW.offered_terms->'actions') AS a(action)
  ORDER BY a.action;

  RETURN NEW;
END;
$function$
```

### `agri_tech_lab.prevent_audit_event_mutation()`

- Owner: `postgres`
- SECURITY DEFINER: `false`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.prevent_audit_event_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
  RAISE EXCEPTION 'Audit events are immutable' USING ERRCODE = '55000';
END;
$function$
```

### `agri_tech_lab.prevent_classification_audit_mutation()`

- Owner: `postgres`
- SECURITY DEFINER: `false`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.prevent_classification_audit_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
  RAISE EXCEPTION 'Classification audit history is immutable' USING ERRCODE = '55000';
END;
$function$
```

### `agri_tech_lab.prevent_dataset_governance_history_mutation()`

- Owner: `postgres`
- SECURITY DEFINER: `false`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.prevent_dataset_governance_history_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
  RAISE EXCEPTION 'Dataset governance history is immutable; use controlled lifecycle transitions' USING ERRCODE = '55000';
END;
$function$
```

### `agri_tech_lab.protect_closed_installation()`

- Owner: `postgres`
- SECURITY DEFINER: `false`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=pg_catalog"]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.protect_closed_installation()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
  IF OLD.ended_at IS NOT NULL AND NEW IS DISTINCT FROM OLD THEN
    RAISE EXCEPTION 'Closed installation episodes are immutable; create a new episode for relocation' USING ERRCODE = '55000';
  END IF;
  RETURN NEW;
END;
$function$
```

### `agri_tech_lab.protect_device_identity()`

- Owner: `postgres`
- SECURITY DEFINER: `false`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=pg_catalog"]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.protect_device_identity()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
  IF NEW.id IS DISTINCT FROM OLD.id THEN
    RAISE EXCEPTION 'Device identity is immutable' USING ERRCODE = '55000';
  END IF;
  RETURN NEW;
END;
$function$
```

### `agri_tech_lab.protect_published_capability_version()`

- Owner: `postgres`
- SECURITY DEFINER: `false`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=pg_catalog"]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.protect_published_capability_version()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
  IF OLD.governance_status = 'published' THEN
    RAISE EXCEPTION 'Published capability versions are immutable; create a new version' USING ERRCODE = '55000';
  END IF;
  RETURN CASE WHEN TG_OP = 'DELETE' THEN OLD ELSE NEW END;
END;
$function$
```

### `agri_tech_lab.publish_sharing_agreement_version(uuid,timestamp with time zone,timestamp with time zone,jsonb,jsonb,text)`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres,authenticated=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.publish_sharing_agreement_version(p_agreement_id uuid, p_valid_from timestamp with time zone, p_valid_until timestamp with time zone, p_terms jsonb, p_scopes jsonb, p_request_reference text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE a agri_tech_lab.sharing_agreements%ROWTYPE; v agri_tech_lab.sharing_agreement_versions%ROWTYPE;
        norm_scopes jsonb; actor uuid;
BEGIN
  SELECT * INTO a FROM agri_tech_lab.sharing_agreements WHERE id=p_agreement_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Agreement not found' USING ERRCODE='23503'; END IF;
  actor:=agri_tech_lab.assert_sharing_signatory(a.granting_entity_id);
  IF jsonb_typeof(p_scopes)<>'array' OR jsonb_typeof(p_terms)<>'object' OR p_request_reference IS NULL OR btrim(p_request_reference)='' THEN
    RAISE EXCEPTION 'Invalid version inputs' USING ERRCODE='23514';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(p_agreement_id::text||':'||p_request_reference,0));
  SELECT jsonb_agg(jsonb_build_object('target_type',x.target_type,'target_id',x.target_id,'action',x.action)
                   ORDER BY x.target_type,x.target_id,x.action) INTO norm_scopes
  FROM jsonb_to_recordset(p_scopes) AS x(target_type text,target_id uuid,action text);
  SELECT * INTO v FROM agri_tech_lab.sharing_agreement_versions
  WHERE agreement_id=p_agreement_id AND request_reference=p_request_reference;
  IF FOUND THEN
    IF v.terms_snapshot->'terms' IS DISTINCT FROM p_terms OR
       (v.terms_snapshot->>'valid_from')::timestamptz IS DISTINCT FROM p_valid_from OR
       (v.terms_snapshot->>'valid_until')::timestamptz IS DISTINCT FROM p_valid_until OR
       v.terms_snapshot->'scopes' IS DISTINCT FROM norm_scopes THEN
      RAISE EXCEPTION 'Idempotency reference was already used with different version inputs' USING ERRCODE='23505';
    END IF;
    RETURN v.id;
  END IF;
  RETURN agri_tech_lab._publish_sharing_agreement_version_impl(p_agreement_id,p_valid_from,p_valid_until,p_terms,p_scopes,p_request_reference);
END
$function$
```

### `agri_tech_lab.record_authorization_decision(agri_tech_lab.authorization_request)`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.record_authorization_decision(p_request agri_tech_lab.authorization_request)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_decision jsonb; v_id uuid;
BEGIN
  IF p_request.request_id IS NULL THEN RAISE EXCEPTION 'request_id is required' USING ERRCODE='22023'; END IF;
  v_decision:=agri_tech_lab.evaluate_authorization(p_request);
  INSERT INTO agri_tech_lab.authorization_decisions
    (request_id,actor_auth_user_id,actor_profile_id,entity_id,subject_type,subject_id,requested_permission,action,purpose,
     allowed,reason_code,policy_version,evaluated_at,decision_evidence)
  VALUES(p_request.request_id,(v_decision->>'actor_auth_user_id')::uuid,(v_decision->>'actor_profile_id')::uuid,
    (v_decision->>'entity_id')::uuid,coalesce(p_request.subject_type,'<missing>'),p_request.subject_id,
    coalesce(p_request.requested_permission,'<missing>'),coalesce(p_request.action,'<missing>'),coalesce(p_request.purpose,'<missing>'),
    coalesce((v_decision->>'allow')::boolean,false),coalesce(v_decision->>'reason_code','EVALUATION_ERROR'),
    coalesce(v_decision->>'policy_version','A2.7-v1'),coalesce((v_decision->>'evaluated_at')::timestamptz,clock_timestamp()),v_decision)
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$function$
```

### `agri_tech_lab.record_role_assignment_event()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.record_role_assignment_event()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_actor_profile_id uuid;
BEGIN
  SELECT p.id
    INTO v_actor_profile_id
  FROM users.profiles AS p
  WHERE p.auth_user_id = auth.uid()
    AND p.is_active IS TRUE
    AND p.account_status = 'active'
    AND p.deleted_at IS NULL;

  IF v_actor_profile_id IS NULL THEN
    RAISE EXCEPTION 'Lifecycle event requires an authenticated active profile'
      USING ERRCODE = '42501';
  END IF;

  IF TG_OP = 'INSERT' THEN
    INSERT INTO agri_tech_lab.role_assignment_events
      (assignment_id, actor_profile_id, action, previous_state, new_state, evidence, row_version)
    VALUES
      (NEW.id, v_actor_profile_id, 'created', NULL, to_jsonb(NEW), '{}'::jsonb, NEW.row_version);
    RETURN NEW;
  END IF;

  INSERT INTO agri_tech_lab.role_assignment_events
    (assignment_id, actor_profile_id, action, previous_state, new_state, evidence, row_version)
  VALUES
    (NEW.id, v_actor_profile_id, 'status_changed', to_jsonb(OLD), to_jsonb(NEW), '{}'::jsonb, NEW.row_version);
  RETURN NEW;
END;
$function$
```

### `agri_tech_lab.reject_authority_scope_mutation()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.reject_authority_scope_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  RAISE EXCEPTION 'Direct authority action scopes are immutable and append-only'
    USING ERRCODE = '42501';
END;
$function$
```

### `agri_tech_lab.reject_authorization_decision_mutation()`

- Owner: `postgres`
- SECURITY DEFINER: `false`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.reject_authorization_decision_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
  RAISE EXCEPTION 'Authorization decisions are append-only' USING ERRCODE='55000';
END;
$function$
```

### `agri_tech_lab.reject_dataset_governance_history_mutation()`

- Owner: `postgres`
- SECURITY DEFINER: `false`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=pg_catalog"]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.reject_dataset_governance_history_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$ BEGIN RAISE EXCEPTION 'Governance history is append-only' USING ERRCODE='55000'; END;$function$
```

### `agri_tech_lab.reject_dataset_registry_delete()`

- Owner: `postgres`
- SECURITY DEFINER: `false`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.reject_dataset_registry_delete()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
  RAISE EXCEPTION 'Dataset registry history cannot be deleted; use controlled lifecycle states' USING ERRCODE = '55000';
END;
$function$
```

### `agri_tech_lab.reject_dataset_retention_delete()`

- Owner: `postgres`
- SECURITY DEFINER: `false`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.reject_dataset_retention_delete()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
  RAISE EXCEPTION 'Retention and legal-hold history cannot be deleted' USING ERRCODE = '55000';
END;
$function$
```

### `agri_tech_lab.reject_direct_authority_delete()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.reject_direct_authority_delete()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  IF OLD.authority_role = 'direct_authority' THEN
    RAISE EXCEPTION 'Direct authority history cannot be deleted; revoke it instead'
      USING ERRCODE = '42501';
  END IF;
  RETURN OLD;
END;
$function$
```

### `agri_tech_lab.reject_role_assignment_event_mutation()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.reject_role_assignment_event_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  RAISE EXCEPTION 'Agritech role assignment events are append-only'
    USING ERRCODE = '42501';
END;
$function$
```

### `agri_tech_lab.reject_sharing_history_mutation()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `default`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.reject_sharing_history_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  RAISE EXCEPTION 'Sharing agreement history and scopes are immutable' USING ERRCODE = '42501';
END
$function$
```

### `agri_tech_lab.resume_sharing_agreement_version(uuid,text)`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres,authenticated=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.resume_sharing_agreement_version(p_version_id uuid, p_request_reference text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  SELECT agri_tech_lab._transition_sharing_version(p_version_id,'active','{}'::jsonb,p_request_reference)
$function$
```

### `agri_tech_lab.revoke_sharing_agreement_version(uuid,jsonb,text)`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres,authenticated=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.revoke_sharing_agreement_version(p_version_id uuid, p_evidence jsonb, p_request_reference text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  SELECT agri_tech_lab._transition_sharing_version(p_version_id,'revoked',p_evidence,p_request_reference)
$function$
```

### `agri_tech_lab.set_updated_at()`

- Owner: `postgres`
- SECURITY DEFINER: `false`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=pg_catalog"]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.set_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
  NEW.updated_at := clock_timestamp();
  RETURN NEW;
END;
$function$
```

### `agri_tech_lab.sharing_agreement_version_is_effective(uuid)`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.sharing_agreement_version_is_effective(p_version_id uuid)
 RETURNS boolean
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  SELECT v.status = 'active'
    AND v.valid_from <= clock_timestamp()
    AND (v.valid_until IS NULL OR v.valid_until > clock_timestamp())
    AND e.is_active IS TRUE AND r.is_active IS TRUE
    AND (SELECT count(*) FROM agri_tech_lab.sharing_agreement_acceptances AS x
         WHERE x.version_id = v.id AND x.terms_hash = v.terms_hash
           AND x.represented_entity_id IN (a.granting_entity_id, a.receiving_entity_id)) = 2
    AND NOT EXISTS (
      SELECT 1 FROM agri_tech_lab.sharing_agreement_acceptances AS x
      LEFT JOIN core.entities AS represented ON represented.id = x.represented_entity_id
      LEFT JOIN users.profiles AS p ON p.id = x.signatory_profile_id
      LEFT JOIN core.entity_members AS m
        ON m.entity_id = x.represented_entity_id AND m.profile_id = x.signatory_profile_id
      WHERE x.version_id = v.id AND (
        x.terms_hash IS DISTINCT FROM v.terms_hash
        OR x.represented_entity_id NOT IN (a.granting_entity_id, a.receiving_entity_id)
        OR represented.owner_id IS DISTINCT FROM x.signatory_profile_id
        OR represented.is_active IS DISTINCT FROM TRUE
        OR p.is_active IS DISTINCT FROM TRUE
        OR p.account_status IS DISTINCT FROM 'active'
        OR p.deleted_at IS NOT NULL
        OR m.is_active IS DISTINCT FROM TRUE
        OR m.membership_status IS DISTINCT FROM 'active'
      )
    )
    AND NOT EXISTS (
      SELECT 1 FROM agri_tech_lab.sharing_agreement_version_scopes AS s
      WHERE s.version_id = v.id AND (
        (s.device_id IS NOT NULL AND NOT EXISTS (
          SELECT 1 FROM agri_tech_lab.device_registry AS d
          WHERE d.id = s.device_id AND d.owner_entity_id = a.granting_entity_id AND d.lifecycle_status = 'active'
        ))
        OR
        (s.resource_id IS NOT NULL AND NOT EXISTS (
          SELECT 1 FROM agri_tech_lab.resource_registry AS rr
          WHERE rr.id = s.resource_id AND rr.owner_entity_id = a.granting_entity_id AND rr.lifecycle_status = 'active'
        ))
      )
    )
  FROM agri_tech_lab.sharing_agreement_versions AS v
  JOIN agri_tech_lab.sharing_agreements AS a ON a.id = v.agreement_id
  JOIN core.entities AS e ON e.id = a.granting_entity_id
  JOIN core.entities AS r ON r.id = a.receiving_entity_id
  WHERE v.id = p_version_id
$function$
```

### `agri_tech_lab.suspend_sharing_agreement_version(uuid,jsonb,text)`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `{postgres=X/postgres,authenticated=X/postgres}`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.suspend_sharing_agreement_version(p_version_id uuid, p_evidence jsonb, p_request_reference text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  SELECT agri_tech_lab._transition_sharing_version(p_version_id,'suspended',p_evidence,p_request_reference)
$function$
```

### `agri_tech_lab.sync_sharing_agreement_summary()`

- Owner: `postgres`
- SECURITY DEFINER: `true`
- ACL: `default`
- Function configuration: `["search_path=\"\""]`

```sql
CREATE OR REPLACE FUNCTION agri_tech_lab.sync_sharing_agreement_summary()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  UPDATE agri_tech_lab.sharing_agreements a
  SET agreement_status=NEW.status, valid_from=NEW.valid_from, valid_until=NEW.valid_until,
      revoked_at=CASE WHEN NEW.status='revoked' THEN NEW.revoked_at ELSE NULL END
  WHERE a.id=NEW.agreement_id;
  RETURN NEW;
END
$function$
```

## Trigger definitions

### `audit_events.audit_events_immutable`

- Function: `agri_tech_lab.prevent_audit_event_mutation()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER audit_events_immutable BEFORE DELETE OR UPDATE ON agri_tech_lab.audit_events FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.prevent_audit_event_mutation();
```

### `authority_assignment_scopes.authority_assignment_scopes_append_only`

- Function: `agri_tech_lab.reject_authority_scope_mutation()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER authority_assignment_scopes_append_only BEFORE DELETE OR UPDATE ON agri_tech_lab.authority_assignment_scopes FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_authority_scope_mutation();
```

### `authority_assignment_scopes.authority_assignment_scopes_audit`

- Function: `agri_tech_lab.capture_authority_scope_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER authority_assignment_scopes_audit AFTER INSERT ON agri_tech_lab.authority_assignment_scopes FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_authority_scope_audit();
```

### `authority_assignment_scopes.authority_assignment_scopes_guard`

- Function: `agri_tech_lab.guard_authority_assignment_scope()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER authority_assignment_scopes_guard BEFORE INSERT OR DELETE OR UPDATE ON agri_tech_lab.authority_assignment_scopes FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_authority_assignment_scope();
```

### `authority_assignments.authority_assignments_audit`

- Function: `agri_tech_lab.capture_foundation_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER authority_assignments_audit AFTER INSERT OR UPDATE ON agri_tech_lab.authority_assignments FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_foundation_audit();
```

### `authority_assignments.authority_assignments_direct_guard`

- Function: `agri_tech_lab.guard_direct_authority_assignment()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER authority_assignments_direct_guard BEFORE INSERT OR UPDATE ON agri_tech_lab.authority_assignments FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_direct_authority_assignment();
```

### `authority_assignments.authority_assignments_direct_no_delete`

- Function: `agri_tech_lab.reject_direct_authority_delete()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER authority_assignments_direct_no_delete BEFORE DELETE ON agri_tech_lab.authority_assignments FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_direct_authority_delete();
```

### `authority_assignments.authority_assignments_scope_population`

- Function: `agri_tech_lab.populate_authority_assignment_scopes()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER authority_assignments_scope_population AFTER INSERT ON agri_tech_lab.authority_assignments FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.populate_authority_assignment_scopes();
```

### `authority_assignments.authority_assignments_updated_at`

- Function: `agri_tech_lab.set_updated_at()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER authority_assignments_updated_at BEFORE UPDATE ON agri_tech_lab.authority_assignments FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.set_updated_at();
```

### `authorization_decisions.authorization_decisions_append_only`

- Function: `agri_tech_lab.reject_authorization_decision_mutation()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER authorization_decisions_append_only BEFORE DELETE OR UPDATE OR TRUNCATE ON agri_tech_lab.authorization_decisions FOR EACH STATEMENT EXECUTE FUNCTION agri_tech_lab.reject_authorization_decision_mutation();
```

### `capability_versions.capability_versions_audit`

- Function: `agri_tech_lab.capture_foundation_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER capability_versions_audit AFTER INSERT OR UPDATE ON agri_tech_lab.capability_versions FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_foundation_audit();
```

### `capability_versions.capability_versions_published_immutable`

- Function: `agri_tech_lab.protect_published_capability_version()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER capability_versions_published_immutable BEFORE DELETE OR UPDATE ON agri_tech_lab.capability_versions FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.protect_published_capability_version();
```

### `data_stewardship_links.data_stewardship_links_audit`

- Function: `agri_tech_lab.capture_foundation_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER data_stewardship_links_audit AFTER INSERT OR UPDATE ON agri_tech_lab.data_stewardship_links FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_foundation_audit();
```

### `data_stewardship_links.dataset_stewardship_guard`

- Function: `agri_tech_lab.guard_dataset_stewardship_mutation()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER dataset_stewardship_guard BEFORE DELETE OR UPDATE ON agri_tech_lab.data_stewardship_links FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_dataset_stewardship_mutation();
```

### `dataset_access_grants.dataset_access_grant_agreement_integrity`

- Function: `agri_tech_lab.guard_dataset_access_grant_agreement_integrity()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER dataset_access_grant_agreement_integrity BEFORE INSERT ON agri_tech_lab.dataset_access_grants FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_dataset_access_grant_agreement_integrity();
```

### `dataset_access_grants.dataset_access_grant_guard`

- Function: `agri_tech_lab.guard_dataset_access_grant()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER dataset_access_grant_guard BEFORE INSERT OR UPDATE ON agri_tech_lab.dataset_access_grants FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_dataset_access_grant();
```

### `dataset_access_grants.dataset_access_grant_no_delete`

- Function: `agri_tech_lab.reject_dataset_governance_history_mutation()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER dataset_access_grant_no_delete BEFORE DELETE ON agri_tech_lab.dataset_access_grants FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_dataset_governance_history_mutation();
```

### `dataset_access_grants.dataset_grant_audit`

- Function: `agri_tech_lab.capture_dataset_governance_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER dataset_grant_audit AFTER INSERT OR UPDATE ON agri_tech_lab.dataset_access_grants FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_dataset_governance_audit();
```

### `dataset_agreement_version_scopes.dataset_agreement_scope_guard`

- Function: `agri_tech_lab.guard_dataset_agreement_scope_insert()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER dataset_agreement_scope_guard BEFORE INSERT ON agri_tech_lab.dataset_agreement_version_scopes FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_dataset_agreement_scope_insert();
```

### `dataset_agreement_version_scopes.dataset_agreement_scope_immutable`

- Function: `agri_tech_lab.reject_dataset_governance_history_mutation()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER dataset_agreement_scope_immutable BEFORE DELETE OR UPDATE ON agri_tech_lab.dataset_agreement_version_scopes FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_dataset_governance_history_mutation();
```

### `dataset_agreement_version_scopes.dataset_scope_audit`

- Function: `agri_tech_lab.capture_dataset_governance_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER dataset_scope_audit AFTER INSERT OR UPDATE ON agri_tech_lab.dataset_agreement_version_scopes FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_dataset_governance_audit();
```

### `dataset_classification_catalog.dataset_classification_catalog_audit`

- Function: `agri_tech_lab.capture_dataset_classification_catalog_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER dataset_classification_catalog_audit AFTER UPDATE ON agri_tech_lab.dataset_classification_catalog FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_dataset_classification_catalog_audit();
```

### `dataset_classification_catalog.dataset_classification_catalog_guard`

- Function: `agri_tech_lab.guard_dataset_classification_catalog()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER dataset_classification_catalog_guard BEFORE INSERT OR DELETE OR UPDATE ON agri_tech_lab.dataset_classification_catalog FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_dataset_classification_catalog();
```

### `dataset_classification_catalog_audit.dataset_classification_catalog_audit_immutable`

- Function: `agri_tech_lab.prevent_classification_audit_mutation()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER dataset_classification_catalog_audit_immutable BEFORE DELETE OR UPDATE ON agri_tech_lab.dataset_classification_catalog_audit FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.prevent_classification_audit_mutation();
```

### `dataset_data_rights_assertions.dataset_rights_assertion_guard`

- Function: `agri_tech_lab.guard_dataset_rights_assertion()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER dataset_rights_assertion_guard BEFORE INSERT OR DELETE OR UPDATE ON agri_tech_lab.dataset_data_rights_assertions FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_dataset_rights_assertion();
```

### `dataset_data_rights_assertions.dataset_rights_audit`

- Function: `agri_tech_lab.capture_dataset_governance_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER dataset_rights_audit AFTER INSERT OR UPDATE ON agri_tech_lab.dataset_data_rights_assertions FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_dataset_governance_audit();
```

### `dataset_deletion_requests.dataset_deletion_audit`

- Function: `agri_tech_lab.capture_dataset_governance_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER dataset_deletion_audit AFTER INSERT OR UPDATE ON agri_tech_lab.dataset_deletion_requests FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_dataset_governance_audit();
```

### `dataset_deletion_requests.dataset_deletion_guard`

- Function: `agri_tech_lab.guard_dataset_deletion_request()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER dataset_deletion_guard BEFORE INSERT OR UPDATE ON agri_tech_lab.dataset_deletion_requests FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_dataset_deletion_request();
```

### `dataset_deletion_requests.dataset_deletion_lifecycle_guard`

- Function: `agri_tech_lab.guard_dataset_deletion_request_lifecycle()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER dataset_deletion_lifecycle_guard BEFORE INSERT OR UPDATE ON agri_tech_lab.dataset_deletion_requests FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_dataset_deletion_request_lifecycle();
```

### `dataset_deletion_requests.dataset_deletion_no_delete`

- Function: `agri_tech_lab.reject_dataset_governance_history_mutation()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER dataset_deletion_no_delete BEFORE DELETE ON agri_tech_lab.dataset_deletion_requests FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_dataset_governance_history_mutation();
```

### `dataset_provenance_references.dataset_provenance_audit`

- Function: `agri_tech_lab.capture_dataset_governance_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER dataset_provenance_audit AFTER INSERT OR UPDATE ON agri_tech_lab.dataset_provenance_references FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_dataset_governance_audit();
```

### `dataset_provenance_references.dataset_provenance_immutable`

- Function: `agri_tech_lab.prevent_dataset_governance_history_mutation()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER dataset_provenance_immutable BEFORE DELETE OR UPDATE ON agri_tech_lab.dataset_provenance_references FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.prevent_dataset_governance_history_mutation();
```

### `dataset_registry.dataset_registry_audit`

- Function: `agri_tech_lab.capture_dataset_governance_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER dataset_registry_audit AFTER INSERT OR UPDATE ON agri_tech_lab.dataset_registry FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_dataset_governance_audit();
```

### `dataset_registry.dataset_registry_classification_guard`

- Function: `agri_tech_lab.guard_dataset_classification_change()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER dataset_registry_classification_guard BEFORE UPDATE ON agri_tech_lab.dataset_registry FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_dataset_classification_change();
```

### `dataset_registry.dataset_registry_no_delete`

- Function: `agri_tech_lab.reject_dataset_registry_delete()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER dataset_registry_no_delete BEFORE DELETE ON agri_tech_lab.dataset_registry FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_dataset_registry_delete();
```

### `dataset_retention_controls.dataset_retention_audit`

- Function: `agri_tech_lab.capture_dataset_governance_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER dataset_retention_audit AFTER INSERT OR UPDATE ON agri_tech_lab.dataset_retention_controls FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_dataset_governance_audit();
```

### `dataset_retention_controls.dataset_retention_guard`

- Function: `agri_tech_lab.guard_dataset_retention_control()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER dataset_retention_guard BEFORE INSERT OR UPDATE ON agri_tech_lab.dataset_retention_controls FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_dataset_retention_control();
```

### `dataset_retention_controls.dataset_retention_no_delete`

- Function: `agri_tech_lab.reject_dataset_retention_delete()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER dataset_retention_no_delete BEFORE DELETE ON agri_tech_lab.dataset_retention_controls FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_dataset_retention_delete();
```

### `device_capabilities.device_capabilities_audit`

- Function: `agri_tech_lab.capture_foundation_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER device_capabilities_audit AFTER INSERT OR UPDATE ON agri_tech_lab.device_capabilities FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_foundation_audit();
```

### `device_capabilities.device_capabilities_updated_at`

- Function: `agri_tech_lab.set_updated_at()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER device_capabilities_updated_at BEFORE UPDATE ON agri_tech_lab.device_capabilities FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.set_updated_at();
```

### `device_identifiers.device_identifiers_audit`

- Function: `agri_tech_lab.capture_foundation_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER device_identifiers_audit AFTER INSERT OR UPDATE ON agri_tech_lab.device_identifiers FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_foundation_audit();
```

### `device_registry.authority_assignments_invalidate_subject`

- Function: `agri_tech_lab.invalidate_direct_authority_after_change()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER authority_assignments_invalidate_subject AFTER UPDATE OF owner_entity_id, lifecycle_status, security_status ON agri_tech_lab.device_registry FOR EACH ROW WHEN (old.owner_entity_id IS DISTINCT FROM new.owner_entity_id OR old.lifecycle_status IS DISTINCT FROM new.lifecycle_status OR old.security_status IS DISTINCT FROM new.security_status) EXECUTE FUNCTION agri_tech_lab.invalidate_direct_authority_after_change();
```

### `device_registry.device_registry_audit`

- Function: `agri_tech_lab.capture_foundation_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER device_registry_audit AFTER INSERT OR UPDATE ON agri_tech_lab.device_registry FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_foundation_audit();
```

### `device_registry.device_registry_identity_immutable`

- Function: `agri_tech_lab.protect_device_identity()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER device_registry_identity_immutable BEFORE UPDATE ON agri_tech_lab.device_registry FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.protect_device_identity();
```

### `device_registry.device_registry_updated_at`

- Function: `agri_tech_lab.set_updated_at()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER device_registry_updated_at BEFORE UPDATE ON agri_tech_lab.device_registry FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.set_updated_at();
```

### `device_resource_links.device_resource_links_audit`

- Function: `agri_tech_lab.capture_foundation_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER device_resource_links_audit AFTER INSERT OR UPDATE ON agri_tech_lab.device_resource_links FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_foundation_audit();
```

### `installation_episodes.installation_episodes_audit`

- Function: `agri_tech_lab.capture_foundation_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER installation_episodes_audit AFTER INSERT OR UPDATE ON agri_tech_lab.installation_episodes FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_foundation_audit();
```

### `installation_episodes.installation_episodes_closed_immutable`

- Function: `agri_tech_lab.protect_closed_installation()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER installation_episodes_closed_immutable BEFORE UPDATE ON agri_tech_lab.installation_episodes FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.protect_closed_installation();
```

### `installation_episodes.installation_episodes_updated_at`

- Function: `agri_tech_lab.set_updated_at()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER installation_episodes_updated_at BEFORE UPDATE ON agri_tech_lab.installation_episodes FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.set_updated_at();
```

### `location_canonical_links.location_canonical_links_audit`

- Function: `agri_tech_lab.capture_foundation_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER location_canonical_links_audit AFTER INSERT OR UPDATE ON agri_tech_lab.location_canonical_links FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_foundation_audit();
```

### `operational_locations.operational_locations_audit`

- Function: `agri_tech_lab.capture_foundation_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER operational_locations_audit AFTER INSERT OR UPDATE ON agri_tech_lab.operational_locations FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_foundation_audit();
```

### `operational_locations.operational_locations_updated_at`

- Function: `agri_tech_lab.set_updated_at()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER operational_locations_updated_at BEFORE UPDATE ON agri_tech_lab.operational_locations FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.set_updated_at();
```

### `resource_canonical_links.resource_canonical_links_audit`

- Function: `agri_tech_lab.capture_foundation_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER resource_canonical_links_audit AFTER INSERT OR UPDATE ON agri_tech_lab.resource_canonical_links FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_foundation_audit();
```

### `resource_registry.authority_assignments_invalidate_resource`

- Function: `agri_tech_lab.invalidate_direct_authority_after_change()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER authority_assignments_invalidate_resource AFTER UPDATE OF owner_entity_id, lifecycle_status ON agri_tech_lab.resource_registry FOR EACH ROW WHEN (old.owner_entity_id IS DISTINCT FROM new.owner_entity_id OR old.lifecycle_status IS DISTINCT FROM new.lifecycle_status) EXECUTE FUNCTION agri_tech_lab.invalidate_direct_authority_after_change();
```

### `resource_registry.resource_registry_audit`

- Function: `agri_tech_lab.capture_foundation_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER resource_registry_audit AFTER INSERT OR UPDATE ON agri_tech_lab.resource_registry FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_foundation_audit();
```

### `resource_registry.resource_registry_updated_at`

- Function: `agri_tech_lab.set_updated_at()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER resource_registry_updated_at BEFORE UPDATE ON agri_tech_lab.resource_registry FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.set_updated_at();
```

### `resource_relations.resource_relations_audit`

- Function: `agri_tech_lab.capture_foundation_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER resource_relations_audit AFTER INSERT OR UPDATE ON agri_tech_lab.resource_relations FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_foundation_audit();
```

### `role_assignment_events.role_assignment_events_append_only`

- Function: `agri_tech_lab.reject_role_assignment_event_mutation()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER role_assignment_events_append_only BEFORE DELETE OR UPDATE ON agri_tech_lab.role_assignment_events FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_role_assignment_event_mutation();
```

### `role_assignments.authority_assignments_invalidate_grantor_role`

- Function: `agri_tech_lab.invalidate_direct_authority_after_change()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER authority_assignments_invalidate_grantor_role AFTER UPDATE ON agri_tech_lab.role_assignments FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.invalidate_direct_authority_after_change();
```

### `role_assignments.role_assignments_current_issuer`

- Function: `agri_tech_lab.guard_role_assignment_current_issuer()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER role_assignments_current_issuer BEFORE UPDATE ON agri_tech_lab.role_assignments FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_role_assignment_current_issuer();
```

### `role_assignments.role_assignments_event_append`

- Function: `agri_tech_lab.record_role_assignment_event()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER role_assignments_event_append AFTER INSERT OR UPDATE ON agri_tech_lab.role_assignments FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.record_role_assignment_event();
```

### `role_assignments.role_assignments_guard`

- Function: `agri_tech_lab.guard_role_assignment()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER role_assignments_guard BEFORE INSERT OR UPDATE ON agri_tech_lab.role_assignments FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_role_assignment();
```

### `role_assignments.role_assignments_terms_immutable`

- Function: `agri_tech_lab.guard_role_assignment_terms()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER role_assignments_terms_immutable BEFORE UPDATE ON agri_tech_lab.role_assignments FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_role_assignment_terms();
```

### `sharing_agreement_acceptances.sharing_acceptances_immutable`

- Function: `agri_tech_lab.reject_sharing_history_mutation()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER sharing_acceptances_immutable BEFORE DELETE OR UPDATE ON agri_tech_lab.sharing_agreement_acceptances FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_sharing_history_mutation();
```

### `sharing_agreement_events.sharing_events_immutable`

- Function: `agri_tech_lab.reject_sharing_history_mutation()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER sharing_events_immutable BEFORE DELETE OR UPDATE ON agri_tech_lab.sharing_agreement_events FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_sharing_history_mutation();
```

### `sharing_agreement_scopes.sharing_agreement_scopes_audit`

- Function: `agri_tech_lab.capture_foundation_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER sharing_agreement_scopes_audit AFTER INSERT OR UPDATE ON agri_tech_lab.sharing_agreement_scopes FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_foundation_audit();
```

### `sharing_agreement_version_scopes.sharing_scopes_guard_insert`

- Function: `agri_tech_lab.guard_sharing_version_scope_insert()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER sharing_scopes_guard_insert BEFORE INSERT ON agri_tech_lab.sharing_agreement_version_scopes FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_sharing_version_scope_insert();
```

### `sharing_agreement_version_scopes.sharing_scopes_immutable`

- Function: `agri_tech_lab.reject_sharing_history_mutation()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER sharing_scopes_immutable BEFORE DELETE OR UPDATE ON agri_tech_lab.sharing_agreement_version_scopes FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_sharing_history_mutation();
```

### `sharing_agreement_versions.sharing_agreement_activation_guard`

- Function: `agri_tech_lab.guard_sharing_version_activation()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER sharing_agreement_activation_guard BEFORE UPDATE OF status ON agri_tech_lab.sharing_agreement_versions FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_sharing_version_activation();
```

### `sharing_agreement_versions.sharing_agreement_version_summary`

- Function: `agri_tech_lab.sync_sharing_agreement_summary()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER sharing_agreement_version_summary AFTER INSERT OR UPDATE OF status, valid_from, valid_until, revoked_at ON agri_tech_lab.sharing_agreement_versions FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.sync_sharing_agreement_summary();
```

### `sharing_agreement_versions.sharing_versions_guard_update`

- Function: `agri_tech_lab.guard_sharing_version_update()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER sharing_versions_guard_update BEFORE UPDATE ON agri_tech_lab.sharing_agreement_versions FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_sharing_version_update();
```

### `sharing_agreement_versions.sharing_versions_no_delete`

- Function: `agri_tech_lab.reject_sharing_history_mutation()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER sharing_versions_no_delete BEFORE DELETE ON agri_tech_lab.sharing_agreement_versions FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.reject_sharing_history_mutation();
```

### `sharing_agreements.sharing_agreements_audit`

- Function: `agri_tech_lab.capture_foundation_audit()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER sharing_agreements_audit AFTER INSERT OR UPDATE ON agri_tech_lab.sharing_agreements FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.capture_foundation_audit();
```

### `sharing_agreements.sharing_agreements_identity_guard`

- Function: `agri_tech_lab.guard_sharing_agreement_identity()`
- SECURITY DEFINER function: `true`

```sql
CREATE TRIGGER sharing_agreements_identity_guard BEFORE DELETE OR UPDATE ON agri_tech_lab.sharing_agreements FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.guard_sharing_agreement_identity();
```

### `sharing_agreements.sharing_agreements_updated_at`

- Function: `agri_tech_lab.set_updated_at()`
- SECURITY DEFINER function: `false`

```sql
CREATE TRIGGER sharing_agreements_updated_at BEFORE UPDATE ON agri_tech_lab.sharing_agreements FOR EACH ROW EXECUTE FUNCTION agri_tech_lab.set_updated_at();
```
