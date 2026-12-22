import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { EnvironmentDevicePepperProvider } from "./pepper.ts";

Deno.test("pepper provider resolves an allowlisted version to a 32-byte secret", async () => {
  const requested: string[] = [];
  const provider = new EnvironmentDevicePepperProvider((name) => {
    requested.push(name);
    return "BwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwc";
  });
  const pepper = await provider.getPepper("v1");
  assertEquals(requested, ["AGRI_DEVICE_PEPPER_V1"]);
  assertEquals(pepper?.length, 32);
  assertEquals(pepper?.[0], 7);
});

Deno.test("unknown key versions never select arbitrary environment variables", async () => {
  let reads = 0;
  const provider = new EnvironmentDevicePepperProvider(() => {
    reads++;
    return "BwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwc";
  });
  assertEquals(await provider.getPepper("AGRI_DEVICE_PEPPER_V1"), null);
  assertEquals(reads, 0);
});

Deno.test("missing or malformed secrets fail closed", async () => {
  const missing = new EnvironmentDevicePepperProvider(() => undefined);
  const malformed = new EnvironmentDevicePepperProvider(() => "not-a-valid-secret");
  assertEquals(await missing.getPepper("v1"), null);
  assertEquals(await malformed.getPepper("v1"), null);
});
