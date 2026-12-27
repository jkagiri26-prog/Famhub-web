BEGIN;
DROP POLICY IF EXISTS retention_executor_read ON agri_tech_lab.telemetry_observations;
CREATE POLICY retention_executor_read ON agri_tech_lab.telemetry_observations
  FOR SELECT TO agri_retention_executor USING (true);
DROP POLICY IF EXISTS retention_executor_read ON agri_tech_lab.device_ingestion_receipts;
CREATE POLICY retention_executor_read ON agri_tech_lab.device_ingestion_receipts
  FOR SELECT TO agri_retention_executor USING (true);
COMMIT;