# Vunio Documentation

> **Entry point for the Vunio project documentation.**

Vunio is the current product and company name. Older documents may retain the historical FAMHUB name; preserve those names when referring to historical artifacts, but use Vunio for current product documentation.

## Documentation authority

The `main` branch is the authoritative, consolidated project record for accepted work. It must describe the final approved design and the implementation state that has actually been evidenced.

Development, feature, investigation and release branches are working sources. They may contain proposals, decisions, code, tests and validation evidence that have not yet been reconciled into `main`. A branch document is not automatically authoritative merely because it exists or has a successful commit.

See [Documentation Governance](DOCUMENTATION_GOVERNANCE.md) for the required lifecycle, status vocabulary and branch-to-main reconciliation rules.

## Find documentation by subject

The repository's existing documentation is being progressively classified. Until the inventory and reconciliation are complete, use these existing locations:

| Area | Existing location / starting points |
|---|---|
| Platform architecture and standards | [Feature/module architecture standard](FAMHUB_FEATURE_MODULE_ARCHITECTURE_STANDARD.md), [application architecture audit](FAMHUB_APPLICATION_ARCHITECTURE_AUDIT.md), [runtime architecture verification](FAMHUB_RUNTIME_ARCHITECTURE_VERIFICATION.md) |
| Identity and access | [Frontend identity/context alignment audit](FAMHUB_FRONTEND_IDENTITY_CONTEXT_ALIGNMENT_AUDIT.md), [admin authorization verification](FAMHUB_ADMIN_AUTHORIZATION_VERIFICATION.md) |
| Backend schemas | [Backend schemas](Backend%20schemas/) |
| Domain and commercial mapping | [Mapping](mapping/) |
| Finance | [Finance](finance/) |
| Subscription | [Subscription](subscription/) |
| Agritech | [Architecture records](architecture/) and [Assistant workspace records](assistant_workspace/) |
| Operational runtime | [Runtime operations handbook](RUNTIME_OPERATIONS_HANDBOOK.md), [operational limits](RUNTIME_OPERATIONAL_LIMITS.md) |
| Historical audits and investigations | Root-level audit/investigation reports and domain report folders; classify before treating as current authority |

This is a navigation aid, not a declaration that every linked audit is current architecture.

## Documentation status

Every substantive implementation record must distinguish design approval from actual implementation, test validation and production deployment. Do not describe work as production-verified without production evidence.

The documentation inventory and branch reconciliation are ongoing. Existing files are not silently moved, renamed or discarded as part of this initial governance entry point.

## Governance and branch audit

- [Documentation governance](DOCUMENTATION_GOVERNANCE.md) — rules for the authoritative project record and branch-to-main reconciliation.
- [Branch documentation audit (2027-01-02)](BRANCH_DOCUMENTATION_AUDIT_2027-01-02.md) — initial read-only findings on records present in accessible branches but absent from `main`.
