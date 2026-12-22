BEGIN;

DO $$
DECLARE
  v_attnum smallint;
  v_not_null boolean;
  v_default text;
  v_constraint text;
BEGIN
  SELECT a.attnum, a.attnotnull, pg_get_expr(d.adbin, d.adrelid)
    INTO v_attnum, v_not_null, v_default
  FROM pg_attribute a
  LEFT JOIN pg_attrdef d ON d.adrelid = a.attrelid AND d.adnum = a.attnum
  WHERE a.attrelid = 'agri_tech_lab.device_credentials'::regclass
    AND a.attname = 'verifier_key_version'
    AND NOT a.attisdropped;

  IF v_attnum IS NULL THEN
    RAISE EXCEPTION 'verifier_key_version column is missing';
  END IF;
  IF NOT v_not_null THEN
    RAISE EXCEPTION 'verifier_key_version must be NOT NULL';
  END IF;
  IF v_default IS NOT NULL THEN
    RAISE EXCEPTION 'verifier_key_version must not have a default';
  END IF;

  SELECT pg_get_constraintdef(oid)
    INTO v_constraint
  FROM pg_constraint
  WHERE conrelid = 'agri_tech_lab.device_credentials'::regclass
    AND conname = 'device_credentials_verifier_key_version_check';

  IF v_constraint IS NULL
     OR v_constraint NOT LIKE '%verifier_key_version%'
     OR v_constraint NOT LIKE '%a-z%'
  THEN
    RAISE EXCEPTION 'verifier key version format constraint missing or unexpected';
  END IF;

  IF EXISTS (
    SELECT 1 FROM agri_tech_lab.device_credentials
    WHERE verifier_key_version IS NULL
       OR verifier_key_version !~ '^[a-z][a-z0-9._-]{0,63}$'
  ) THEN
    RAISE EXCEPTION 'invalid pepper key version present';
  END IF;
END;
$$;

ROLLBACK;
