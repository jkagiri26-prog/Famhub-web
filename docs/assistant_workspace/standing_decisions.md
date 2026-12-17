# Standing Decisions and Non-Negotiable Constraints

**Status:** Canonical decision register  
**Last updated:** 2026-12-17  
**Repository:** `jkagiri26-prog/Famhub-web`  
**Working branch:** `Assistant_workspace`

This file records durable decisions and constraints that must be followed across chats, modules, and coding assistants. It is not a task log or a substitute for detailed architecture specifications.

## Authority and how to use this register

1. Read this file before planning, auditing, or implementing repository work. Also read the relevant detailed architecture document and the latest `current_chat.md`.
2. Treat decisions marked **LOCKED** or **APPROVED** as binding. Do not silently reinterpret, weaken, or reverse them.
3. If a task appears to conflict with a standing decision, stop and surface the conflict. Do not implement the conflicting approach until the user explicitly changes the decision.
4. The user is the authority for changing product policy and decisions with production, database, financial, legal, security, irreversible, or other material consequences.
5. ChatGPT may make reasonable lower-impact architecture and design choices within these constraints. Document assumptions and rationale; do not repeatedly ask the user to decide routine details.
6. A newer decision supersedes an older one only when it explicitly says what it replaces. Update this register when a decision is changed; do not leave contradictory active rules.
7. This register is the concise index of binding decisions. Detailed schemas, implementation guidance, and phase-specific requirements belong in their relevant architecture/module documents.

## 1. Product identity and technical naming

**Status: LOCKED**

- The user-facing product and business brand is **Vunio**. FAMHUB is historical and must not be used as the current product brand.
- Technical identifiers in code, database objects, APIs, storage keys, and internal namespaces must be brand-neutral. Avoid embedding either `vunio` or `famhub` in new technical identifiers.
- User-facing branding should be configurable where appropriate.
- Prefer Cloudflare Pages and Workers over Vercel for hosting and edge workloads.

## 2. Identity, entities, and operations

**Status: LOCKED — detailed specification:** `docs/architecture/identity-and-operations.md`

- A user is an account. Each user receives an automatically created, protected Personal Entity; the user must not rename or delete it.
- Organisation Entities are separate top-level identities. A registrant or manager is not automatically the organisation's legal owner.
- Farms, businesses, agrovets, branches, and similar real-world activities are Operations under an Entity, not alternative account identities.
- Entity membership and permissions are entity-scoped. Keep ownership, primary contact, management, selling, and payment-receiving capabilities distinct.
- Active context and workspace access must be scoped to the selected Entity.

## 3. Subscriptions, entitlements, and Finance

**Status: APPROVED**

- Subscriptions and entitlements belong to Entities, not individual managers or users.
- Finance is authoritative for financial records. Do not create a competing ledger or duplicate financial source of truth.
- Entitlement keys use lowercase dot-separated naming.
- A feature must check the appropriate entitlement at the authoritative boundary; client-side hiding alone is not enforcement.

## 4. Marketplace launch boundaries

**Status: APPROVED — initial launch policy**

- The initial marketplace provides listings and discovery.
- Buyer-seller order payments take place outside Vunio in the initial launch.
- Vunio must not collect, hold, pool, settle, or refund buyer-seller order funds under this initial model.
- Contact Unlock is a separate Finance/M-Pesa payment for access to seller contact details; it is not the buyer-seller order payment.
- Seller identity is the Entity, not an individual farm or Operation. Listing creation must explicitly identify the seller Entity.
- Public listing reads must not expose drafts, inactive, or otherwise non-public listings. Review anonymous access policies carefully; a blanket `USING (true)` is not acceptable if it exposes non-public rows.

## 5. Agritech security and device sharing

**Status: APPROVED**

- RLS and realistic authorization tests are part of the definition of done for new database features.
- Existing Agritech tables require a deliberate, separately controlled RLS-hardening process before client integration or API exposure. Classify tables, design least-privilege policies and grants, and test allowed and denied access; do not blindly enable RLS on every table.
- Server-only tables may remain inaccessible to clients when protected by narrow, documented server-side access paths.
- Device sharing must distinguish device ownership, lead/operator authority, participating farmers' usage rights, physical access, data visibility, scheduling, and command permissions.
- Sharing must be revocable, auditable, and scoped to the agreed device, location, period, and permitted functions.

## 6. Refer & Earn product and attribution policy

**Status: APPROVED**

