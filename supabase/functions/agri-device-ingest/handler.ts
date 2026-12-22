import {
  DEFAULT_DEVICE_INGESTION_LIMITS,
  DeviceIngestionUnavailableError,
  InvalidDeviceCredentialError,
  type CredentialVerifierRecord,
  type DeviceCredentialStore,
  type DeviceIngestionBatch,
  type DeviceIngestionOutcome,
  type DeviceIngestionGateway,
  type DeviceIngestionLimits,
  type DevicePepperProvider,
} from "./contract.ts";

export type DeviceIngestionHandlerDeps = {
  credentials: DeviceCredentialStore;
  peppers: DevicePepperProvider;
  gateway: DeviceIngestionGateway;
  limits?: DeviceIngestionLimits;
  now?: () => Date;
};

const JSON_HEADERS = { "Content-Type": "application/json; charset=utf-8" };
const encoder = new TextEncoder();

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), { status, headers: JSON_HEADERS });
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function hasOnlyKeys(value: Record<string, unknown>, allowed: string[]): boolean {
  return Object.keys(value).every((key) => allowed.includes(key));
}

async function readBodyLimited(req: Request, maxBytes: number): Promise<Uint8Array | null> {
  if (!req.body) return null;
  const reader = req.body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      total += value.byteLength;
      if (total > maxBytes) {
        await reader.cancel();
        throw new RangeError("payload_too_large");
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }
  const result = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    result.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return result;
}

function parseDeviceAuthorization(header: string | null): { keyId: string; secret: string } | null {
  if (!header || header.length > 512) return null;
  const match = /^Device ([A-Za-z0-9_-]{8,128})\.([A-Za-z0-9_-]{40,128})$/.exec(header);
  if (!match) return null;
  return { keyId: match[1], secret: match[2] };
}

function isStrictTimestamp(value: string): boolean {
  const match = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,9}))?(Z|([+-])(\d{2}):(\d{2}))$/.exec(value);
  if (!match) return false;

  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const hour = Number(match[4]);
  const minute = Number(match[5]);
  const second = Number(match[6]);
  if (year < 1 || month < 1 || month > 12 || hour > 23 || minute > 59 || second > 59) {
    return false;
  }

  const leapYear = year % 4 === 0 && (year % 100 !== 0 || year % 400 === 0);
  const daysInMonth = [31, leapYear ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  if (day < 1 || day > daysInMonth[month - 1]) return false;

  if (match[10] !== undefined && match[11] !== undefined) {
    const offsetHour = Number(match[10]);
    const offsetMinute = Number(match[11]);
    if (offsetHour > 23 || offsetMinute > 59) return false;
  }

  return Number.isFinite(Date.parse(value));
}

function parseBatch(value: unknown, limits: DeviceIngestionLimits): DeviceIngestionBatch | null {
  if (!isRecord(value) || !hasOnlyKeys(value, ["protocol_version", "batch_id", "observations"])) {
    return null;
  }
  if (value.protocol_version !== 1 ||
      typeof value.batch_id !== "string" ||
      value.batch_id.length < 1 ||
      value.batch_id.length > limits.maxBatchIdLength ||
      !/^[A-Za-z0-9._:-]+$/.test(value.batch_id) ||
      !Array.isArray(value.observations) ||
      value.observations.length < 1 ||
      value.observations.length > limits.maxObservationsPerBatch) {
    return null;
  }

  const seen = new Set<string>();
  const observations = [];
  for (const item of value.observations) {
    if (!isRecord(item) || !hasOnlyKeys(item, [
      "source_message_id", "observed_at", "source_sequence",
      "channel_key", "value", "unit_code", "quality_status",
    ])) return null;

    const messageId = item.source_message_id;
    const observedAt = item.observed_at;
    const sequence = item.source_sequence;
    const channel = item.channel_key;
    const measurement = item.value;
    const unit = item.unit_code;
    const quality = item.quality_status;

    if (typeof messageId !== "string" ||
        messageId.length < 1 ||
        messageId.length > limits.maxMessageIdLength ||
        !/^[A-Za-z0-9._:-]+$/.test(messageId) ||
        seen.has(messageId) ||
        typeof observedAt !== "string" ||
        !isStrictTimestamp(observedAt) ||
        (sequence !== undefined && sequence !== null &&
          (!Number.isSafeInteger(sequence) || (sequence as number) < 0)) ||
        typeof channel !== "string" ||
        !/^[a-z][a-z0-9_]*(\.[a-z0-9_]+){0,4}$/.test(channel) ||
        typeof measurement !== "number" ||
        !Number.isFinite(measurement) ||
        typeof unit !== "string" ||
        !/^[a-z][a-z0-9_]{0,31}$/.test(unit) ||
        (quality !== undefined && quality !== null &&
          !["good", "suspect", "invalid"].includes(String(quality)))) {
      return null;
    }
    seen.add(messageId);
    observations.push({
      sourceMessageId: messageId,
      observedAt,
      sourceSequence: sequence === undefined || sequence === null ? null : sequence as number,
      channelKey: channel,
      value: measurement,
      unitCode: unit,
      reportedQuality: quality === undefined || quality === null
        ? null
        : quality as "good" | "suspect" | "invalid",
    });
  }

  return { protocolVersion: 1, batchId: value.batch_id, observations };
}

