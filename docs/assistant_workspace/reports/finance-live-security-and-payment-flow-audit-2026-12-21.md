# Finance live security and payment-flow audit — 21 December 2026

**Scope:** read-only review of production Finance schema, payment RPCs, M-Pesa Edge Functions, subscription billing source and Finance documentation.  
**Production project:** erbxiqdfjmqnoeyjupru.  
**Change boundary:** no financial records, schema, permissions, M-Pesa settings, secrets, deployments or payment flows were changed.

## 1. Live Finance schema posture

Production catalogue inspection found 13 Finance tables and 10 views.

| Check | Result |
|---|---:|
| Finance tables | 13 |
| Tables with RLS enabled | 13 |
| Tables with at least one policy | 9 |
| Tables with no policy | 4 |
| Finance functions | 39 |
| SECURITY DEFINER functions | 36 |
| Functions without explicit search_path | 0 |
| Functions executable by anon | 1 |
| Functions executable by authenticated | 8 |
| Functions executable by service_role | 22 |
| Finance triggers | 14 |

- Finance schema USAGE is denied to anon and granted to authenticated/service_role.
- No direct table INSERT, UPDATE or DELETE privileges exist for anon, authenticated or service_role.
- Authenticated has SELECT grants on accounting_periods, journal_lines, journals, ledger_accounts, obligation_settlements and obligations.
- Authenticated has limited column-level SELECT on finance.payments (notably excluding verification_metadata). This supports the security_invoker payment collection view without granting all payment columns.
- Authenticated has no direct SELECT on payment_attempts or payment_methods. The payment status is returned through a narrow RPC; provider token references remain service-side.
- service_role has SELECT access to internal payment attempts, methods, payments and provider_events, plus reporting/base tables. Writes remain through guarded service-only functions.
- All 10 Finance views are marked security_invoker=true. v_payment_attempt_monitoring is not granted to authenticated or service_role; v_verified_payment_collections is granted to authenticated and its required payment columns are granted individually.
- The four no-policy tables are events, provider_events, referral_account_settings and subscription_cycles. They remain private; no direct client grants were found.
- finance.guard_closed_period_journal() is a SECURITY DEFINER trigger function with default PUBLIC EXECUTE. It is trigger-attached, not an intended RPC. Revoke PUBLIC/client EXECUTE as a narrowly tested defence-in-depth correction; no revoke was performed.

Overall, the Finance data boundary is substantially tighter than a broad table-write API: client roles are read-only on a small set of Entity-scoped data and all financial mutations are mediated by functions.

## 2. Entity-read and profile-state rules

The RLS helper finance.user_can_read_entity(entity_id) checks:
- caller profile is mapped from auth.uid();
- active Entity membership;
- profile is_active=true and account_status='active'.

It does not require the Entity to equal the current A2.7T Auth-session-bound active Entity context, and it does not check deleted_at. Several reporting tables use this helper.

Other direct policies on obligations and obligation_settlements check active Entity membership for payer/payee, but do not independently check profile is_active/account_status or current session-bound Entity context. The same pattern appears in the limited-column payments policy. This may be an intentional "all active Entity members may read Finance records" rule, but it is not yet documented as the Finance read contract.

The payment initiation/status functions also use core.current_profile_id() plus membership checks. core.current_profile_id() maps auth.uid() to a profile but does not itself enforce profile active/account status. In particular:
- finance.request_mpesa_attempt requires active can_manage membership, but does not independently check users.profiles.is_active/account_status.
- finance.claim_mpesa_attempt_safe has the same profile-state dependency.
- finance.request_annual_subscription_mpesa_attempt checks Entity manager authority and subscription cycle consistency, but relies on core.current_profile_id() without an explicit active-profile check.
- finance.get_payment_attempt_status checks active payer membership but does not require can_manage or active profile status.

Potential fail-closed gap: if an app profile is deactivated while an existing Supabase Auth session remains valid and its Entity membership row remains active, these paths may continue to read or initiate. This is not proven exploitable from catalogue inspection alone. Before enabling real payments, test a deactivated/blocked profile with a still-valid Auth session and decide whether all Finance user-facing reads/writes must bind to the exact A2.7T session-bound active Entity context. Do not assume Entity membership alone is the final Finance authorization contract.

## 3. Finance ledger and M-Pesa finalization

The core Finance M-Pesa path is strong in several important areas:

- finance.request_mpesa_attempt locks the obligation, checks payer Entity manager membership, platform payee, KES currency, allowed charge classification, tax-treatment gate, remaining balance and idempotency. Contact unlock additionally requires the buyer's active individual Entity and a matching pending unlock.
- finance.claim_mpesa_attempt_safe locks the attempt and obligation and claims only eligible KES platform-owned obligations with approved charge codes.
- stk-push claims before provider submission. It does not resubmit an attempt whose claim is processing/unknown; it has in-memory synthetic tests for single submission and claim races.
- mpesa_callback does not trust the Daraja callback alone. It queries Daraja STK Query independently, compares CheckoutRequestID, result code, amount, currency and receipt, and quarantines conflicts.
- finance.record_mpesa_verification_evidence records callback plus independent provider-query evidence and rejects inconsistent/replayed receipt evidence.
- finance.finalize_mpesa_payment requires that evidence, checks the exact attempt/obligation/platform entity/charge classification, prevents receipt reuse, records the Finance payment, posts the balanced journal, settles the obligation, and activates a matching contact unlock when applicable.
- Provider events, payments, settlements, posted journals and Finance events have append-only or immutable-history guards.
- Financial writes are service-role functions; the client cannot directly insert or update Finance ledger tables.

