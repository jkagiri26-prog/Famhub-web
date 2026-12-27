-- A3.1: publish dataset scopes through the established bilateral sharing workflow.
-- Dataset scopes are stored separately from device/resource scopes and remain bound
-- to the immutable version terms snapshot. Rights are checked at publication and
-- rechecked immediately before bilateral acceptance activates the version.

DO $precondition$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_constraintdef(c.oid)
    INTO v_definition
  FROM pg_constraint c
  WHERE c.conrelid='agri_tech_lab.dataset_agreement_version_scopes'::regclass
    AND c.conname='dataset_agreement_version_scopes_action_check'
    AND c.contype='c';

  IF v_definition IS NULL OR strpos(v_definition,'request_deletion')=0 THEN
    RAISE EXCEPTION 'Apply the dataset request_deletion scope constraint migration first';
  END IF;
END;
$precondition$;

CREATE OR REPLACE FUNCTION agri_tech_lab._publish_sharing_agreement_version_impl(
  p_agreement_id uuid,
  p_valid_from timestamp with time zone,
  p_valid_until timestamp with time zone,
  p_terms jsonb,
  p_scopes jsonb,
  p_request_reference text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=''
AS $function$
DECLARE
  v_agreement agri_tech_lab.sharing_agreements%ROWTYPE;
  v_dataset agri_tech_lab.dataset_registry%ROWTYPE;
  v_actor uuid;
  v_version uuid;
  v_previous agri_tech_lab.sharing_agreement_versions%ROWTYPE;
  v_number integer;
  v_scope record;
  v_scopes jsonb := '[]'::jsonb;
  v_snapshot jsonb;
  v_hash text;
BEGIN
  SELECT * INTO v_agreement
  FROM agri_tech_lab.sharing_agreements
  WHERE id=p_agreement_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Agreement not found' USING ERRCODE='23503';
  END IF;

  v_actor:=agri_tech_lab.assert_sharing_signatory(v_agreement.granting_entity_id);

  IF p_valid_from IS NULL
     OR (p_valid_until IS NOT NULL AND p_valid_until<=p_valid_from)
     OR jsonb_typeof(p_terms) IS DISTINCT FROM 'object'
     OR jsonb_typeof(p_scopes) IS DISTINCT FROM 'array'
     OR p_request_reference IS NULL
     OR btrim(p_request_reference)='' THEN
    RAISE EXCEPTION 'Version requires object terms, nonempty typed scopes, valid dates, and request reference'
      USING ERRCODE='23514';
  END IF;

  IF jsonb_array_length(p_scopes)=0 THEN
    RAISE EXCEPTION 'Version requires object terms, nonempty typed scopes, valid dates, and request reference'
      USING ERRCODE='23514';
  END IF;

  SELECT * INTO v_previous
  FROM agri_tech_lab.sharing_agreement_versions
  WHERE agreement_id=p_agreement_id
  ORDER BY version_number DESC
  LIMIT 1
  FOR UPDATE;

  IF FOUND THEN
    IF v_previous.status IN ('pending_acceptance','active','suspended') THEN
      UPDATE agri_tech_lab.sharing_agreement_versions
      SET status='superseded',
          superseded_at=clock_timestamp(),
          supersession_evidence=jsonb_build_object('reason','new_version_published'),
          row_version=row_version+1
      WHERE id=v_previous.id;

      INSERT INTO agri_tech_lab.sharing_agreement_events
        (agreement_id,version_id,actor_profile_id,represented_entity_id,event_type,
         previous_state,new_state,terms_hash,authority_evidence,request_reference)
      VALUES
        (p_agreement_id,v_previous.id,v_actor,v_agreement.granting_entity_id,
         'superseded',v_previous.status,'superseded',v_previous.terms_hash,
         jsonb_build_object('ownership_rule','granting_entity_owns_exact_subjects'),
         p_request_reference);
    END IF;

    v_number:=v_previous.version_number+1;
  ELSE
    v_number:=1;
  END IF;

  FOR v_scope IN
    SELECT x.target_type,x.target_id,x.action
    FROM jsonb_to_recordset(p_scopes) AS x(target_type text,target_id uuid,action text)
    ORDER BY x.target_type,x.target_id,x.action
  LOOP
    IF v_scope.target_type='dataset' THEN
      IF v_scope.action NOT IN (
        'view_metadata','view_data','analyze','export','request_deletion'
      ) THEN
        RAISE EXCEPTION 'Unsupported dataset sharing action'
          USING ERRCODE='23514';
      END IF;

      SELECT * INTO v_dataset
      FROM agri_tech_lab.dataset_registry d
      WHERE d.id=v_scope.target_id
      FOR SHARE;

      IF NOT FOUND
         OR v_dataset.classification_key IS NULL
         OR v_dataset.lifecycle_status IS NULL
         OR v_dataset.lifecycle_status NOT IN ('registered','active')
         OR v_dataset.rights_status IS DISTINCT FROM 'verified'
         OR v_dataset.rights_holder_entity_id IS DISTINCT FROM v_agreement.granting_entity_id THEN
        RAISE EXCEPTION 'Dataset scope requires an active classified dataset with verified rights held by the granting Entity'
          USING ERRCODE='42501';
      END IF;
    ELSIF v_scope.target_type IN ('device','resource')
       AND v_scope.action IN ('view','use','schedule','maintain')
       AND agri_tech_lab.assert_sharing_subject_owner(
         v_scope.target_type,v_scope.target_id,v_agreement.granting_entity_id
       ) THEN
      NULL;
    ELSE
      RAISE EXCEPTION 'Scope must identify an exactly owned active dataset, device, or resource with a supported action'
        USING ERRCODE='42501';
    END IF;

    v_scopes:=v_scopes||jsonb_build_array(jsonb_build_object(
      'target_type',v_scope.target_type,
      'target_id',v_scope.target_id,
      'action',v_scope.action
    ));
  END LOOP;

  IF jsonb_array_length(v_scopes)<>jsonb_array_length(p_scopes) THEN
    RAISE EXCEPTION 'Each scope must contain target_type, target_id and action'
      USING ERRCODE='23514';
  END IF;

  v_snapshot:=jsonb_build_object(
    'agreement_id',p_agreement_id,
    'version_number',v_number,
    'granting_entity_id',v_agreement.granting_entity_id,
    'receiving_entity_id',v_agreement.receiving_entity_id,
    'valid_from',p_valid_from,
    'valid_until',p_valid_until,
    'terms',p_terms,
    'scopes',v_scopes
  );
  v_hash:=encode(
    extensions.digest(convert_to(v_snapshot::text,'UTF8'),'sha256'),
    'hex'
  );

  INSERT INTO agri_tech_lab.sharing_agreement_versions
    (agreement_id,version_number,previous_version_id,status,creator_profile_id,
     valid_from,valid_until,terms_snapshot,terms_hash,request_reference)
  VALUES
    (p_agreement_id,v_number,v_previous.id,'pending_acceptance',v_actor,
     p_valid_from,p_valid_until,v_snapshot,v_hash,p_request_reference)
  RETURNING id INTO v_version;

  FOR v_scope IN
    SELECT x.target_type,x.target_id,x.action
    FROM jsonb_to_recordset(v_scopes) AS x(target_type text,target_id uuid,action text)
  LOOP
    IF v_scope.target_type='dataset' THEN
      INSERT INTO agri_tech_lab.dataset_agreement_version_scopes
        (version_id,dataset_id,action)
      VALUES (v_version,v_scope.target_id,v_scope.action);
    ELSE
      INSERT INTO agri_tech_lab.sharing_agreement_version_scopes
        (version_id,device_id,resource_id,action)
      VALUES (
        v_version,
        CASE WHEN v_scope.target_type='device' THEN v_scope.target_id END,
        CASE WHEN v_scope.target_type='resource' THEN v_scope.target_id END,
        v_scope.action
      );
    END IF;
  END LOOP;

  INSERT INTO agri_tech_lab.sharing_agreement_events
    (agreement_id,version_id,actor_profile_id,represented_entity_id,event_type,
     previous_state,new_state,terms_hash,authority_evidence,request_reference)
  VALUES
    (p_agreement_id,v_version,v_actor,v_agreement.granting_entity_id,
     'version_published',NULL,'pending_acceptance',v_hash,
     jsonb_build_object(
       'authority_rule','granting_entity_owns_exact_scoped_subjects',
       'verified_subject_count',jsonb_array_length(v_scopes)
     ),
     p_request_reference);

  RETURN v_version;
END
$function$;

-- Replace the public wrapper so malformed JSON is rejected before idempotency.
CREATE OR REPLACE FUNCTION agri_tech_lab.publish_sharing_agreement_version(
  p_agreement_id uuid,
  p_valid_from timestamp with time zone,
  p_valid_until timestamp with time zone,
  p_terms jsonb,
  p_scopes jsonb,
  p_request_reference text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=''
AS $function$
DECLARE
  a agri_tech_lab.sharing_agreements%ROWTYPE;
  v agri_tech_lab.sharing_agreement_versions%ROWTYPE;
  norm_scopes jsonb;
  actor uuid;
BEGIN
  SELECT * INTO a
  FROM agri_tech_lab.sharing_agreements
  WHERE id=p_agreement_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Agreement not found' USING ERRCODE='23503';
  END IF;

  actor:=agri_tech_lab.assert_sharing_signatory(a.granting_entity_id);

  IF p_valid_from IS NULL
     OR (p_valid_until IS NOT NULL AND p_valid_until<=p_valid_from)
     OR jsonb_typeof(p_terms) IS DISTINCT FROM 'object'
     OR jsonb_typeof(p_scopes) IS DISTINCT FROM 'array'
     OR p_request_reference IS NULL
     OR btrim(p_request_reference)='' THEN
    RAISE EXCEPTION 'Invalid version inputs'
      USING ERRCODE='23514';
  END IF;

  IF jsonb_array_length(p_scopes)=0 THEN
    RAISE EXCEPTION 'Invalid version inputs'
      USING ERRCODE='23514';
  END IF;

  PERFORM pg_advisory_xact_lock(
    hashtextextended(p_agreement_id::text||':'||p_request_reference,0)
  );

  SELECT jsonb_agg(
    jsonb_build_object(
      'target_type',x.target_type,
      'target_id',x.target_id,
      'action',x.action
    )
    ORDER BY x.target_type,x.target_id,x.action
  )
  INTO norm_scopes
  FROM jsonb_to_recordset(p_scopes)
    AS x(target_type text,target_id uuid,action text);

  SELECT * INTO v
  FROM agri_tech_lab.sharing_agreement_versions
  WHERE agreement_id=p_agreement_id
    AND request_reference=p_request_reference;

  IF FOUND THEN
    IF v.terms_snapshot->'terms' IS DISTINCT FROM p_terms
       OR (v.terms_snapshot->>'valid_from')::timestamptz IS DISTINCT FROM p_valid_from
       OR (v.terms_snapshot->>'valid_until')::timestamptz IS DISTINCT FROM p_valid_until
       OR v.terms_snapshot->'scopes' IS DISTINCT FROM norm_scopes THEN
      RAISE EXCEPTION 'Idempotency reference was already used with different version inputs'
        USING ERRCODE='23505';
    END IF;
    RETURN v.id;
  END IF;

  RETURN agri_tech_lab._publish_sharing_agreement_version_impl(
    p_agreement_id,p_valid_from,p_valid_until,p_terms,p_scopes,p_request_reference
  );
END
$function$;

CREATE OR REPLACE FUNCTION agri_tech_lab.guard_sharing_version_activation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=''
AS $function$
DECLARE
  a agri_tech_lab.sharing_agreements%ROWTYPE;
  d agri_tech_lab.dataset_registry%ROWTYPE;
  s record;
BEGIN
  IF NEW.status='active' AND OLD.status IS DISTINCT FROM 'active' THEN
    IF NEW.valid_until IS NOT NULL AND NEW.valid_until<=clock_timestamp() THEN
      RAISE EXCEPTION 'An expired version cannot activate' USING ERRCODE='42501';
    END IF;

    SELECT * INTO a
    FROM agri_tech_lab.sharing_agreements
    WHERE id=NEW.agreement_id
    FOR SHARE;

    IF (SELECT count(*) FROM agri_tech_lab.sharing_agreement_acceptances x
        WHERE x.version_id=NEW.id
          AND x.terms_hash=NEW.terms_hash
          AND x.represented_entity_id IN (a.granting_entity_id,a.receiving_entity_id))<>2
       OR EXISTS (
         SELECT 1
         FROM agri_tech_lab.sharing_agreement_acceptances x
         LEFT JOIN core.entities e ON e.id=x.represented_entity_id
         LEFT JOIN users.profiles p ON p.id=x.signatory_profile_id
         LEFT JOIN core.entity_members m
           ON m.entity_id=x.represented_entity_id
          AND m.profile_id=x.signatory_profile_id
         WHERE x.version_id=NEW.id
           AND (
             x.terms_hash IS DISTINCT FROM NEW.terms_hash
             OR x.represented_entity_id NOT IN (a.granting_entity_id,a.receiving_entity_id)
             OR e.owner_id IS DISTINCT FROM x.signatory_profile_id
             OR e.is_active IS DISTINCT FROM TRUE
             OR p.auth_user_id IS NULL
             OR p.is_active IS DISTINCT FROM TRUE
             OR p.account_status IS DISTINCT FROM 'active'
             OR p.deleted_at IS NOT NULL
             OR m.is_active IS DISTINCT FROM TRUE
             OR m.membership_status IS DISTINCT FROM 'active'
           )
       ) THEN
      RAISE EXCEPTION 'Activation requires two current canonical-owner acceptances for the exact hash'
        USING ERRCODE='42501';
    END IF;

    FOR s IN
      SELECT device_id,resource_id
      FROM agri_tech_lab.sharing_agreement_version_scopes
      WHERE version_id=NEW.id
    LOOP
      IF s.device_id IS NOT NULL
         AND NOT agri_tech_lab.assert_sharing_subject_owner('device',s.device_id,a.granting_entity_id) THEN
        RAISE EXCEPTION 'Granting Entity no longer owns an active scoped device'
          USING ERRCODE='42501';
      ELSIF s.resource_id IS NOT NULL
         AND NOT agri_tech_lab.assert_sharing_subject_owner('resource',s.resource_id,a.granting_entity_id) THEN
        RAISE EXCEPTION 'Granting Entity no longer owns an active scoped resource'
          USING ERRCODE='42501';
      END IF;
    END LOOP;

    FOR s IN
      SELECT dataset_id
      FROM agri_tech_lab.dataset_agreement_version_scopes
      WHERE version_id=NEW.id
    LOOP
      SELECT * INTO d
      FROM agri_tech_lab.dataset_registry
      WHERE id=s.dataset_id
      FOR SHARE;

      IF NOT FOUND
         OR d.classification_key IS NULL
         OR d.lifecycle_status IS NULL
         OR d.lifecycle_status NOT IN ('registered','active')
         OR d.rights_status IS DISTINCT FROM 'verified'
         OR d.rights_holder_entity_id IS DISTINCT FROM a.granting_entity_id THEN
        RAISE EXCEPTION 'Dataset rights must remain verified and held by the granting Entity at agreement activation'
          USING ERRCODE='42501';
      END IF;
    END LOOP;
  END IF;

  RETURN NEW;
END
$function$;


-- Keep the shared effectiveness predicate aligned with the additional dataset
-- scope table. A dataset scope is ineffective if rights or lifecycle cease to
-- satisfy the exact granting-Entity authority recorded by the agreement.
CREATE OR REPLACE FUNCTION agri_tech_lab.sharing_agreement_version_is_effective(
  p_version_id uuid
)
RETURNS boolean
LANGUAGE sql
SECURITY DEFINER
SET search_path=''
AS $function$
  SELECT v.status='active'
    AND v.valid_from<=clock_timestamp()
    AND (v.valid_until IS NULL OR v.valid_until>clock_timestamp())
    AND e.is_active IS TRUE
    AND r.is_active IS TRUE
    AND (
      SELECT count(*)
      FROM agri_tech_lab.sharing_agreement_acceptances AS x
      WHERE x.version_id=v.id
        AND x.terms_hash=v.terms_hash
        AND x.represented_entity_id IN (a.granting_entity_id,a.receiving_entity_id)
    )=2
    AND NOT EXISTS (
      SELECT 1
      FROM agri_tech_lab.sharing_agreement_acceptances AS x
      LEFT JOIN core.entities AS represented ON represented.id=x.represented_entity_id
      LEFT JOIN users.profiles AS p ON p.id=x.signatory_profile_id
      LEFT JOIN core.entity_members AS m
        ON m.entity_id=x.represented_entity_id
       AND m.profile_id=x.signatory_profile_id
      WHERE x.version_id=v.id
        AND (
          x.terms_hash IS DISTINCT FROM v.terms_hash
          OR x.represented_entity_id NOT IN (a.granting_entity_id,a.receiving_entity_id)
          OR represented.owner_id IS DISTINCT FROM x.signatory_profile_id
          OR p.auth_user_id IS NULL
          OR represented.is_active IS DISTINCT FROM TRUE
          OR p.is_active IS DISTINCT FROM TRUE
          OR p.account_status IS DISTINCT FROM 'active'
          OR p.deleted_at IS NOT NULL
          OR m.is_active IS DISTINCT FROM TRUE
          OR m.membership_status IS DISTINCT FROM 'active'
        )
    )
    AND NOT EXISTS (
      SELECT 1
      FROM agri_tech_lab.sharing_agreement_version_scopes AS s
      WHERE s.version_id=v.id
        AND (
          (s.device_id IS NOT NULL AND NOT EXISTS (
            SELECT 1
            FROM agri_tech_lab.device_registry AS d
            WHERE d.id=s.device_id
              AND d.owner_entity_id=a.granting_entity_id
              AND d.lifecycle_status='active'
          ))
          OR
          (s.resource_id IS NOT NULL AND NOT EXISTS (
            SELECT 1
            FROM agri_tech_lab.resource_registry AS rr
            WHERE rr.id=s.resource_id
              AND rr.owner_entity_id=a.granting_entity_id
              AND rr.lifecycle_status='active'
          ))
        )
    )
    AND NOT EXISTS (
      SELECT 1
      FROM agri_tech_lab.dataset_agreement_version_scopes AS ds
      LEFT JOIN agri_tech_lab.dataset_registry AS d ON d.id=ds.dataset_id
      WHERE ds.version_id=v.id
        AND (
          d.id IS NULL
          OR d.classification_key IS NULL
          OR d.lifecycle_status IS NULL
         OR d.lifecycle_status NOT IN ('registered','active')
          OR d.rights_status IS DISTINCT FROM 'verified'
          OR d.rights_holder_entity_id IS DISTINCT FROM a.granting_entity_id
        )
    )
  FROM agri_tech_lab.sharing_agreement_versions AS v
  JOIN agri_tech_lab.sharing_agreements AS a ON a.id=v.agreement_id
  JOIN core.entities AS e ON e.id=a.granting_entity_id
  JOIN core.entities AS r ON r.id=a.receiving_entity_id
  WHERE v.id=p_version_id
$function$;

-- The internal SECURITY DEFINER implementation must only be callable
-- through the authenticated, idempotent public wrapper.
REVOKE ALL ON FUNCTION agri_tech_lab._publish_sharing_agreement_version_impl(
  uuid, timestamptz, timestamptz, jsonb, jsonb, text
) FROM PUBLIC, anon, authenticated;
