// Pure protocol and trust-boundary contracts for Agritech A3.2.
// This module contains no database client, secret values, logging or deployment wiring.

export type DeviceObservation = {
  sourceMessageId: string;
  observedAt: string;
  sourceSequence: number | null;
  channelKey: string;
  value: number;
  unitCode: string;
  reportedQuality: "good" | "suspect" | "invalid" | null;
};

export type DeviceIngestionBatch = {
  protocolVersion: 1;
  batchId: string;
  observations: DeviceObservation[];
};

export type CredentialVerifierRecord = {
  credentialKeyId: string;
  verifierHashHex: string;
  verifierKeyVersion: string;
  lifecycleStatus: "active" | "revoked" | "expired";
  expiresAt: string | null;
  revokedAt: string | null;
};

export type DeviceIngestionOutcomeCode =
  | "duplicate_payload"
  | "message_id_conflict"
  | "unsupported_channel"
  | "invalid_measurement"
  | "timestamp_out_of_range"
  | "mapping_unavailable"
  | "rights_unverified"
  | "retention_blocked"
  | "device_not_operational"
  | "rate_limited"
  | "temporarily_unavailable";

export type DeviceIngestionOutcome = {
  sourceMessageId: string;
  status: "accepted" | "duplicate" | "rejected" | "conflict";
  code?: DeviceIngestionOutcomeCode;
};

export interface DeviceCredentialStore {
  // Lookup is by the credential identifier only. The key version is returned
  // as metadata; it is not inferred from or overloaded onto credentialKeyId.
  findByCredentialKeyId(keyId: string): Promise<CredentialVerifierRecord | null>;
}

export interface DevicePepperProvider {
  getPepper(keyVersion: string): Promise<Uint8Array | null>;
}

export interface DeviceIngestionGateway {
  // This must be implemented by one narrow server-owned transaction. It must
  // recheck credential/device state and resolve installation, capability,
  // dataset, rights, stewardship and retention from trusted database records.
  // It must never accept caller-supplied device/installation/dataset/Entity IDs.
  acceptBatch(input: {
    credentialKeyId: string;
    receivedAt: string;
    batch: DeviceIngestionBatch;
    payloadHashes: Array<{ sourceMessageId: string; payloadHashHex: string }>;
  }): Promise<DeviceIngestionOutcome[]>;
}

export type DeviceIngestionLimits = {
  maxBodyBytes: number;
  maxObservationsPerBatch: number;
  maxMessageIdLength: number;
  maxBatchIdLength: number;
};

export const DEFAULT_DEVICE_INGESTION_LIMITS: DeviceIngestionLimits = {
  maxBodyBytes: 32 * 1024,
  maxObservationsPerBatch: 32,
  maxMessageIdLength: 128,
  maxBatchIdLength: 128,
};

export class InvalidDeviceCredentialError extends Error {
  constructor() {
    super("invalid_device_credentials");
    this.name = "InvalidDeviceCredentialError";
  }
}

export class DeviceIngestionUnavailableError extends Error {
  constructor() {
    super("device_ingestion_unavailable");
    this.name = "DeviceIngestionUnavailableError";
  }
}
