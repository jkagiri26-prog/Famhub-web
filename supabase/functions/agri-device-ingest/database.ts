import {
  DeviceIngestionUnavailableError,
  type CredentialVerifierRecord,
  type DeviceCredentialStore,
  type DeviceIngestionBatch,
  type DeviceIngestionGateway,
  type DeviceIngestionOutcome,
} from "./contract.ts";
import {
  mapDeviceCredentialRow,
  type DeviceCredentialDatabaseRow,
} from "./credential-row.ts";

type RpcName =
  | "lookup_device_credential_verifier"
  | "ingest_device_batch";

export type DeviceDatabaseConfig = {
  supabaseUrl: string;
  serverApiKey: string;
  fetcher?: typeof fetch;
};

function validateBaseUrl(value: string): string {
  let url: URL;
  try {
    url = new URL(value);
  } catch {
    throw new TypeError("invalid_supabase_url");
  }
  const localHttp = url.protocol === "http:" &&
    (url.hostname === "localhost" || url.hostname === "127.0.0.1");
  if ((url.protocol !== "https:" && !localHttp) ||
      url.username || url.password || url.search || url.hash ||
      (url.pathname !== "/" && url.pathname !== "")) {
    throw new TypeError("invalid_supabase_url");
  }
  return url.origin;
}

class AgritechRpcClient {
  private readonly baseUrl: string;
  private readonly fetcher: typeof fetch;

  constructor(
    private readonly serverApiKey: string,
    config: DeviceDatabaseConfig,
  ) {
    if (!serverApiKey || serverApiKey.trim() !== serverApiKey) {
      throw new TypeError("missing_service_role_key");
    }
    this.baseUrl = validateBaseUrl(config.supabaseUrl);
    this.fetcher = config.fetcher ?? fetch;
  }

  async call(name: RpcName, args: Record<string, unknown>): Promise<unknown> {
    let response: Response;
    try {
      const headers = new Headers({
        apikey: this.serverApiKey,
        "Content-Type": "application/json",
        Accept: "application/json",
        "Accept-Profile": "agri_tech_lab",
        "Content-Profile": "agri_tech_lab",
      });
      // New Supabase secret keys are not JWTs and must be sent only as apikey.
      // Legacy service_role JWT keys also need Authorization until they are retired.
      if (!this.serverApiKey.startsWith("sb_secret_")) {
        headers.set("Authorization", `Bearer ${this.serverApiKey}`);
      }
      response = await this.fetcher(
        `${this.baseUrl}/rest/v1/rpc/${name}`,
        {
          method: "POST",
          headers,
          body: JSON.stringify(args),
        },
      );
    } catch {
      throw new DeviceIngestionUnavailableError();
    }

    if (!response.ok) {
      // Never forward PostgREST bodies, SQL details or credential metadata.
      throw new DeviceIngestionUnavailableError();
    }
    try {
      return await response.json();
    } catch {
      throw new DeviceIngestionUnavailableError();
    }
  }
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

export class PostgrestDeviceCredentialStore implements DeviceCredentialStore {
  private readonly rpc: AgritechRpcClient;

  constructor(config: DeviceDatabaseConfig) {
    this.rpc = new AgritechRpcClient(config.serverApiKey, config);
  }

  async findByCredentialKeyId(keyId: string): Promise<CredentialVerifierRecord | null> {
    const result = await this.rpc.call("lookup_device_credential_verifier", {
      p_credential_key_id: keyId,
    });
    if (!Array.isArray(result) || result.length > 1) {
      throw new DeviceIngestionUnavailableError();
    }
    if (result.length === 0) return null;
    if (!isRecord(result[0])) throw new DeviceIngestionUnavailableError();

    const mapped = mapDeviceCredentialRow(result[0] as DeviceCredentialDatabaseRow);
    if (!mapped) throw new DeviceIngestionUnavailableError();
    return mapped;
  }
}

const OUTCOME_CODES = new Set([
  "duplicate_payload",
  "message_id_conflict",
  "unsupported_channel",
  "invalid_measurement",
  "timestamp_out_of_range",
  "mapping_unavailable",
  "rights_unverified",
  "retention_blocked",
  "device_not_operational",
  "rate_limited",
  "temporarily_unavailable",
]);

function mapGatewayOutcomes(value: unknown): DeviceIngestionOutcome[] {
  if (!Array.isArray(value)) throw new DeviceIngestionUnavailableError();
  return value.map((item) => {
    if (!isRecord(item) ||
        Object.keys(item).some((key) => ![
          "source_message_id", "status", "code",
        ].includes(key)) ||
        typeof item.source_message_id !== "string" ||
        !["accepted", "duplicate", "rejected", "conflict"].includes(String(item.status)) ||
        (item.code !== undefined &&
          (typeof item.code !== "string" || !OUTCOME_CODES.has(item.code)))) {
      throw new DeviceIngestionUnavailableError();
    }
    return {
      sourceMessageId: item.source_message_id,
      status: item.status as DeviceIngestionOutcome["status"],
      ...(item.code === undefined ? {} : {
        code: item.code as DeviceIngestionOutcome["code"],
      }),
    };
  });
}

export class PostgrestDeviceIngestionGateway implements DeviceIngestionGateway {
  private readonly rpc: AgritechRpcClient;

  constructor(config: DeviceDatabaseConfig) {
    this.rpc = new AgritechRpcClient(config.serviceRoleKey, config);
  }

  async acceptBatch(input: {
    credentialKeyId: string;
    receivedAt: string;
    batch: DeviceIngestionBatch;
    payloadHashes: Array<{ sourceMessageId: string; payloadHashHex: string }>;
  }): Promise<DeviceIngestionOutcome[]> {
    if (input.payloadHashes.length !== input.batch.observations.length ||
        input.payloadHashes.some((entry, index) =>
          entry.sourceMessageId !== input.batch.observations[index]?.sourceMessageId ||
          !/^[a-f0-9]{64}$/.test(entry.payloadHashHex)
        )) {
      throw new DeviceIngestionUnavailableError();
    }

    const result = await this.rpc.call("ingest_device_batch", {
      p_credential_key_id: input.credentialKeyId,
      p_received_at: input.receivedAt,
      p_batch: input.batch,
      p_payload_hashes: input.payloadHashes,
    });
    return mapGatewayOutcomes(result);
  }
}
