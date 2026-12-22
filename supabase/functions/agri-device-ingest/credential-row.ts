import type { CredentialVerifierRecord } from "./contract.ts";

export type DeviceCredentialDatabaseRow = {
  credential_key_id: unknown;
  verifier_hash: unknown;
  verifier_key_version: unknown;
  lifecycle_status: unknown;
  expires_at: unknown;
  revoked_at: unknown;
};

function byteaToHex(value: unknown): string | null {
  if (value instanceof Uint8Array) {
    if (value.length !== 32) return null;
    return Array.from(value, (byte) => byte.toString(16).padStart(2, "0")).join("");
  }
  if (typeof value !== "string" || !/^\\\\x[a-f0-9]{64}$/i.test(value)) return null;
  return value.slice(2).toLowerCase();
}

function nullableTimestamp(value: unknown): string | null | undefined {
  if (value === null) return null;
  if (typeof value !== "string" || !Number.isFinite(Date.parse(value))) return undefined;
  return value;
}

export function mapDeviceCredentialRow(
  row: DeviceCredentialDatabaseRow,
): CredentialVerifierRecord | null {
  if (typeof row.credential_key_id !== "string" ||
      !/^[A-Za-z0-9_-]{8,128}$/.test(row.credential_key_id) ||
      typeof row.verifier_key_version !== "string" ||
      !/^[a-z][a-z0-9._-]{0,63}$/.test(row.verifier_key_version) ||
      typeof row.lifecycle_status !== "string" ||
      !["active", "revoked", "expired"].includes(row.lifecycle_status)) {
    return null;
  }

  const verifierHashHex = byteaToHex(row.verifier_hash);
  const expiresAt = nullableTimestamp(row.expires_at);
  const revokedAt = nullableTimestamp(row.revoked_at);
  if (!verifierHashHex || expiresAt === undefined || revokedAt === undefined) return null;

  return {
    credentialKeyId: row.credential_key_id,
    verifierHashHex,
    verifierKeyVersion: row.verifier_key_version,
    lifecycleStatus: row.lifecycle_status as CredentialVerifierRecord["lifecycleStatus"],
    expiresAt,
    revokedAt,
  };
}
