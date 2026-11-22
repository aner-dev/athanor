# T2 handoff — read-only probe evidence

- Hubble relay port-forwarded to 4245; CLI warned about 1.19.4 vs relay 1.20.4 but worked.
- Hubble showed no Miniflux DROPPED flows during the sampled window; the stimulus from the CrashLooping pod was not reliable, so no false "policy denied" claim is made.
- Direct evidence retained: DB socket in SYN_SENT (state 02) to 10.43.194.126:5432, no pg_stat_activity backend, 0 tables.
- Decisive static evidence: `ccnp-cloudnative-pg-operator-infrastructure.yaml:9` says app-to-DB :5432 stays per-app; `apps/forgejo/base/networking/cnp.yaml:215-243` is the exemplar ingress-from-app DB policy. Miniflux had only app egress, no DB ingress.
- Per net-probe skill, agent did not create probe pods; exact user-shell netshoot command is emitted in the final report.
