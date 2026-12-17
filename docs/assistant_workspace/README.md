# Assistant Workspace

A lightweight shared handover space for the human, ChatGPT, and coding assistants working on this repository. It is a shared conversation channel, not merely a place for final reports.

## Files

- `standing_decisions.md` — canonical binding decisions and non-negotiable constraints. Read before planning, auditing, or implementation.
- `project_register.md` — living inventory of modules and services, including planned work, status, dependencies, and completion evidence.
- `current_chat.md` — the active shared conversation, handover, current task, progress, and next steps.
- `archive/` — completed conversations and handovers, grouped by module or type of work. Put dates inside entries, not in folder names.

## Working rules

1. Read the latest `current_chat.md` before starting work.
2. Treat this workspace as the shared chat. Put important messages, instructions, decisions, progress updates, findings, and handovers here so every assistant can see the same current context.
3. Push workspace updates promptly and incrementally to `Assistant_workspace`; do not wait until the whole task is complete or until a final report is ready. GitHub is the message-delivery mechanism.
4. Keep `current_chat.md` focused on the active discussion and task. When a discussion or task is complete, move its useful record into the appropriate archive file and keep the active file current.
5. Label updates with the date and the assistant or person contributing.
6. Keep the structure simple; create a new archive file only when a genuinely new module or work type is needed.
7. Never put passwords, API keys, access tokens, private personal data, or other secrets here.
8. These notes are handover context only. They do not authorize production changes, database migrations, deployments, or merging a pull request. Obtain the required approval separately.

## Roles and audit responsibility

- **ChatGPT:** Plans, coordinates, reviews and directly implements repository changes whenever connected GitHub/backend tools are sufficient. It maintains reports, handovers and the module register, and independently verifies source and live read-only evidence.
- **Coding assistants:** Handle local/uncommitted files, device/runtime tests, unavailable toolchains, and other environment-dependent work ChatGPT cannot execute or verify. They should not be given routine repository implementation or rediscovery tasks that ChatGPT can complete directly.
- **User:** Retains approval authority for production database changes, main-branch pushes/merges, deployments, financial/legal actions, irreversible changes and other high-impact decisions.

Preserve the established shared-workspace, branch, reporting and review process. Faster direct execution does not authorize abandoning `Assistant_workspace`, bulk-merging its divergent history, or bypassing release approval. ChatGPT should inspect actual source and changes rather than rely only on implementation summaries. Request coding-assistant work only when the required local/runtime capability or evidence is unavailable through connected tools.

Repository access does not imply access to uncommitted local changes, production secrets, or every live runtime behaviour. Clearly identify those limits and request targeted evidence or execution when necessary.

## Project documentation and reporting

ChatGPT owns the ongoing coordination and maintenance of broad project documentation. This includes technical documentation for developers and assistants, but also progress reports, project status summaries, stakeholder and partner briefings, ordinary-user explanations, user guides, FAQs, release notes, and operational material as appropriate.

All documentation must be evidence-based and clearly distinguish what is implemented, partially implemented, planned, proposed, or deprecated. Progress reports should identify achievements, current work, blockers, risks, decisions required, and next steps. Non-technical material should explain Vunio in accessible language without overstating available capabilities. Keep documents organized by audience and purpose, cross-link related references, and update them as the project evolves.

## Task and reporting workflows

Every task request from ChatGPT to a coding assistant must state the exact handover/report file path and the target branch. The assistant must read the specified handover before starting and write its findings or implementation report to the specified path.

### Report-only requests

- Investigate the requested subject; do not implement changes unless explicitly requested.
- Write the complete report to the exact path named in the request.
- Commit and push the report update to `Assistant_workspace` as part of the same task.
- Include the commit ID and confirm that the push succeeded in the response. Do not wait for a separate push instruction.

### Implementation requests

- Implement only the task described in the request, on the specified working branch.
- Test the changes and write a complete report to the exact report path named in the request. Include changed files, tests and results, important findings, risks, and outstanding work.
- The implementation request itself must also instruct the assistant to commit and push the report-only update to `Assistant_workspace` immediately, so no extra request is needed.
- Push relevant progress messages to the shared workspace promptly while work is underway, without pushing implementation code there unless that is explicitly the agreed workflow.
- Do not push implementation changes to `main`, merge a pull request, or deploy. Stop after reporting and wait for ChatGPT to review the report.
- Only after the report has been reviewed may the user explicitly authorize the next code-push/PR/merge step. Never treat the instruction to push the report as permission to push implementation changes.

### Keep the two pushes separate

Pushing messages, handovers, and reports to `Assistant_workspace` is routine and should happen promptly. Pushing implementation changes toward `main` is a separate, approval-gated action. If the request does not name a report path, ask for clarification rather than guessing.
