// Fail-closed placeholder for A3.2.
// The handler contract is intentionally not wired to production data access yet.
// Do not deploy this function as an active ingestion endpoint until the
// credential verifier, managed pepper provider and transactional DB gateway
// are implemented and all release gates have passed.

Deno.serve((_req: Request) => new Response(
  JSON.stringify({ ok: false, error: "device_ingestion_not_configured" }),
  { status: 503, headers: { "Content-Type": "application/json; charset=utf-8" } },
));
