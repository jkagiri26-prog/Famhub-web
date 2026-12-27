import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { isStrictTimestamp } from "./timestamp.ts";

Deno.test("strict timestamp accepts valid UTC, offsets and leap days", () => {
  assertEquals(isStrictTimestamp("2026-12-22T09:30:00Z"), true);
  assertEquals(isStrictTimestamp("2026-12-22T09:30:00.123456789+03:00"), true);
  assertEquals(isStrictTimestamp("2028-02-29T23:59:59-05:00"), true);
});

Deno.test("strict timestamp rejects impossible calendar and clock values", () => {
  const invalid = [
    "2026-02-30T09:30:00Z",
    "2025-02-29T09:30:00Z",
    "2026-12-22T24:00:00Z",
    "2026-12-22T09:30:60Z",
    "2026-12-22T09:30:00+24:00",
    "2026-12-22T09:30:00+01:60",
    "2026-12-22T09:30:00",
    "Dec 22 2026 09:30",
  ];
  for (const value of invalid) assertEquals(isStrictTimestamp(value), false, value);
});
