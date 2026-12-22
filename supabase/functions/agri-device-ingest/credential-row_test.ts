import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { mapDeviceCredentialRow } from "./credential-row.ts";

const validRow = {
  credential_key_id: "device-key-0001",
  verifier_hash: "\\\\x" + "ab".repeat(32),
  verifier_key_version: "v1",
  lifecycle_status: "active",
  expires_at: null,
  revoked_at: null,
};

Deno.test("credential row maps bytea verifier and explicit pepper version", () => {
  const mapped = mapDeviceCredentialRow(validRow);
  assertEquals(mapped?.credentialKeyId, "device-key-0001");
  assertEquals(mapped?.verifierKeyVersion, "v1");
  assertEquals(mapped?.verifierHashHex, "ab".repeat(32));
});

Deno.test("credential row rejects missing or malformed pepper version", () => {
  assertEquals(mapDeviceCredentialRow({ ...validRow, verifier_key_version: null }), null);
  assertEquals(mapDeviceCredentialRow({ ...validRow, verifier_key_version: "AGRI_DEVICE_PEPPER_V1" }), null);
});

Deno.test("credential row rejects malformed verifier bytes and timestamps", () => {
  assertEquals(mapDeviceCredentialRow({ ...validRow, verifier_hash: "\\\\x1234" }), null);
  assertEquals(mapDeviceCredentialRow({ ...validRow, expires_at: "not-a-date" }), null);
});
