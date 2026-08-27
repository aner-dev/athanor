#tofu/openbao/base/transit_autounseal.tf

resource "random_id" "transit_token" {
  byte_length = 32
}

resource "kubernetes_secret" "openbao_transit_token" {
  metadata {
    name      = "openbao-transit-token"
    namespace = "openbao"
  }

  data = {
    token = random_id.transit_token.hex
  }

  type = "Opaque"
}
