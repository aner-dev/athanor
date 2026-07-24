|**Tier**|**Category**|**Component Examples**|**Failure Impact**|
|---|---|---|---|
|**Tier-1**|**Cluster Fabric & Core Control Plane**|Cilium (CNI), CoreDNS, cert-manager, FluxCD, Longhorn (CSI)|**Total cluster outage.** Workloads lose network, storage, or DNS.|
|**Tier-2**|**Primary Platform Services & State**|RustFS (S3), CNPG (Postgres), Forgejo, VictoriaMetrics|**Service outage.** Applications lose backend access, but cluster fabric is fine.|
|**Tier-3**|**Secondary / Auxiliary Workloads**|Exporters, non-critical dashboards, test workloads, cron scripts|**Negligible impact.** Unnoticeable to core cluster operations.|

