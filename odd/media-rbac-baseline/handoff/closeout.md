Phase: closeout
Tasks: T1-T5
Specs: S1-S6
Verdict: complete.
Merge evidence: PR #798 merged by CLI with `--merge --match-head-commit 45e1cc658…`; `forgejo/main` advanced to `01ac79097` with merge commit `Merge pull request #798 ...`; branch head is contained in `forgejo/main`. Fresh review first returned REQUEST_CHANGES for ADR-134 collision after base moved, then APPROVE after base merge + renumber to ADR-135.
Testing evidence:
- Local gates: ADR check PASS 7/7, plan check PASS 1/0, checker test 6/6, self-test 2/2, real fixture 166 manifests / 0 roles PASS, base integrity PASS.
- Live lane (`CONFORMANCE_CLUSTER=live`): P1/P2 static PASS, P3 PASS, P6 SIGNAL (0/13 enrolled volumes fresh, 36 unenrolled), P4/P5/P7 SKIP by lane.
- k3d lane (`CONFORMANCE_CLUSTER=k3d`, rootful podman socket, dedicated kubeconfig, readiness ordered): P4 PASS, P5 PASS, P7 SIGNAL (ESO absent in lane), P3/P6 SKIP by lane. Exit 2 = INCOMPLETE by single-lane design, 0 FAIL.
- Combined coverage: P1-P5 PASS; P6/P7 SIGNAL; no FAIL in any lane. Harness never returns a single-lane PASS because P3/P6 require live and P4/P5/P7 require k3d.
- `k3d:loop` full connectivity suite produced 27 DNS/egress failures on `one.one.one.one`/`k8s.io` and the mise task treated them as gate despite the skill classifying them informational; CNP `validate-cnp` passed. No repo change was made to the harness in this slice.
Cluster lifecycle: every k3d cluster created in this session was deleted with `mise run k3d:down`; `k3d cluster list` verified only the pre-existing foreign cluster remained. Residual image/volume prune was not run.
Follow-ups unchanged: ADR-117 C1-C5 and `scripts/check-media-namespace.sh`, ADR-120 per-workload SA floor, backup freshness signal, ESO projection signal, ROMM/games retirement, worktree retirement under `limpia`.
