# ADR-004: Adding Longhorn as Storage Provisioner

## Status
**Deprecated**

## Deprecation Note
These were notes only with no normative Decision. The storage provisioner decision lives in ADR-012 and ADR-023.

## Notes
workload portability 
decoupling storage from pods (environment and/or deployment)
Enabling *rescheduling*
The storage provisioner decision depends on the app (local-path vs longhorn)
make longhorn as the default StorageClass 
