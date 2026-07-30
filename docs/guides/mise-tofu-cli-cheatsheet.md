# aliases present in `homelab/mise.toml`

|**Task Alias**|**Underlying Command**|**Practical Purpose & Context**|
|---|---|---|
|**`mise run tofu:init`**|`tofu init`|Initializes providers, backend modules, and state locks.|
|**`mise run tofu:plan`**|`tofu plan`|Compares local code vs real cluster state without making changes.|
|**`mise run tofu:apply`**|`tofu apply`|Interactive apply with plan summary and `[yes/no]` confirmation prompt.|
|**`mise run tofu:apply-auto`**|`tofu apply -auto-approve`|Direct apply bypassing interactive approval (ideal for non-blocking local runs).|
|**`mise run tofu:refresh-target`**|`tofu apply -replace="..."`|Replaces solely the `sops-age` bootstrap secret resource without destroying other state.|
|**`mise run tofu:validate`**|`tofu validate`|Verifies HCL variable references and internal module references.|
|**`mise run tofu:fmt`**|`tofu fmt -recursive`|Normalizes spacing, indentation, and alignment across all `.tf` files.|
|**`mise run tofu:check`**|_(depends on fmt & validate)_|Chained task ensuring code quality before committing or applying.|

