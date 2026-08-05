# `variables.tf`
|**Variable Name**|**Required By**|**Architectural Purpose**|**Optimization / Clean-up**|
|---|---|---|---|
|**`kubeconfig_path`**|Provider (`kubernetes`, `helm`)|Tells OpenTofu where your local K8s config lives.|Keep in `production/variables.tf`.|
|**`kubeconfig_context`**|Provider (`kubernetes`, `helm`)|Targets the `athanor` cluster context.|Keep in `production/variables.tf`.|
|**`bootstrap_revision`**|Module (`flux_operator_bootstrap`)|Re-runs the K8s job when incremented.|Keep in `production/variables.tf`.|
|**`known_hosts`**|Module (`secret.yaml.tpl`)|Prevents SSH MITM when Flux connects to Codeberg.|Move default to `production/variables.tf`.|
|**`codeberg_owner`**|_Unused in current code_|Historic artifact.|**Delete** (Not referenced in `main.tf`).|
|**`codeberg_repo`**|_Unused in current code_|Historic artifact.|**Delete** (You use `codeberg_repo_id` instead).|
|**`codeberg_repo_id`**|Resource (`gitea_repository_key`)|Identifies which Codeberg repo gets the deploy key.|Keep in `production/variables.tf`.|
|**`codeberg_token`**|Provider (`gitea`)|Authenticates to Codeberg to write the deploy key.|Keep sensitive in `production/variables.tf`.|
|**`age_private_key`**|Module (`sops-age-secret.yaml.tpl`)|Injects your SOPS key into K8s for secret decryption.|Keep sensitive in `production/variables.tf`.|

