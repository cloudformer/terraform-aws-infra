# The Registry requires Terraform files in the repository root, and this repository has nothing to put here:
# people call a project module, cloudformer/infra/aws//modules/<project>, never the root. This file declares no
# resource; the block below only tells `terraform test` where the cloudflare provider comes from (tests/mock/
# resolves provider sources through the root module).
terraform {
  required_providers {
    cloudflare = { source = "cloudflare/cloudflare" }
  }
}
