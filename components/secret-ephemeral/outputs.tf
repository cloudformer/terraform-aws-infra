output "value" {
  description = "The secret's value: the one given, or the SSM parameter's. Ephemeral: usable in a provider block or a write-only argument, never stored."
  value       = local.from_ssm ? ephemeral.aws_ssm_parameter.this[0].value : var.value
  sensitive   = true
  ephemeral   = true
}

output "parameter" {
  description = "The SSM parameter the value was read from; null when the value was given."
  value       = local.parameter
}
