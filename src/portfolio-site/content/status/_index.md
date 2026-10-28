+++
title = "Status"
description = "TODO-T9: status description — real uptime, SLO, outages included."
+++

# TODO-T9: Status

Skeleton only — follow-on route (not in the S12 first cut).

Structure reserved for T9 (content-spec §1, route `/status`, audience: both):

- Real uptime, SLO, outages included — rendered client-side from the T6
  off-cluster prober JSON (Zola emits static HTML; a script fetches the JSON
  at runtime — no shared fate)
