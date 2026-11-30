output "value" {
  description = "The secret's value: the one given, or the SSM parameter's."
  value       = local.from_ssm ? data.aws_ssm_parameter.this[0].value : var.value
  sensitive   = true
}

output "parameter" {
  description = "The SSM parameter the value was read from; null when the value was given."
  value       = local.parameter
}
