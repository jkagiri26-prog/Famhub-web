-- Require every device credential to identify the pepper version
-- used to derive its stored HMAC-SHA-256 verifier.
-- The production table was confirmed empty before this additive change.

ALTER TABLE agri_tech_lab.device_credentials
  ADD COLUMN verifier_key_version text;

ALTER TABLE agri_tech_lab.device_credentials
  ADD CONSTRAINT device_credentials_verifier_key_version_check
  CHECK (
    verifier_key_version IS NOT NULL
    AND verifier_key_version ~ '^[a-z][a-z0-9._-]{0,63}$'
  );

ALTER TABLE agri_tech_lab.device_credentials
  ALTER COLUMN verifier_key_version SET NOT NULL;

COMMENT ON COLUMN agri_tech_lab.device_credentials.verifier_key_version IS
  'Identifier of the server-held HMAC pepper version used for verifier_hash; contains no secret material.';