- Do not describe referral rewards as a wallet or stored-value product. Use terms such as **eligible referral rewards** and **request referral reward payout**.
- A payout is a request; do not imply it is an immediate M-Pesa transfer.
- Referral attribution uses a seven-day server-side session whose clock starts when the server creates the session after a referral link is opened, not when the code is generated or shared.
- An expired session may be renewed by reopening the same link if the user has not already been attributed.
- Claim pending attribution only after the user's profile exists.
- Preserve existing referral codes, completed referrals, and Finance records during attribution hardening. The referral activation gate remains off until separately approved.
- Do not expose referral tables directly to clients as a shortcut around the approved server gateway.

## 7. Production, database, financial, and irreversible changes

**Status: LOCKED GOVERNANCE RULE**

- Do not execute production changes, database migrations, financial operations, legal commitments, deployments, or other irreversible/high-impact actions without the user's explicit approval.
- Planning, code review, and preparation do not constitute approval to execute.
- A report push to `Assistant_workspace` is not permission to push implementation code to `main`, merge a pull request, or deploy.
- Keep implementation changes separate from shared handover/report updates. Review the implementation report before requesting or taking the next approved release step.

## 8. Assistant collaboration and review

**Status: APPROVED WORKFLOW**

- This workspace is a shared conversation and handover channel for the user and ChatGPT, with coding assistants contributing where their local/runtime capabilities are needed.
- Push important instructions, decisions, progress updates, findings, and reports promptly and incrementally to `Assistant_workspace`.
- ChatGPT should directly inspect, plan, implement, review and audit repository changes wherever connected GitHub/backend tools are sufficient. Avoid unnecessary handoffs for routine repository work.
- Coding assistants should focus on uncommitted local state, device/runtime testing, unavailable toolchains, specialist access, or other execution ChatGPT cannot perform or verify.
- Preserve the existing branch, reporting, documentation and review workflow. Faster direct execution does not authorize abandoning `Assistant_workspace`, bulk-merging its divergent history, or bypassing approvals.
- Repository access does not imply access to uncommitted local changes, production secrets, or every live runtime behaviour. State these limits and request targeted evidence when necessary.
- The user retains approval authority for production database changes, main-branch pushes/merges, deployments, financial/legal actions, irreversible changes and other high-impact decisions.

## 9. Project documentation and reporting

**Status: APPROVED ONGOING RESPONSIBILITY**

- ChatGPT is responsible for building and maintaining broad, accurate, useful project documentation, not only architecture notes or developer-facing technical references.
- Documentation audiences include developers and coding assistants, project owners and coordinators, stakeholders, partners, funders, public-sector collaborators, and ordinary users.
- Documentation deliverables may include architecture and technical references, module specifications, setup and operations guides, security and integration references, implementation status, progress reports, release notes, project overviews, non-technical explanations, user guides, FAQs, presentations or briefing material where useful.
- Progress reports should distinguish completed work, work in progress, planned work, blockers, risks, decisions needed, and next steps. Never present planned or partially implemented capabilities as already available.
- Ordinary-user explanations must use accessible language, explain the problem Vunio addresses and what people can actually do, and avoid unnecessary technical jargon.
- Documentation must be grounded in the repository, verified implementation, approved decisions, and clearly identified evidence. Separate current reality from target architecture, proposals, assumptions, and future plans.
- Record not only what was decided or built, but also the important rationale where it helps prevent future misunderstanding or regression.
- Keep documentation organized by audience and purpose, cross-link related material, avoid unnecessary duplication, and update affected documents as the project changes.
- ChatGPT should identify documentation gaps during planning, implementation review, and audits, and maintain the relevant documentation as part of the normal development workflow.

## 10. Project module and service tracking

**Status: APPROVED ONGOING WORKFLOW**

- Maintain a living register of all project modules and services, including active, completed, planned, paused, blocked, proposed, and deprecated work.
- The register must distinguish implemented, verified operational, and fully completed scope; code presence or a successful build alone is not proof of completion.
- Update the register when scope or status materially changes, with dates and evidence links where available.
- Keep the register as the high-level progress index; detailed specifications, task reports, and technical documentation remain in dedicated documents.
- Review the register during project-wide audits and planning so intended work and unfinished modules remain visible.

**Register:** `docs/assistant_workspace/project_register.md`

## 11. Production-first controlled updates

**Status: APPROVED DELIVERY PREFERENCE — does not override explicit approval gates**

