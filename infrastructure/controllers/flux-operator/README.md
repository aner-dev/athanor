# FluxCD Notification & Event Architecture

This directory manages the outbound notification providers (`ntfy`, Forgejo commit statuses, Forgejo PR comments) and alerting routing rules for the `athanor` cluster.

---

## 1. Architectural Limit: PR Contextual Metadata

Events emitted by `GitRepository`, `HelmRepository`, `OCIRepository`, and `HelmRelease` resources contain raw commit SHA hashes and source URLs, but they **do not carry Pull Request (PR) thread metadata**. 

Because `type: giteapullrequestcomment` requires a explicit PR ID to append comments to an active discussion thread, routing non-Kustomization event sources into `forgejo-pr-comments` causes reconciliation errors inside Flux's `notification-controller`. Consequently, PR comment alerts are strictly scoped to `Kustomization` resources—which natively maintain Git branch and PR context—while `forgejo-commit-status` tracks the full spectrum of cluster event sources (`GitRepository`, `HelmRelease`, `HelmRepository`, `OCIRepository`).

---

## 2. Future Architectural Roadmaps: Sub-Second Webhook Reconciliation

FluxCD currently operates on a polling interval (defaulting to 1–5 minutes) to detect commits pushed to Forgejo. To achieve sub-second GitOps reconciliation upon running `git push`, the cluster can be upgraded with an inbound webhook receiver flow.

Implementing this optimization will require:

1. **`Receiver` CRD:** Instantiating a Flux `Receiver` resource with `spec.type: gitea` and an Age/SOPS-encrypted `secretRef` containing an HMAC token.
2. **Ingress / Gateway API Integration:** Exposing the internal `receiver-default` HTTP service (`flux-system` namespace) to external/local network traffic using an `HTTPRoute` manifest mapped through Gateway API.
3. **Forgejo Webhook Configuration:** Registering the public `HTTPRoute` endpoint in the targeted Forgejo repository settings alongside the shared HMAC secret, allowing Forgejo to send an authenticated `X-Gitea-Signature` payload that forces immediate Flux source reconciliation on every `git push`.

---

## 📄 Operational Reference

| Component | Target Direction | Transport Protocol | Authentication Scheme |
| :--- | :--- | :--- | :--- |
| **Commit Statuses** | Outbound (`Flux` $\rightarrow$ `Forgejo`) | REST API | Personal Access Token (PAT) |
| **PR Comments** | Outbound (`Flux` $\rightarrow$ `Forgejo`) | REST API | Personal Access Token (PAT) |
| **Instant Reconciliation (Future)** | Inbound (`Forgejo` $\rightarrow$ `Flux`) | Webhook (`HTTPRoute`) | HMAC SHA256 Signature |