No Finance payments, payment attempts or provider events exist in production. The catalogue currently shows one obligation and one subscription cycle; no record contents were read. Commerce orders, Commerce payments and Commerce payment requests are also all zero.

## 4. M-Pesa callback credential exposure

The deployed mpesa_callback Edge Function has verify_jwt=false and authenticates using MPESA_CALLBACK_SECRET supplied in the callback URL query parameter (?key=...). stk-push embeds the same global secret in every callback URL.

The secret comparison is constant-time after SHA-256 digesting, and the handler independently queries Daraja before finalization. These are good controls. However, a single reusable global callback secret in a URL can be exposed through provider request logs, URL logging, diagnostics or copied callback URLs. If leaked, it can be replayed across all attempts to trigger callback processing and provider queries, even though independent provider evidence prevents a simple forged success.

Recommended before meaningful live payment volume:
- replace the reusable global callback URL key with a per-attempt, short-lived callback capability/token bound to one payment attempt and CheckoutRequestID;
- store only a verifier/hash or derive a scoped token with a managed server key; never store or log raw callback tokens;
- make the token one-use or idempotently finalizable, expire it, and invalidate it after finalization;
- retain independent Daraja STK Query and exact amount/receipt/reference checks;
- treat IP allowlisting as an additional layer only, not the primary authenticator.

No callback secret was read or changed.

## 5. Subscription billing is deliberately not live

The repository contains a separate subscription-billing Edge Function and tests. It is not present in the active production Edge Function inventory. Its design:
- accepts only subscriptionCycleId, phone and idempotencyKey from the client;
- calls finance.request_annual_subscription_mpesa_attempt, which validates the pending Entity-owned subscription cycle, active subscription, invoice and Finance obligation;
- uses the shared M-Pesa orchestration;
- calls finance.confirm_annual_subscription_payment as a service-role-only atomic finalization-plus-activation boundary.

The new Daraja callback authenticator currently supports only mode "disabled" and rejects callbacks; no approved Safaricom callback-authentication protocol is implemented in that new boundary. This is deliberately fail-closed. The separate subscription-billing Edge Function is not deployed, and the user has explicitly deferred subscriptions/upgrades. Keep it undeployed and do not issue subscription payment requests or activate the purchase flow until explicitly approved.

The active stk-push function handles platform Finance obligations/contact unlocks and retains a legacy Commerce order branch. The legacy branch writes commerce.payment_requests and commerce.payments rather than Finance. Those tables currently have zero rows. This is a separate legacy payment path, not the Finance ledger. Given the locked Finance-authoritative architecture and the current Marketplace model where buyer/seller funds remain outside Vunio, confirm the legacy branch is retired or intentionally retained before enabling any new merchant-order payment UI. Do not silently migrate or delete it.

## 6. Outbox and referral worker

- finance.events is an immutable Finance outbox; production currently has zero rows.
- referrals.process_pending_finance_events is called through the active referral-finance-worker Edge Function, which authenticates a dedicated worker secret and uses service_role.
- Referral finance event consumptions currently total zero; the referral gate remains separately controlled.
- system.subscription_event_consumptions and failures are present but empty. No separate subscription-event worker or cron job was found. Subscription activation is instead represented by the repo-only subscription-billing path's service-only confirm_annual_subscription_payment wrapper. Keep this distinction clear; do not assume the inbox tables are being processed.
- The only active pg_cron job found is referral-link-rate-limit-prune. No M-Pesa reconciliation job was found. A reconciliation/recovery process for unknown provider outcomes should be included in the eventual payment operations plan.

## 7. Accounting controls and deferred decisions

- Monthly accounting periods are calendar-month periods in Africa/Nairobi, stored in UTC. The 2027 calendar is documented and must not be auto-created; periods are created only through the approved authenticated Finance operation.
- 2026 is a short initial operating period (November–December).
- Year-end closing remains explicitly disabled. No retained-earnings/equity account exists in the production chart of accounts, and the decisions in docs/finance/YEAR_END_DECISIONS.md remain unapproved. Do not implement closing/opening journals until Finance/accounting approval is recorded.
- Existing monthly reports use posted journal lines only and separate Entity, period and currency. No second ledger should be introduced.

## 8. Prioritized next work

1. **Before payment enablement:** remove the global callback secret from URLs by adopting a scoped per-attempt callback token; retain provider-query evidence.
2. **Before payment enablement:** add explicit active-profile/session-context checks to Finance user RPCs and settle the read contract for all Entity members versus active Entity context. Test deactivated/blocked profiles with still-valid Auth sessions.
3. **Before subscription enablement:** keep subscription-billing undeployed until callback authentication is implemented and its end-to-end test passes. Confirm the dedicated annual-cycle request and atomic confirmation path remain the only subscription-payment route.
4. **Before merchant-order payments:** decide whether the legacy Commerce payment path is retired or migrated to Finance; never create parallel payment truth.
5. Add a reconciliation path for pending/unknown M-Pesa outcomes and test retry/recovery without duplicate provider submissions or ledger postings.
6. Revoke unnecessary PUBLIC EXECUTE from finance.guard_closed_period_journal() after a disposable trigger regression test.
7. Keep year-end close disabled pending accounting decisions.

## 9. Explicitly not done

No Finance code, SQL, migration, function ACL, RLS policy, M-Pesa secret, callback URL, payment, subscription, accounting period, journal, referral gate, deployment or production record was changed. This report is read-only audit evidence and design guidance only.
