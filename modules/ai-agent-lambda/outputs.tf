output "function_name" {
  description = "Invoke it, e.g. aws lambda invoke --function-name <this> --payload '{...}' out.json."
  value       = module.fn.function_name
}

output "function_arn" {
  value = module.fn.function_arn
}

output "bucket" {
  description = "Where the agent writes its reports."
  value       = local.bucket
}

output "schedule_name" {
  description = "The schedule's name, or null when the agent is on demand only."
  value       = var.scheduled ? aws_scheduler_schedule.this[0].name : null
}
