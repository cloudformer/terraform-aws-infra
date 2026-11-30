# One secret, given as its value or as ssm:/<parameter>. A reference is read with the credentials Terraform runs
# with, at plan / apply: what the caller gets is the value either way (so it ends up where the caller puts it,
# e.g. a Lambda's environment, and in the state). What changes is where it is kept: not in the tfvars.

locals {
  from_ssm  = nonsensitive(startswith(var.value, "ssm:"))
  parameter = local.from_ssm ? "/${trim(trimprefix(nonsensitive(var.value), "ssm:"), "/")}" : null
}

data "aws_ssm_parameter" "this" {
  count = local.from_ssm ? 1 : 0
  name  = local.parameter
}
