Phase: plan
Task: T1
Specs: S1,S2,S4,S5
Verdict: complete.
Evidence: `odd/tasks/media-rbac-baseline.md` created on `refine/media-rbac` from `forgejo/main` @ 940637f1d; worktree `/home/aner/workspaces/homelab.refine-media-rbac`. Research verdict recorded in Log L2: Kubernetes best practice is least-privilege declarative RBAC plus audit, not a per-namespace verb matrix for the whole cluster; repo source of truth is `docs/testing/security-cadence.md:45-68` (OWASP 2025 K02/K04/K10). Scope confined to `media`; ROMM retirement, cluster-wide baseline, manifest changes and push/PR are out of scope.
