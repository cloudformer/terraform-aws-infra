# ai-agent-lambda: the shared hardware for an IdleFree AI product whose agent runs on Lambda.
# Every such product (leakfree, secfree, …) has the same shape — a Lambda that gathers → judges →
# summarizes → writes a report to S3 — so they share this one module and differ only by parameters
# (which package, which handler, on demand vs scheduled, what it may read). The agent software is a
# PyPI release; this module pip-installs it at plan time and ships it as the Lambda. ≈ $0 when idle.
#
#   Lambda  <project_name>            the agent; invoke it, or let the schedule fire it
#   S3      <project_name>-<account>  the reports (the agent writes here; REPORT_BUCKET names it)
#   Schedule (only when scheduled)    EventBridge Scheduler fires the Lambda on `schedule`
#
# Future siblings keep agents of other shapes apart: ai-agent-codebuild (long / untrusted runs),
# ai-agent-batch (sqs + a Lambda worker pool). This module is the Lambda shape only.

data "aws_caller_identity" "me" {}
data "aws_region" "current" {}

locals {
  account = data.aws_caller_identity.me.account_id
  spec    = "${var.package}==${var.package_version}" # a release from PyPI, never a working tree
  bucket  = var.bucket != null ? var.bucket : "${var.project_name}-${local.account}"
}

# ---------------- packaging: the agent from PyPI (pure Python; boto3 is in the runtime) ----------------
data "external" "build" {
  program = ["python3", "${path.module}/build.py", local.spec, "${path.module}/.build/${var.package}"]
}

data "archive_file" "zip" {
  type        = "zip"
  source_dir  = data.external.build.result.dir
  output_path = "${path.module}/.build/${var.package}.zip"
}

# ---------------- reports bucket (private, versioned) ----------------
module "bucket" {
  source        = "../../components/s3_bucket"
  name          = local.bucket
  force_destroy = var.force_destroy
  versioning    = true
}

# ---------------- the agent function ----------------
module "fn" {
  source               = "../../components/lambda"
  function_name        = var.project_name
  handler              = var.handler
  runtime              = "python3.12"
  architecture         = var.architecture
  filename             = data.archive_file.zip.output_path
  source_code_hash     = data.archive_file.zip.output_base64sha256
  timeout              = var.timeout
  memory_size          = var.memory_size
  reserved_concurrency = -1
  log_retention_days   = var.log_retention_days
  environment          = merge({ REPORT_BUCKET = local.bucket }, var.environment)
  function_url         = false # invoked directly (console, CLI, a schedule), not over HTTP

  # The agent writes its report to its own bucket; anything it reads from the cloud it reads with
  # the credentials it is given (in the event, or the role's own grants via policy_statements).
  policy_statements = concat([{
    Effect   = "Allow"
    Action   = ["s3:PutObject"]
    Resource = "${module.bucket.arn}/*"
  }], var.policy_statements)
}

# ---------------- optional schedule (only when scheduled = true) ----------------
resource "aws_iam_role" "scheduler" {
  count = var.scheduled ? 1 : 0
  name  = "${var.project_name}-scheduler"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "scheduler.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "scheduler" {
  count = var.scheduled ? 1 : 0
  name  = "invoke"
  role  = aws_iam_role.scheduler[0].id
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "lambda:InvokeFunction", Resource = module.fn.function_arn }]
  })
}

resource "aws_scheduler_schedule" "this" {
  count                        = var.scheduled ? 1 : 0
  name                         = var.project_name
  schedule_expression          = var.schedule
  schedule_expression_timezone = var.schedule_timezone
  flexible_time_window { mode = "OFF" }
  target {
    arn      = module.fn.function_arn
    role_arn = aws_iam_role.scheduler[0].arn
    input    = var.schedule_payload
  }
}
