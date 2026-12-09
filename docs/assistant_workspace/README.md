# Assistant Workspace

A lightweight handover space for the human, ChatGPT, and coding assistants working on this repository.

## Files

- `current_chat.md` — the active handover and current task.
- `archive/` — completed handovers, grouped by module or type of work. Put dates inside entries, not in folder names.

## Working rules

1. Read `current_chat.md` before starting work.
2. Keep the active file focused on the current task, decisions, status, and next steps.
3. Label updates with the date and the assistant or person contributing.
4. When a discussion or task is complete, move its useful record into the appropriate archive file.
5. Keep the structure simple; create a new archive file only when a genuinely new module or work type is needed.
6. Never put passwords, API keys, access tokens, private personal data, or other secrets here.
7. These notes are handover context only. They do not authorize production changes, database migrations, deployments, or merging a pull request. Obtain the required approval separately.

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
- Do not push implementation changes to `main`, merge a pull request, or deploy. Stop after reporting and wait for ChatGPT to review the report.
- Only after the report has been reviewed may the user explicitly authorize the next code-push/PR/merge step. Never treat the instruction to push the report as permission to push implementation changes.

### Keep the two pushes separate

Pushing a report to `Assistant_workspace` is routine and is included in both types of task request. Pushing implementation changes toward `main` is a separate, approval-gated action. If the request does not name a report path, ask for clarification rather than guessing.
