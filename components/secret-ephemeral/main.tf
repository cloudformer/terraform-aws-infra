# One secret, given as its value or as ssm:/<parameter>, for a caller that must not store it: a provider's
# configuration (an API token) or a write-only argument. A reference is read with the credentials Terraform runs
# with, on every plan / apply, and the value never reaches the plan or the state. For a value that ends up in the
# state anyway (a Lambda's environment), use ../secret: same input, a plain output.

locals {
  from_ssm  = nonsensitive(startswith(var.value, "ssm:"))
  parameter = local.from_ssm ? "/${trim(trimprefix(nonsensitive(var.value), "ssm:"), "/")}" : null
}

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

ephemeral "aws_ssm_parameter" "this" {
  count = local.from_ssm ? 1 : 0
  arn   = "arn:${data.aws_partition.current.partition}:ssm:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:parameter${local.parameter}"
}
