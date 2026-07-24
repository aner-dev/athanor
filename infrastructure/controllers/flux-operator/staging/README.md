| Manifest Kind | Controller | Primary Responsibility |
| :--- | :--- | :--- |
| **`Secret`** | Native K8s | Stores base64/plain `dockerconfigjson` auth credentials for Forgejo. |
| **`ImageRepository`** | `image-reflector-controller` | Periodically queries Forgejo's OCI API and fetches available image tags. |
| **`ImagePolicy`** | `image-reflector-controller` | Filters fetched tags based on SemVer rules (`>=1.0.0`) or regex expressions. |
| **`ImageUpdateAutomation`** | `image-automation-controller` | Rewrites Git manifests using `Setters` annotations and commits the new tag to Git. |

