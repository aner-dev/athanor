# tofu/cloudflare/production/providers.tf
provider "cloudflare" {
  # Credentials come ONLY from CLOUDFLARE_API_TOKEN env (teller-injected at plan
  # time). No token, no secret, no account key in git — ever.
}
