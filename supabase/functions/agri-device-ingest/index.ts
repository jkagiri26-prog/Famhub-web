import { PostgrestDeviceCredentialStore, PostgrestDeviceIngestionGateway } from "./database.ts";
import { handleDeviceIngestionRequest } from "./handler.ts";
import { EnvironmentDevicePepperProvider } from "./pepper.ts";

function readServerApiKey(): string | null {
  const secretKeysJson = Deno.env.get("SUPABASE_SECRET_KEYS");
  if (secretKeysJson) {
    try {
      const parsed: unknown = JSON.parse(secretKeysJson);
      if (typeof parsed === "object" && parsed !== null && !Array.isArray(parsed)) {
        const defaultKey = (parsed as Record<string, unknown>).default;
        if (typeof defaultKey === "string" &&
            defaultKey.startsWith("sb_secret_") &&
            defaultKey.trim() === defaultKey) {
          return defaultKey;
        }
      }
    } catch {
      // A malformed managed-key object fails closed; do not log secret material.
      return null;
    }
  }

  // Temporary compatibility for existing projects during legacy-key retirement.
  const legacyKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (legacyKey && legacyKey.trim() === legacyKey && legacyKey.length > 0) {
    return legacyKey;
  }
  return null;
}

const supabaseUrl = Deno.env.get("SUPABASE_URL");
const serverApiKey = readServerApiKey();

let handler: ((request: Request) => Promise<Response>) | null = null;
if (supabaseUrl && serverApiKey) {
  const databaseConfig = { supabaseUrl, serverApiKey };
  const dependencies = {
    credentials: new PostgrestDeviceCredentialStore(databaseConfig),
    peppers: new EnvironmentDevicePepperProvider((name) => Deno.env.get(name)),
    gateway: new PostgrestDeviceIngestionGateway(databaseConfig),
  };
  handler = (request) => handleDeviceIngestionRequest(request, dependencies);
}

Deno.serve((request: Request) => {
  if (!handler) {
    return new Response(
      JSON.stringify({ ok: false, error: "device_ingestion_not_configured" }),
      { status: 503, headers: { "Content-Type": "application/json; charset=utf-8" } },
    );
  }
  return handler(request);
});
