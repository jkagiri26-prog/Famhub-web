import type { DevicePepperProvider } from "./contract.ts";

// Version labels are an allowlist, not arbitrary environment-variable names.
// Keep old secret mappings available while any active credential references them.
const PEPPER_SECRET_NAMES: Readonly<Record<string, string>> = {
  v1: "AGRI_DEVICE_PEPPER_V1",
};

export type SecretReader = (name: string) => string | undefined;

function decodeBase64UrlPepper(encoded: string): Uint8Array | null {
  // Require exactly 32 random bytes encoded as unpadded base64url (43 chars).
  if (!/^[A-Za-z0-9_-]{43}$/.test(encoded)) return null;
  try {
    const base64 = encoded.replace(/-/g, "+").replace(/_/g, "/") + "=";
    const binary = atob(base64);
    if (binary.length !== 32) return null;
    return Uint8Array.from(binary, (character) => character.charCodeAt(0));
  } catch {
    return null;
  }
}

export class EnvironmentDevicePepperProvider implements DevicePepperProvider {
  constructor(private readonly readSecret: SecretReader) {}

  async getPepper(keyVersion: string): Promise<Uint8Array | null> {
    const secretName = PEPPER_SECRET_NAMES[keyVersion];
    if (!secretName) return null;
    const encoded = this.readSecret(secretName);
    if (!encoded) return null;
    return decodeBase64UrlPepper(encoded);
  }
}
