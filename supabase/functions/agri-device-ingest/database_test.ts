import { assertEquals, assertRejects, assertThrows } from "https://deno.land/std@0.224.0/assert/mod.ts";
import {
  DeviceIngestionUnavailableError,
} from "./contract.ts";
import {
  PostgrestDeviceCredentialStore,
  PostgrestDeviceIngestionGateway,
} from "./database.ts";

const serviceKey = "test-service-role-key";
const baseConfig = {
  supabaseUrl: "https://example.supabase.co",
  serverApiKey: serviceKey,
};

function mockFetcher(
  response: Response,
  capture: { url?: string; init?: RequestInit } = {},
): typeof fetch {
  return (async (input: RequestInfo | URL, init?: RequestInit) => {
    capture.url = String(input);
    capture.init = init;
    return response;
  }) as typeof fetch;
}

const credentialRow = {
  credential_key_id: "credential-01",
  verifier_hash: "\\x" + "a".repeat(64),
  verifier_key_version: "v1",
  lifecycle_status: "active",
  expires_at: null,
  revoked_at: null,
};

Deno.test("credential store calls only the private credential lookup RPC", async () => {
  const capture: { url?: string; init?: RequestInit } = {};
  const store = new PostgrestDeviceCredentialStore({
    ...baseConfig,
    fetcher: mockFetcher(new Response(JSON.stringify([credentialRow])), capture),
  });
  const result = await store.findByCredentialKeyId("credential-01");
  assertEquals(result?.credentialKeyId, "credential-01");
  assertEquals(result?.verifierKeyVersion, "v1");
  assertEquals(capture.url, "https://example.supabase.co/rest/v1/rpc/lookup_device_credential_verifier");
  const headers = new Headers(capture.init?.headers);
  assertEquals(headers.get("Accept-Profile"), "agri_tech_lab");
  assertEquals(headers.get("Content-Profile"), "agri_tech_lab");
  assertEquals(headers.get("Authorization"), `Bearer ${serviceKey}`);
  assertEquals(JSON.parse(String(capture.init?.body)), {
    p_credential_key_id: "credential-01",
  });
});


Deno.test("new Supabase secret API keys are sent only through apikey", async () => {
  const capture: { url?: string; init?: RequestInit } = {};
  const secretKey = "sb_secret_test-only";
  const store = new PostgrestDeviceCredentialStore({
    supabaseUrl: "https://example.supabase.co",
    serverApiKey: secretKey,
    fetcher: mockFetcher(new Response("[]"), capture),
  });
  assertEquals(await store.findByCredentialKeyId("credential-01"), null);
  const headers = new Headers(capture.init?.headers);
  assertEquals(headers.get("apikey"), secretKey);
  assertEquals(headers.get("Authorization"), null);
});

Deno.test("unknown credential lookup returns null", async () => {
  const store = new PostgrestDeviceCredentialStore({
    ...baseConfig,
    fetcher: mockFetcher(new Response("[]")),
  });
  assertEquals(await store.findByCredentialKeyId("credential-01"), null);
});

Deno.test("credential lookup rejects malformed or ambiguous database rows", async () => {
  const malformed = new PostgrestDeviceCredentialStore({
    ...baseConfig,
    fetcher: mockFetcher(new Response(JSON.stringify([{ ...credentialRow, verifier_key_version: "unknown!" }]))),
  });
  await assertRejects(
    () => malformed.findByCredentialKeyId("credential-01"),
    DeviceIngestionUnavailableError,
  );

  const ambiguous = new PostgrestDeviceCredentialStore({
    ...baseConfig,
    fetcher: mockFetcher(new Response(JSON.stringify([credentialRow, credentialRow]))),
  });
  await assertRejects(
    () => ambiguous.findByCredentialKeyId("credential-01"),
    DeviceIngestionUnavailableError,
  );
});

Deno.test("credential lookup does not expose PostgREST errors", async () => {
  const store = new PostgrestDeviceCredentialStore({
    ...baseConfig,
    fetcher: mockFetcher(new Response("sensitive SQL diagnostic", { status: 500 })),
  });
  await assertRejects(
    () => store.findByCredentialKeyId("credential-01"),
    DeviceIngestionUnavailableError,
  );
});

Deno.test("gateway sends validated batch and server-computed hashes to one RPC", async () => {
  const capture: { url?: string; init?: RequestInit } = {};
  const gateway = new PostgrestDeviceIngestionGateway({
    ...baseConfig,
    fetcher: mockFetcher(new Response(JSON.stringify([{
      source_message_id: "reading-01",
      status: "accepted",
    }])), capture),
  });
  const batch = {
    protocolVersion: 1 as const,
    batchId: "batch-01",
    observations: [{
      sourceMessageId: "reading-01",
      observedAt: "2026-12-22T09:30:00Z",
      sourceSequence: 1,
      channelKey: "soil.moisture",
      value: 30,
      unitCode: "percent",
      reportedQuality: "good" as const,
    }],
  };
  const result = await gateway.acceptBatch({
    credentialKeyId: "credential-01",
    receivedAt: "2026-12-22T09:31:00Z",
    batch,
    payloadHashes: [{
      sourceMessageId: "reading-01",
      payloadHashHex: "b".repeat(64),
    }],
  });
  assertEquals(result, [{ sourceMessageId: "reading-01", status: "accepted" }]);
  assertEquals(capture.url, "https://example.supabase.co/rest/v1/rpc/ingest_device_batch");
  assertEquals(JSON.parse(String(capture.init?.body)), {
    p_credential_key_id: "credential-01",
    p_received_at: "2026-12-22T09:31:00Z",
    p_batch: batch,
    p_payload_hashes: [{
      sourceMessageId: "reading-01",
      payloadHashHex: "b".repeat(64),
    }],
  });
});

Deno.test("gateway rejects malformed outcome shapes and hashes", async () => {
  const malformedOutcome = new PostgrestDeviceIngestionGateway({
    ...baseConfig,
    fetcher: mockFetcher(new Response(JSON.stringify([{
      source_message_id: "reading-01",
      status: "accepted",
      receipt_id: "private",
    }]))),
  });
  const input = {
    credentialKeyId: "credential-01",
    receivedAt: "2026-12-22T09:31:00Z",
    batch: {
      protocolVersion: 1 as const,
      batchId: "batch-01",
      observations: [{
        sourceMessageId: "reading-01",
        observedAt: "2026-12-22T09:30:00Z",
        sourceSequence: 1,
        channelKey: "soil.moisture",
        value: 30,
        unitCode: "percent",
        reportedQuality: "good" as const,
      }],
    },
    payloadHashes: [{
      sourceMessageId: "reading-01",
      payloadHashHex: "b".repeat(64),
    }],
  };
  await assertRejects(
    () => malformedOutcome.acceptBatch(input),
    DeviceIngestionUnavailableError,
  );

  const invalidHashGateway = new PostgrestDeviceIngestionGateway({
    ...baseConfig,
    fetcher: mockFetcher(new Response("[]")),
  });
  await assertRejects(
    () => invalidHashGateway.acceptBatch({
      ...input,
      payloadHashes: [{
        sourceMessageId: "reading-01",
        payloadHashHex: "not-a-hash",
      }],
    }),
    DeviceIngestionUnavailableError,
  );
});

Deno.test("database URL must use HTTPS except loopback development", async () => {
  assertThrows(() => new PostgrestDeviceCredentialStore({
    ...baseConfig,
    supabaseUrl: "http://example.com",
  }), TypeError);
});
