# Current assistant workspace

## 2026-12-18 — Farm route returns Page Not Found after workspace restoration
- User reports login now selects Farm workspace, but opening Farm displays Page Not Found.
- Investigation found canonical `/farm` route registration was coupled to the asynchronous runtime module registry. The root dashboard can dispatch to `/farm` while that registry is still loading, before the route exists.
- Production `system.modules` read-only check shows `farm_management` enabled and not in maintenance mode.
- Fix prepared on `fix/stable-workspace-route-registration`: canonical workspace URLs remain registered; the existing route gate continues to enforce module availability and active-context checks. Ordinary module routes remain dynamic.
- Focused test added. Not yet run; no PR merged and no production changes.
- Report: `docs/assistant_workspace/reports/farm-workspace-route-registration-2026-12-18.md`.