- Avoid unnecessary prolonged test-environment setup when a small, evidence-backed production update is the safer and more practical route.
- Prefer direct read-only production inspection, small additive changes, explicit preflight checks, a narrow blast radius, a recovery/rollback plan and immediate post-change verification.
- Production is never a test environment. Do not seed production with fake records or use live users/devices to test unverified behavior.
- Low-risk, reversible updates may use a proportionate validation path. Security, authorization, RLS, views, SECURITY DEFINER functions, data migrations, destructive or high-impact changes require stronger validation and explicit user approval.
- A successful migration command is not proof of correct runtime behavior. Verify actual catalog state and supported request paths, including negative authorization cases where relevant.
- Record exact migration/version, preflight evidence, post-change results and any remaining limitations in the repository.
- This preference does not grant blanket authorization for production DDL/security changes, main-branch pushes/merges, deployments, financial/legal actions or irreversible/high-impact operations. The existing explicit-approval rule in section 7 remains binding.

## 12. User-programmable Agritech devices

**Status: APPROVED PRODUCT REQUIREMENT; governed implementation**

- Users must be able to configure and, where supported, program installed devices rather than being limited to fixed vendor behavior.
- The product must plan for three complementary paths: beginner-friendly visual rules, AI-assisted natural-language-to-draft configuration/programs, and advanced code/SDK tooling.
- AI-generated or user-written programs are drafts, not permissions. No program may execute or deploy to a real device until compatibility, validation, risk review, approval, device/operator authority and runtime scope checks pass.
- Use the existing Agritech R0–R5 governance. Unreviewed code remains isolated; no privileged Vunio credentials or unrestricted infrastructure access; R4 actuation remains disabled by default and the first pilot remains monitoring-only.
- Preserve exact-version approvals, artifact integrity, sandboxing, simulation, monitoring, audit, revocation and rollback. Ownership, operator authority, data rights and entitlements remain separate.
- Plan all three programming paths architecturally, but sequence delivery from secure device visibility/passive monitoring to bounded visual rules and AI-assisted drafts, simulation, and only later advanced executable code after isolation/security controls are proven.
- Make the Studio outcome-driven rather than code-first: farmers begin with farm goals/tasks, while the platform maps requests to exact verified device capabilities and clearly identifies missing hardware, permissions, connectivity and costs.
- Organize the experience into six connected areas: Device Manager, Automation Studio, Simulation Lab, AI Farm Technology Assistant, Innovation Hub, and Governance and Safety Centre. These are product areas, not separate authority systems.
- Device profiles must explain model/revision/firmware, verified versus enabled capabilities, installation, owner/custodian/operator, sharing and data scope, connectivity/health, approved program version and maintenance history.
- The AI assistant may draft, explain, clarify and diagnose, but may never approve itself, change a live program, expand permissions or deploy. It must identify assumptions, risks, unsupported capabilities and safe alternatives.
- Provide virtual devices, synthetic data, failure scenarios and low-cost learning before hardware purchase. Clearly distinguish simulation evidence from field/safety evidence.
- Plan farm-wide integration with existing farm activities, weather, crop observations, water records and equipment maintenance without duplicating authoritative domains. Assess chained/multi-device effects at their highest credible risk.
- Design for older phones, low bandwidth, intermittent connectivity, offline drafting with safe revalidation, English/Kiswahili and optional voice guidance.
- Support farmer-owned, shared/cooperative, rented, sponsored, manufacturer-provided and technician-managed devices while keeping title, custody, authority, data rights and financial obligations distinct.
- Enable future templates, integrations, training and technician/developer services through governed discovery; use existing Finance/Marketplace authorities rather than a second ledger. Publication or payment is not approval.
- Sequence delivery from secure device visibility and passive monitoring to bounded visual rules, AI drafts, simulation, advanced code only after sandbox and integrity controls, then the wider ecosystem. Physical automation remains a separate R4 programme.
- Detailed specification: `docs/architecture/agritech-a50-user-programmable-device-studio.md`. The expanded product direction also requires outcome-driven workflows, the six connected Studio areas, virtual-device learning, diagnostics, farm-wide integration, inclusive low-bandwidth access and a governed innovation/service ecosystem. The immediate engineering priority is A3.1 secure ingestion and validation, not a broad Studio UI/runtime. This requirement does not authorize implementation, production changes, hardware purchases or deployment.

## Change log

- **2026-12-17:** Recorded the user-programmable Agritech device requirement and its governed three-path design; see A50.\n- **2026-12-17:** Added the production-first controlled-update preference without weakening explicit approval gates.
- **2026-12-09:** Initial register created from durable user-approved product, architecture, security, governance, and collaboration decisions already established in project discussions. Detailed source documents remain authoritative for their specific implementation details.


