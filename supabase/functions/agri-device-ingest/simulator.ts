import type { DeviceIngestionBatch, DeviceObservation } from "./contract.ts";
import { hashObservationPayload } from "./idempotency.ts";

export type SimulatedIngestionOutcome = {
  sourceMessageId: string;
  status: "accepted" | "duplicate" | "conflict";
  code?: "duplicate_payload" | "message_id_conflict";
  receiptId: string;
};

export type SimulatedStoredObservation = {
  deviceId: string;
  sourceMessageId: string;
  payloadHash: string;
  receiptId: string;
  observation: DeviceObservation;
};

export type DeviceIngestionSimulatorOptions = {
  // Failure injection runs before the atomic in-memory commit.
  beforeCommit?: (record: SimulatedStoredObservation) => Promise<void> | void;
};

export class DeviceIngestionSimulator {
  private readonly records = new Map<string, SimulatedStoredObservation>();
  private readonly locks = new Map<string, Promise<void>>();
  private nextReceiptNumber = 1;
  private readonly beforeCommit?: DeviceIngestionSimulatorOptions["beforeCommit"];

  constructor(options: DeviceIngestionSimulatorOptions = {}) {
    this.beforeCommit = options.beforeCommit;
  }

  get recordCount(): number {
    return this.records.size;
  }

  getRecord(deviceId: string, sourceMessageId: string): SimulatedStoredObservation | null {
    const record = this.records.get(this.key(deviceId, sourceMessageId));
    return record ? structuredClone(record) : null;
  }

  async ingest(
    trustedDeviceId: string,
    observation: DeviceObservation,
  ): Promise<SimulatedIngestionOutcome> {
    if (!trustedDeviceId) throw new TypeError("trusted_device_id_required");
    const payloadHash = await hashObservationPayload(observation);
    const key = this.key(trustedDeviceId, observation.sourceMessageId);

    return await this.withKeyLock(key, async () => {
      const existing = this.records.get(key);
      if (existing) {
        if (existing.payloadHash === payloadHash) {
          return {
            sourceMessageId: observation.sourceMessageId,
            status: "duplicate",
            code: "duplicate_payload",
            receiptId: existing.receiptId,
          };
        }
        return {
          sourceMessageId: observation.sourceMessageId,
          status: "conflict",
          code: "message_id_conflict",
          receiptId: existing.receiptId,
        };
      }

      const record: SimulatedStoredObservation = {
        deviceId: trustedDeviceId,
        sourceMessageId: observation.sourceMessageId,
        payloadHash,
        receiptId: `sim-receipt-${String(this.nextReceiptNumber).padStart(8, "0")}`,
        observation: structuredClone(observation),
      };

      await this.beforeCommit?.(structuredClone(record));
      // Observation and receipt are represented by one record insertion. The
      // simulator therefore cannot leave one committed without the other.
      this.records.set(key, record);
      this.nextReceiptNumber++;
      return {
        sourceMessageId: observation.sourceMessageId,
        status: "accepted",
        receiptId: record.receiptId,
      };
    });
  }

  async ingestBatch(
    trustedDeviceId: string,
    batch: DeviceIngestionBatch,
  ): Promise<SimulatedIngestionOutcome[]> {
    return await Promise.all(
      batch.observations.map((observation) => this.ingest(trustedDeviceId, observation)),
    );
  }

  private key(deviceId: string, sourceMessageId: string): string {
    return JSON.stringify([deviceId, sourceMessageId]);
  }

  private async withKeyLock<T>(key: string, action: () => Promise<T>): Promise<T> {
    const previous = this.locks.get(key) ?? Promise.resolve();
    let release!: () => void;
    const current = new Promise<void>((resolve) => {
      release = resolve;
    });
    this.locks.set(key, current);
    await previous;
    try {
      return await action();
    } finally {
      release();
      if (this.locks.get(key) === current) this.locks.delete(key);
    }
  }
}
