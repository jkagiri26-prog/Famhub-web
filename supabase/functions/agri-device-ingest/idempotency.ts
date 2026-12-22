import type { DeviceObservation } from "./contract.ts";

const encoder = new TextEncoder();

function canonicalObservation(observation: DeviceObservation): string {
  if (!observation.sourceMessageId ||
      !observation.observedAt ||
      !observation.channelKey ||
      !observation.unitCode ||
      !Number.isFinite(observation.value) ||
      (observation.sourceSequence !== null &&
        (!Number.isSafeInteger(observation.sourceSequence) || observation.sourceSequence <= 0)) ||
      (observation.reportedQuality !== null &&
        !["good", "suspect", "invalid"].includes(observation.reportedQuality))) {
    throw new TypeError("invalid_observation_for_hash");
  }

  // Explicit key order makes the hash independent of caller object insertion order.
  // batchId and server receivedAt are deliberately excluded: retries in a new
  // transport batch must still identify the same observation payload.
  return JSON.stringify({
    protocolVersion: 1,
    sourceMessageId: observation.sourceMessageId,
    observedAt: observation.observedAt,
    sourceSequence: observation.sourceSequence,
    channelKey: observation.channelKey,
    value: Object.is(observation.value, -0) ? 0 : observation.value,
    unitCode: observation.unitCode,
    reportedQuality: observation.reportedQuality,
  });
}

export function canonicalObservationPayload(observation: DeviceObservation): string {
  return canonicalObservation(observation);
}

export async function hashObservationPayload(observation: DeviceObservation): Promise<string> {
  const digest = new Uint8Array(
    await crypto.subtle.digest("SHA-256", encoder.encode(canonicalObservation(observation))),
  );
  return [...digest].map((byte) => byte.toString(16).padStart(2, "0")).join("");
}