### 13. Agricultural automation opportunity register

Maintain a broad, evolving register of candidate farm workflows so the Agritech Studio is not designed around irrigation or crop production alone. Include water management and irrigation; livestock feeding, watering and care; farm security and safety; spraying and other crop applications; soil/crop/environment monitoring; equipment, energy and infrastructure; post-harvest/storage/logistics; and inclusive farm-operation workflows.

Treat these as discovery and research opportunities, not current capabilities or unconditional delivery commitments. Evaluate each against farmer value, affordability, device compatibility, connectivity, data rights, owner/operator authority, maintenance, accessibility and safety. Capture manual/low-cost alternatives so farmers without automation hardware are not excluded.

Use a maturity ladder: record → observe → alert → advise → farmer-confirmed assist → supervised automation → autonomous operation only where specifically justified and approved. This ladder does not replace R0–R5 risk classification. Spraying, feed dispensing, pumps/valves, motors, gates and other physical mechanisms require individual hazard analysis and separate governance. R4 remains disabled by default, R5 prohibited by default, and the first pilot monitoring-only. AI-generated instructions never authorize or deploy an action.


### 14. Agritech workforce and operations

**Status: APPROVED FUTURE OPERATING-MODEL REQUIREMENT; planning only**

- Design Agritech to support a future mix of Vunio product/operations staff, software and IoT developers, embedded/firmware specialists, field technicians, agricultural specialists, safety/security reviewers, farmer support/trainers, data-quality analysts, manufacturers and service partners.
- Do not assume every role must be a direct employee. A small central team may work with vetted independent technicians, local service businesses, cooperatives, institutions and manufacturers under defined scopes and accountability.
- Plan role-specific competence profiles, practical training/assessment, verifiable scoped authorization records, refreshers and clear escalation. Vunio training must not be represented as a substitute for statutory licences, professional registration or manufacturer authorization.
- Keep site access, device operation, data rights, program authorship, safety review, approval and deployment authority distinct. Apply least privilege, audit, farmer consent and independent review for material-risk work.
- Establish documented installation, commissioning, handover, maintenance, repair, incident, complaint and decommissioning procedures, with transparent costs and realistic service coverage.
- Grow regional coverage and employment opportunities only as demand, training capacity, parts availability, affordability and service quality are demonstrated.
- Reuse existing identity, Entity, authority, audit, workflow, Finance and Marketplace systems; do not create parallel permission, identity, ledger or safety-approval systems.
- Detailed future framework: `docs/architecture/agritech-a50-user-programmable-device-studio.md`, section 20. This decision is not a hiring, contracting, certification, marketplace-launch or spending authorization.


### 15. Agritech implementation quality: reliability, simplicity and affordability

**Status: APPROVED ENGINEERING REQUIREMENT; applies to future implementation**

- Design for reliability, maintainability, security and low total cost of ownership from the beginning. Do not defer failure handling, monitoring, recovery or cost controls until after launch.
- Plan each implementation slice before coding: farmer outcome, scope, dependencies, existing contracts to reuse, failure cases, operational owner, cost assumptions and measurable acceptance tests.
- Prefer modular components and clear contracts; avoid premature microservices, duplicate data sources, parallel identity/permissions/ledger/audit systems and unnecessary paid dependencies.
- Reuse existing Vunio identity, Entity, authority, subscriptions, Finance, Marketplace, farm-management, audit and workflow foundations when verified fit and secure.
- Design for intermittent power and connectivity: bounded local buffering, idempotent ingestion, safe retries, stale/replay detection, safe reconnect behavior and useful manual alternatives. Never replay expired or revoked physical commands.
- Manage total lifecycle cost: hardware, installation, connectivity, power, cloud/compute, storage, retention, maintenance, spares, support, training and decommissioning. Use quotas, budgets, sampling/retention controls and transparent farmer pricing.
- Build observability, data freshness, bounded retries, recovery, backup/restore tests, staged rollout and rollback into the design. Never represent stale readings or unconfirmed actions as current/successful.
- Security and safety are non-negotiable. Cost optimization cannot weaken RLS/ACL, least privilege, tenant isolation, secret handling, local interlocks, manual override, emergency stop, audit or independent high-risk review.
- Validate foundations and runtime behavior in safe test environments; never use production as a test environment. Expand in evidence-backed phases.
- Full engineering specification and acceptance checklist: `docs/architecture/agritech-a50-user-programmable-device-studio.md`, section 21. This requirement does not authorize a particular implementation, paid resource, production change or deployment.
