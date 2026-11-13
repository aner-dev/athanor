# Handoff — durability (T8)

Phase: making the fix reproducible and the trap unforgettable, 2026-11-13.

## Declared in Git

`infrastructure/controllers/core/storage/longhorn/base/helm-release.yaml` → `defaultSettings.storageMinimalAvailablePercentage: "10"` and `defaultSettings.storageReservedPercentageForDefaultDisk: "5"`.

**Verified, not assumed**: the Longhorn chart (1.12.0) renders `defaultSettings` from an explicit keyed list, so an invented key would be silently dropped. `grep` on the pulled chart's `templates/default-setting.yaml` shows both keys at lines 27-31, and `helm template` with this repo's values renders:

```
storage-minimal-available-percentage: "10"
storage-reserved-percentage-for-default-disk: "5"
```

The file carries the caveat that these values only *seed* a disk: the value gating scheduling is `spec.disks[].storageReserved` on the Node, resolved once and frozen, so an existing node still needs its disk patched after the setting changes.

## Taught

`docs/til/2026-11-13-longhorn-insufficient-storage-is-a-frozen-reservation.md` — the arithmetic, the three things worth knowing (frozen reservation, `storageScheduled` only grows, cleanup is not the fix), the command order that worked, and the measured result.

## Left open, on purpose

The claim sits in **no** Longhorn RecurringJob group (`0` Backups, `0` Snapshots for a 60 GiB library volume). That is a separate `fix/` slice against `docs/conventions/longhorn-recurring-jobs.md` — it must not ride in on a recovery PR, and it is named here so it cannot be forgotten.
