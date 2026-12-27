import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import type { DeviceObservation } from "./contract.ts";
import { canonicalObservationPayload, hashObservationPayload } from "./idempotency.ts";
import { DeviceIngestionSimulator } from "./simulator.ts";

const reading: DeviceObservation = {
  sourceMessageId: "sensor-001",
  observedAt: "2026-12-22T09:30:00Z",
  sourceSequence: 12,
  channelKey: "soil.moisture",
  value: 31.4,
  unitCode: "percent",
  reportedQuality: "good",
};

Deno.test("canonical observation payload is stable and excludes transport batch metadata", async () => {
  const reordered: DeviceObservation = {
    reportedQuality: "good",
    unitCode: "percent",
    value: 31.4,
    channelKey: "soil.moisture",
    sourceSequence: 12,
    observedAt: "2026-12-22T09:30:00Z",
    sourceMessageId: "sensor-001",
  };
  assertEquals(canonicalObservationPayload(reading), canonicalObservationPayload(reordered));
  assertEquals(await hashObservationPayload(reading), await hashObservationPayload(reordered));
});

Deno.test("same device/message and same payload returns the original receipt", async () => {
  const simulator = new DeviceIngestionSimulator();
  const first = await simulator.ingest("device-A", reading);
  const retry = await simulator.ingest("device-A", reading);
  assertEquals(first.status, "accepted");
  assertEquals(retry.status, "duplicate");
  assertEquals(retry.code, "duplicate_payload");
  assertEquals(retry.receiptId, first.receiptId);
  assertEquals(simulator.recordCount, 1);
});

Deno.test("same observation retried under a different batch ID remains a duplicate", async () => {
  const simulator = new DeviceIngestionSimulator();
  const first = await simulator.ingestBatch("device-A", {
    protocolVersion: 1,
    batchId: "batch-first",
    observations: [reading],
  });
  const retry = await simulator.ingestBatch("device-A", {
    protocolVersion: 1,
    batchId: "batch-retry",
    observations: [reading],
  });
  assertEquals(first[0].status, "accepted");
  assertEquals(retry[0].status, "duplicate");
  assertEquals(retry[0].receiptId, first[0].receiptId);
  assertEquals(simulator.recordCount, 1);
});

Deno.test("same device/message with changed payload conflicts without overwriting", async () => {
  const simulator = new DeviceIngestionSimulator();
  const first = await simulator.ingest("device-A", reading);
  const changed = await simulator.ingest("device-A", { ...reading, value: 99.9 });
  const stored = simulator.getRecord("device-A", reading.sourceMessageId);
  assertEquals(changed.status, "conflict");
  assertEquals(changed.code, "message_id_conflict");
  assertEquals(changed.receiptId, first.receiptId);
  assertEquals(stored?.observation.value, 31.4);
  assertEquals(simulator.recordCount, 1);
});

Deno.test("same message ID on different trusted devices is independently accepted", async () => {
  const simulator = new DeviceIngestionSimulator();
  const first = await simulator.ingest("device-A", reading);
  const second = await simulator.ingest("device-B", reading);
  assertEquals(first.status, "accepted");
  assertEquals(second.status, "accepted");
  assertEquals(simulator.recordCount, 2);
});

Deno.test("concurrent duplicate submissions produce one accepted record and one receipt", async () => {
  const simulator = new DeviceIngestionSimulator();
  const results = await Promise.all(
    Array.from({ length: 12 }, () => simulator.ingest("device-A", reading)),
  );
  assertEquals(results.filter((item) => item.status === "accepted").length, 1);
  assertEquals(results.filter((item) => item.status === "duplicate").length, 11);
  assertEquals(new Set(results.map((item) => item.receiptId)).size, 1);
  assertEquals(simulator.recordCount, 1);
});

Deno.test("failed pre-commit work leaves no observation or receipt and can be retried", async () => {
  let shouldFail = true;
  const simulator = new DeviceIngestionSimulator({
    beforeCommit: () => {
      if (shouldFail) {
        shouldFail = false;
        throw new Error("synthetic_transaction_failure");
      }
    },
  });
  let failed = false;
  try {
    await simulator.ingest("device-A", reading);
  } catch {
    failed = true;
  }
  assertEquals(failed, true);
  assertEquals(simulator.recordCount, 0);
  const retry = await simulator.ingest("device-A", reading);
  assertEquals(retry.status, "accepted");
  assertEquals(simulator.recordCount, 1);
});

Deno.test("hash changes when any material observation field changes", async () => {
  const baseline = await hashObservationPayload(reading);
  const changed: DeviceObservation[] = [
    { ...reading, observedAt: "2026-12-22T09:31:00Z" },
    { ...reading, sourceSequence: 13 },
    { ...reading, channelKey: "soil.temperature" },
    { ...reading, value: 31.5 },
    { ...reading, unitCode: "celsius" },
    { ...reading, reportedQuality: "suspect" },
  ];
  for (const observation of changed) {
    assertEquals(await hashObservationPayload(observation) === baseline, false);
  }
});