function sanitizeOutcomes(
  outcomes: DeviceIngestionOutcome[],
  batch: DeviceIngestionBatch,
): DeviceIngestionOutcome[] | null {
  const expected = new Set(batch.observations.map((item) => item.sourceMessageId));
  if (outcomes.length !== expected.size) return null;
  const seen = new Set<string>();
  const safe: DeviceIngestionOutcome[] = [];
  const allowedCodes = [
    "duplicate_payload", "message_id_conflict", "unsupported_channel",
    "invalid_measurement", "timestamp_out_of_range", "mapping_unavailable",
    "rights_unverified", "retention_blocked", "device_not_operational",
    "rate_limited", "temporarily_unavailable",
  ];
  for (const outcome of outcomes) {
    if (!expected.has(outcome.sourceMessageId) ||
        seen.has(outcome.sourceMessageId) ||
        !["accepted", "duplicate", "rejected", "conflict"].includes(outcome.status) ||
        (outcome.code !== undefined && !allowedCodes.includes(outcome.code))) {
      return null;
    }
    seen.add(outcome.sourceMessageId);
    safe.push({
      sourceMessageId: outcome.sourceMessageId,
      status: outcome.status,
      ...(outcome.code ? { code: outcome.code } : {}),
    });
  }
  return safe;
}

function isCredentialCurrentlyEligible(record: CredentialVerifierRecord, now: Date): boolean {
  if (record.lifecycleStatus !== "active" || record.revokedAt !== null) return false;
  if (!record.verifierKeyVersion || !record.verifierHashHex) return false;
  if (record.expiresAt !== null) {
    const expiry = Date.parse(record.expiresAt);
    if (!Number.isFinite(expiry) || expiry <= now.getTime()) return false;
  }
  return /^[a-f0-9]{64}$/i.test(record.verifierHashHex);
}

function constantTimeEqual(left: Uint8Array, right: Uint8Array): boolean {
  // Always compare the maximum length and include the length difference.
  let difference = left.length ^ right.length;
  const length = Math.max(left.length, right.length);
  for (let i = 0; i < length; i++) {
    difference |= (left[i] ?? 0) ^ (right[i] ?? 0);
  }
  return difference === 0;
}

function fromHex(value: string): Uint8Array {
  const bytes = new Uint8Array(value.length / 2);
  for (let i = 0; i < bytes.length; i++) {
    bytes[i] = Number.parseInt(value.slice(i * 2, i * 2 + 2), 16);
  }
  return bytes;
}

export async function verifyDeviceSecret(
  secret: string,
  pepper: Uint8Array,
  expectedVerifierHashHex: string,
): Promise<boolean> {
  if (!/^[A-Za-z0-9_-]{40,128}$/.test(secret) ||
      pepper.byteLength < 32 ||
      !/^[a-f0-9]{64}$/i.test(expectedVerifierHashHex)) return false;

  const key = await crypto.subtle.importKey(
    "raw",
    pepper,
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const actual = new Uint8Array(await crypto.subtle.sign("HMAC", key, encoder.encode(secret)));
  return constantTimeEqual(actual, fromHex(expectedVerifierHashHex));
}

export async function handleDeviceIngestionRequest(
  req: Request,
  deps: DeviceIngestionHandlerDeps,
): Promise<Response> {
  const limits = deps.limits ?? DEFAULT_DEVICE_INGESTION_LIMITS;
  if (req.method !== "POST") return json(405, { ok: false, error: "method_not_allowed" });

  const auth = parseDeviceAuthorization(req.headers.get("authorization"));
  if (!auth) return json(401, { ok: false, error: "invalid_device_credentials" });
  if ((req.headers.get("content-type") ?? "").split(";")[0].trim().toLowerCase() !== "application/json") {
    return json(415, { ok: false, error: "unsupported_media_type" });
  }

  let rawBody: Uint8Array | null;
  try {
    const contentLength = req.headers.get("content-length");
    if (contentLength && Number(contentLength) > limits.maxBodyBytes) {
      return json(413, { ok: false, error: "payload_too_large" });
    }
    rawBody = await readBodyLimited(req, limits.maxBodyBytes);
  } catch (error) {
    if (error instanceof RangeError) return json(413, { ok: false, error: "payload_too_large" });
    return json(400, { ok: false, error: "invalid_request" });
  }
  if (!rawBody) return json(400, { ok: false, error: "invalid_request" });

  let decoded: unknown;
  try {
    decoded = JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(rawBody));
  } catch {
    return json(400, { ok: false, error: "invalid_request" });
  }
  const batch = parseBatch(decoded, limits);
  if (!batch) return json(400, { ok: false, error: "invalid_request" });

  const now = (deps.now ?? (() => new Date()))();
  try {
    const credential = await deps.credentials.findByCredentialKeyId(auth.keyId);
    if (!credential ||
        credential.credentialKeyId !== auth.keyId ||
        !isCredentialCurrentlyEligible(credential, now)) {
      throw new InvalidDeviceCredentialError();
    }

    const pepper = await deps.peppers.getPepper(credential.verifierKeyVersion);
    if (!pepper || !await verifyDeviceSecret(auth.secret, pepper, credential.verifierHashHex)) {
      throw new InvalidDeviceCredentialError();
    }

    // The gateway must re-check credential revocation and all device/mapping/
    // rights/retention conditions inside the same transaction as the writes.
    const outcomes = await deps.gateway.acceptBatch({
      credentialKeyId: auth.keyId,
      receivedAt: now.toISOString(),
      batch,
    });
    const safeOutcomes = sanitizeOutcomes(outcomes, batch);
    if (!safeOutcomes) {
      return json(503, { ok: false, error: "device_ingestion_unavailable" });
    }
    return json(202, { ok: true, outcomes: safeOutcomes });
  } catch (error) {
    if (error instanceof InvalidDeviceCredentialError) {
      return json(401, { ok: false, error: "invalid_device_credentials" });
    }
    if (error instanceof DeviceIngestionUnavailableError) {
      return json(503, { ok: false, error: "device_ingestion_unavailable" });
    }
    // Do not return provider/database errors, credential metadata or SQL text.
    return json(503, { ok: false, error: "device_ingestion_unavailable" });
  }
}
