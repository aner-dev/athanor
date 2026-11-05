# TIL — Today I Learned

One file per surprise. Small, dated, searchable. If it grows into a decision, it graduates to an [ADR](../adr/); if it grows into a reference, it graduates to a [guide](../guides/).

## Contract

- Filename: `YYYY-MM-DD-slug.md`. The date is the day you learned it (for old files: git birth date).
- One idea per file. A clear H1 title.
- Three loose sections: context, surprise, what to do next time. No heavy frontmatter (sole exception: the minimal RSS tags line below).
- RSS-intended files carry minimal frontmatter (`tags: [RSS]`, list form so it stays extensible) plus a `## Operator's words` section holding an unfilled `[ ]` block. The frontmatter is machine-grepable (`rg -l 'tags: \[RSS\]' docs/til/`); the section is the human writing surface. No retrofit: only RSS-intended files carry the tag, the other 70+ stay untouched.
- Never empty files. Never `latest` without a pin nearby (see `2026-02-26-regressions.md` for why).

## Index

- 2026-01-27-cnpg-ghost-pvc-expansion.md
- 2026-01-27-curl-manifest-discovery.md
- 2026-01-29-debugging-zsh-startup-leak.md
- 2026-01-29-kustomize-remote-resource-template.md
- 2026-01-29-namespace-definition-kustomization.md
- 2026-01-29-namespace-definition.md
- 2026-01-30-cnpg-annotation-overflow-server-side-apply.md
- 2026-01-30-immutable-fields.md
- 2026-01-31-tofu-apply-prod-tfplan.md
- 2026-02-22-kubernetes-transient-loop.md
- 2026-02-24-default-storageclass-conflicts.md
- 2026-02-24-kustomize-boundaries-and-manifest-validation.md
- 2026-02-26-dns-egress-black-hole-postmortem.md
- 2026-02-26-longhorn-mount-propagation-rshared.md
- 2026-02-26-regressions.md
- 2026-02-26-rustfs-version-pinning-over-latest.md
- 2026-02-26-tofu-provider-init-before-plan.md
- 2026-02-2-k8s-namespaces-scoping.md
- 2026-02-3-kustomize-security-constraints.md
- 2026-02-3-longhorn-preflight-alpine-linux.md
- 2026-02-4-use-tag-and-sha256.md
- 2026-03-02-cert-manager-clusterissuer-dry.md
- 2026-03-02-helmrelease-abstraction-layers.md
- 2026-03-02-longhorn-crashloop-missing-iscsi.md
- 2026-06-24-cilium-bootstrap-deadlock-helm-metadata.md
- 2026-06-24-cilium-ippool-service-selector.md
- 2026-06-24-cilium-mount-propagation-openrc.md
- 2026-06-24-cloudnative-pg-kind-cluster-k8s-service-background.md
- 2026-06-24-fluxcd-renovatebot-updates-management.md
- 2026-06-24-gateway-api-3-personas-model.md
- 2026-06-24-hardware-mouse-connectivity-udev-issue.md
- 2026-06-24-layer-6-networking-signatures.md
- 2026-06-24-port-vs-targetPort-k8s-vs-application.md
- 2026-06-24-xRoute-comparison.md
- 2026-06-24-xRoutes-strategy-gateway-api.md
- 2026-07-31-sops-age-key-mismatch-updatekeys.md
- 2026-10-07-agentless-git-orientation.md
- 2026-10-09-forgejo-runner-podman-coredns-troubleshooting.md
- 2026-10-10-forgejo-runner-declare-403-saga.md
- 2026-10-10-no-acme-in-tofu-cert-issuer-split.md
- 2026-10-11-isp-nat-cgnat-gold-test.md
- 2026-10-15-podman-socket-directory-vs-fileorcreate.md
- 2026-10-16-hubble-ipv6-unsupported-l3-noise.md
- 2026-10-17-cilium-cec-duplicate-resource-name-drop.md
- 2026-10-17-cilium-gateway-l7-unreachable-from-node-host-netns.md
- 2026-10-17-cilium-gateway-tls-passthrough-still-uses-envoy.md
- 2026-10-17-forgejo-tls-on-3000-in-cluster-consumers-must-use-https.md
- 2026-10-17-sigv4-akid-slash-breaks-header-parse.md
- 2026-10-18-kubectl-secret-data-dereference.md
- 2026-10-18-reloader-ignores-recreated-secrets.md
- 2026-10-18-tea-forgejo-clusterip-access.md
- 2026-10-18-mise-shim-fallback-chain.md
- 2026-10-19-pi-provider-key-resolution.md
- 2026-10-19-eso-normalizes-the-path-but-not-the-key.md
- 2026-10-19-eso-password-generator-is-not-rotation.md
- 2026-10-21-opencode-custom-agents-outside-harness-management.md
- 2026-10-21-vmsingle-scrapes-by-default.md
- 2026-10-21-zero-of-zero-reads-as-health.md
- 2026-10-22-gpg-pinentry-agent-signing.md
- 2026-10-28-ci-zombie-run-close-reopen-race.md
- 2026-10-28-ci-workflow-duration-lies-per-job-authority.md
- 2026-10-28-quad9-nxdomain-poison-internal-zone.md
- 2026-10-28-blocky-ha-for-ci-consumer.md
- 2026-10-30-trickster-rejected-no-roi.md
- 2026-10-29-ci-fetch-race-aardvark-upstream-override.md
- 2026-10-30-ssa-null-cannot-delete-unowned-defaulted-fields.md
- 2026-10-30-grafana-init-chown-data-vs-restricted-pss.md
- 2026-11-01-ci-setup-resolving-not-downloading.md
- 2026-11-01-cloudflare-tunnel-outbound-only-no-desec-edge.md
- 2026-11-02-renovate-auth-failure-is-tls.md
- 2026-11-04-empty-telemetry-is-not-health.md
- 2026-11-04-gateway-503-triage-tree.md
- 2026-11-04-reading-cilium-skb-marks.md
- 2026-11-05-organic-security-before-standards.md
