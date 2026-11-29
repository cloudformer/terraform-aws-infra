terraform {
  required_version = ">= 1.9" # a validation that reads another variable
  required_providers {
    cloudflare = { source = "cloudflare/cloudflare", version = "~> 5.0" }
  }
}
