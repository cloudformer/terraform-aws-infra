variable "project_name" {
  description = "Names the Lambda, the default bucket (<project_name>-<account>) and the schedule."
  type        = string
}

variable "package" {
  description = "The agent's PyPI package, e.g. leakfree."
  type        = string
}

variable "package_version" {
  description = "The agent release to run from PyPI, e.g. 0.2.0."
  type        = string
}

variable "handler" {
  description = "The Lambda handler, e.g. leakfree.agent.handler."
  type        = string
}

variable "bucket" {
  description = "Reports bucket name; null = <project_name>-<account>. The agent reads it as REPORT_BUCKET."
  type        = string
  default     = null
}

variable "architecture" {
  description = "arm64 (cheaper) or x86_64. A pure-Python agent runs on either."
  type        = string
  default     = "arm64"
}

variable "timeout" {
  description = "Lambda timeout, seconds. The hard cap is 900 (15m); longer work belongs on ai-agent-codebuild."
  type        = number
  default     = 300
}

variable "memory_size" {
  description = "Lambda memory, MB."
  type        = number
  default     = 512
}

variable "environment" {
  description = "Extra environment for the agent, merged on top of REPORT_BUCKET."
  type        = map(string)
  default     = {}
}

variable "policy_statements" {
  description = "Extra IAM statements for the agent's role (e.g. the aws:Describe* a monitor agent reads). s3:PutObject to its bucket is always granted."
  type        = any
  default     = []
}

variable "scheduled" {
  description = "false = on demand only (leakfree); true = also fire on `schedule` (secfree)."
  type        = bool
  default     = false
}

variable "schedule" {
  description = "When scheduled: an EventBridge Scheduler expression, e.g. rate(6 hours) or cron(0 */6 * * ? *)."
  type        = string
  default     = null
}

variable "schedule_timezone" {
  description = "Timezone for a cron() schedule."
  type        = string
  default     = "UTC"
}

variable "schedule_payload" {
  description = "The JSON event the schedule sends to the agent, e.g. {\"mode\":\"scan\"}."
  type        = string
  default     = "{}"
}

variable "log_retention_days" {
  description = "CloudWatch log retention."
  type        = number
  default     = 30
}

variable "force_destroy" {
  description = "Let terraform destroy the reports bucket even when it still holds objects."
  type        = bool
  default     = false
}
