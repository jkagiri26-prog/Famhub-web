import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import {
  type CredentialVerifierRecord,
  type DeviceCredentialStore,
  type DeviceIngestionBatch,
  type DeviceIngestionGateway,
  type DevicePepperProvider,
} from "./contract.ts";
import {
  handleDeviceIngestionRequest,
  verifyDeviceSecret,
} from "./handler.ts";

const encoder = new TextEncoder();
const secret = "abcdefghijklmnopqrstuvwxyz0123456789ABCDEFG";
const pepper = new Uint8Array(32).fill(7);

async function verifier(secretValue: string, pepperValue: Uint8Array): Promise<string> {
  const pepperKeyData = new Uint8Array(pepperValue.byteLength);
  pepperKeyData.set(pepperValue);
  const key = await crypto.subtle.importKey(
    "raw",
    pepperKeyData.buffer,
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const bytes = new Uint8Array(
    await crypto.subtle.sign("HMAC", key, encoder.encode(secretValue)),
  );
  return [...bytes].map((byte) => byte.toString(16).padStart(2, "0")).join("");
}

class FakeCredentialStore implements DeviceCredentialStore {
  calls = 0;
  constructor(private readonly record: CredentialVerifierRecord | null) {}
  async findByCredentialKeyId(keyId: string) {
    this.calls++;
    return this.record?.credentialKeyId === keyId ? this.record : null;
  }
}

class FakePepperProvider implements DevicePepperProvider {
  calls = 0;
  async getPepper(version: string) {
    this.calls++;
    return version === "pepper-v1" ? pepper : null;
  }
}

class FakeGateway implements DeviceIngestionGateway {
  calls = 0;
  lastInput: unknown = null;
  async acceptBatch(input: { credentialKeyId: string; receivedAt: string; batch: DeviceIngestionBatch }) {
    this.calls++;
    this.lastInput = input;
    return input.batch.observations.map((item: { sourceMessageId: string }) => ({
      sourceMessageId: item.sourceMessageId,
      status: "accepted" as const,
    }));
  }
}

function makeRequest(body: unknown, authorization = `Device credential-01.${secret}`, method = "POST") {
  return new Request("https://device-ingest.invalid", {
    method,
    headers: { authorization, "content-type": "application/json" },
    body: method === "POST" ? JSON.stringify(body) : undefined,
  });
}

const validBatch = {
  protocol_version: 1,
  batch_id: "batch-001",
  observations: [{
    source_message_id: "reading-001",
    observed_at: "2026-12-22T09:30:00Z",
    source_sequence: 101,
    channel_key: "soil.moisture",
    value: 31.4,
    unit_code: "percent",
    quality_status: "good",
  }],
};

async function deps(overrides: {
  record?: CredentialVerifierRecord | null;
  pepper?: Uint8Array | null;
} = {}) {
  const hash = await verifier(secret, pepper);
  const credentials = new FakeCredentialStore(overrides.record === undefined ? {
    credentialKeyId: "credential-01",
    verifierHashHex: hash,
    verifierKeyVersion: "pepper-v1",
    lifecycleStatus: "active",
    expiresAt: null,
    revokedAt: null,
  } : overrides.record);
  const peppers = new FakePepperProvider();
  const gateway = new FakeGateway();
  if (overrides.pepper === null) {
    peppers.getPepper = async () => null;
  }
  return { credentials, peppers, gateway, handlerDeps: { credentials, peppers, gateway, now: () => new Date("2026-12-22T09:31:00Z") } };
}

Deno.test("HMAC verifier accepts only the exact secret and pepper", async () => {
  const hash = await verifier(secret, pepper);
  assertEquals(await verifyDeviceSecret(secret, pepper, hash), true);
  assertEquals(await verifyDeviceSecret(secret + "x", pepper, hash), false);
  assertEquals(await verifyDeviceSecret(secret, new Uint8Array(32).fill(8), hash), false);
});

Deno.test("unauthenticated requests never query credentials or call the gateway", async () => {
  const d = await deps();
  const response = await handleDeviceIngestionRequest(
    makeRequest(validBatch, "Bearer user-jwt"),
    d.handlerDeps,
  );
  assertEquals(response.status, 401);
  assertEquals(d.credentials.calls, 0);
  assertEquals(d.gateway.calls, 0);
});

Deno.test("unknown credentials return the same generic authentication failure", async () => {
  const d = await deps({ record: null });
  const response = await handleDeviceIngestionRequest(makeRequest(validBatch), d.handlerDeps);
  assertEquals(response.status, 401);
  assertEquals((await response.json()).error, "invalid_device_credentials");
  assertEquals(d.gateway.calls, 0);
});

Deno.test("valid device credential forwards only credential key and validated batch", async () => {
  const d = await deps();
  const response = await handleDeviceIngestionRequest(makeRequest(validBatch), d.handlerDeps);
  assertEquals(response.status, 202);
  assertEquals(d.gateway.calls, 1);
  const forwarded = d.gateway.lastInput as Record<string, unknown>;
  assertEquals("deviceId" in forwarded, false);
  assertEquals("datasetId" in forwarded, false);
  assertEquals("entityId" in forwarded, false);
  assertEquals(Array.isArray(forwarded.payloadHashes), true);
  const hashes = forwarded.payloadHashes as Array<{ sourceMessageId: string; payloadHashHex: string }>;
  assertEquals(hashes.length, 1);
  assertEquals(hashes[0].sourceMessageId, "reading-001");
  assertEquals(/^[a-f0-9]{64}$/.test(hashes[0].payloadHashHex), true);
  assertEquals(JSON.stringify(forwarded).includes(secret), false);
});

Deno.test("schema-compatible unit codes with slash and percent are accepted", async () => {
  const d = await deps();
  const requestBody = {
    ...validBatch,
    observations: [{ ...validBatch.observations[0], unit_code: "m/s" }],
  };
  const response = await handleDeviceIngestionRequest(makeRequest(requestBody), d.handlerDeps);
  assertEquals(response.status, 202);
  assertEquals(d.gateway.calls, 1);
});

Deno.test("gateway diagnostics are not reflected in device responses", async () => {
  const d = await deps();
  d.gateway.acceptBatch = async () => [{
    sourceMessageId: "reading-001",
    status: "rejected",
    code: "permission denied: relation agri_tech_lab.device_credentials",
  }] as never;
  const response = await handleDeviceIngestionRequest(makeRequest(validBatch), d.handlerDeps);
  assertEquals(response.status, 503);
  assertEquals((await response.json()).error, "device_ingestion_unavailable");
});

Deno.test("internal receipt identifiers are not returned to devices", async () => {
  const d = await deps();
  d.gateway.acceptBatch = async () => [{
    sourceMessageId: "reading-001",
    status: "accepted",
    receiptId: "internal-receipt-id",
  }] as never;
  const response = await handleDeviceIngestionRequest(makeRequest(validBatch), d.handlerDeps);
  assertEquals(response.status, 202);
  const body = await response.json();
  assertEquals("receiptId" in body.outcomes[0], false);
});

Deno.test("caller-supplied trusted IDs and unknown fields are rejected", async () => {
  const d = await deps();
  const malicious = {
    ...validBatch,
    device_id: "attacker-selected-device",
  };
  const response = await handleDeviceIngestionRequest(makeRequest(malicious), d.handlerDeps);
  assertEquals(response.status, 400);
  assertEquals(d.gateway.calls, 0);
});

Deno.test("non-RFC3339 timestamps are rejected", async () => {
  const d = await deps();
  const invalid = {
    ...validBatch,
    observations: [{ ...validBatch.observations[0], observed_at: "Dec 22 2026 09:30" }],
  };
  const response = await handleDeviceIngestionRequest(makeRequest(invalid), d.handlerDeps);
  assertEquals(response.status, 400);
  assertEquals(d.gateway.calls, 0);
});

Deno.test("impossible calendar dates and out-of-range RFC3339 fields are rejected", async () => {
  const invalidTimestamps = [
    "2026-02-30T09:30:00Z",
    "2025-02-29T09:30:00Z",
    "2026-12-22T24:00:00Z",
    "2026-12-22T09:30:60Z",
    "2026-12-22T09:30:00+24:00",
    "2026-12-22T09:30:00+01:60",
  ];
  for (const timestamp of invalidTimestamps) {
    const d = await deps();
    const invalid = {
      ...validBatch,
      observations: [{ ...validBatch.observations[0], observed_at: timestamp }],
    };
    const response = await handleDeviceIngestionRequest(makeRequest(invalid), d.handlerDeps);
    assertEquals(response.status, 400, timestamp);
    assertEquals(d.gateway.calls, 0, timestamp);
  }
});

Deno.test("database-incompatible sequence and channel values are rejected", async () => {
  const invalidObservations = [
    { ...validBatch.observations[0], source_sequence: 0 },
    { ...validBatch.observations[0], channel_key: "soil.1moisture" },
  ];
  for (const observation of invalidObservations) {
    const d = await deps();
    const invalid = { ...validBatch, observations: [observation] };
    const response = await handleDeviceIngestionRequest(makeRequest(invalid), d.handlerDeps);
    assertEquals(response.status, 400);
    assertEquals(d.gateway.calls, 0);
  }
});

Deno.test("duplicate message IDs inside a batch are rejected", async () => {
  const d = await deps();
  const duplicate = {
    ...validBatch,
    observations: [...validBatch.observations, validBatch.observations[0]],
  };
  const response = await handleDeviceIngestionRequest(makeRequest(duplicate), d.handlerDeps);
  assertEquals(response.status, 400);
  assertEquals(d.gateway.calls, 0);
});

Deno.test("expired or revoked credentials fail before the ingestion gateway", async () => {
  const expired: CredentialVerifierRecord = {
    credentialKeyId: "credential-01",
    verifierHashHex: await verifier(secret, pepper),
    verifierKeyVersion: "pepper-v1",
    lifecycleStatus: "expired",
    expiresAt: null,
    revokedAt: null,
  };
  const d = await deps({ record: expired });
  const response = await handleDeviceIngestionRequest(makeRequest(validBatch), d.handlerDeps);
  assertEquals(response.status, 401);
  assertEquals(d.gateway.calls, 0);
});

Deno.test("missing pepper version fails closed without exposing details", async () => {
  const d = await deps({ pepper: null });
  const response = await handleDeviceIngestionRequest(makeRequest(validBatch), d.handlerDeps);
  assertEquals(response.status, 401);
  assertEquals(d.gateway.calls, 0);
});

Deno.test("oversized request is rejected before credential lookup", async () => {
  const d = await deps();
  const body = { ...validBatch, padding: "x".repeat(40000) };
  const response = await handleDeviceIngestionRequest(makeRequest(body), d.handlerDeps);
  assertEquals(response.status, 413);
  assertEquals(d.credentials.calls, 0);
});

Deno.test("unsupported media types are rejected before credential lookup", async () => {
  const d = await deps();
  const request = new Request("https://device-ingest.invalid", {
    method: "POST",
    headers: {
      authorization: `Device credential-01.${secret}`,
      "content-type": "text/plain",
    },
    body: JSON.stringify(validBatch),
  });
  const response = await handleDeviceIngestionRequest(request, d.handlerDeps);
  assertEquals(response.status, 415);
  assertEquals(d.credentials.calls, 0);
});

Deno.test("non-POST requests are rejected", async () => {
  const d = await deps();
  const response = await handleDeviceIngestionRequest(makeRequest(null, undefined, "GET"), d.handlerDeps);
  assertEquals(response.status, 405);
  assertEquals(d.gateway.calls, 0);
});
