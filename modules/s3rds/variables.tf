variable "project_name" {
  description = "Names everything: bucket <project_name>-db-<account id>, functions <project_name>-db-lambda and <project_name>-db-ro-lambda, their roles <function>-role. Unique per AWS account."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,38}[a-z0-9]$", var.project_name))
    error_message = "project_name: 2-40 characters, lowercase letters, digits and '-' (it becomes part of an S3 bucket name)."
  }
}


variable "http_auth" {
  description = "The database's sign-in, a user and password (HTTP Basic): the console login AND the user= / password= clients connect() with, like the RDS master user; still required with console = false. The only sign-in this module has: enabled must be true."
  type = object({
    enabled  = bool
    username = optional(string, "")
    password = optional(string, "") # at least 16 characters (the endpoint is a public URL), or ssm:/<parameter> read when Terraform runs
  })
  sensitive = true

  validation {
    condition     = var.http_auth.enabled
    error_message = "http_auth: this is the only sign-in s3rds has, so enabled must be true."
  }

  validation {
    condition     = !var.http_auth.enabled || (length(var.http_auth.username) > 0 && (startswith(var.http_auth.password, "ssm:/") || length(var.http_auth.password) >= 16))
    error_message = "http_auth: enabled needs a username and a password of at least 16 characters, or ssm:/<parameter> (the endpoint is a public URL)."
  }
}

variable "s3rds_version" {
  description = "s3rds release deployed from PyPI (s3rds[server]==<version>). The default is the version this module was tested with; set another to upgrade without a new module version."
  type        = string
  default     = "0.3.7"

  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+$", var.s3rds_version))
    error_message = "s3rds_version: X.Y.Z, e.g. 0.3.7."
  }
}

variable "console" {
  description = "Serve the built-in web console at GET / on the endpoints. false = API only."
  type        = bool
  default     = true
}

variable "function_url_auth" {
  description = "How the endpoints are protected. NONE = public URL, user/password (HTTP Basic) is checked. AWS_IAM = AWS checks a SigV4 signature + IAM permission first, then user/password; the browser console cannot sign requests, so it is unusable in this mode."
  type        = string
  default     = "NONE"

  validation {
    condition     = contains(["NONE", "AWS_IAM"], var.function_url_auth)
    error_message = "function_url_auth must be NONE or AWS_IAM."
  }
}

variable "db_ro" {
  description = "Also deploy the read-only endpoint (<project_name>-db-ro-lambda): its own role, GetObject only, unlimited concurrency. false = the read/write endpoint only."
  type        = bool
  default     = true
}

variable "force_destroy" {
  description = "true = terraform destroy deletes the bucket WITH every database in it. false = destroy stops at a non-empty bucket and the data survives."
  type        = bool
  default     = true
}

variable "s3_backup" {
  description = "Snapshots of the bucket into <bucket>-backup, no S3 versioning: checked every <n>h or <n>d (1h, 6h, 1d, 7d ...), at most half of keep_days; a full snapshot at <bucket>-backup/<UTC time>/<key> + manifest.json only when something changed, or when the newest is half of keep_days old (rounded down, at least 1 day); deleted after keep_days. Restore one: aws s3 sync s3://<bucket>-backup/<snapshot>/ s3://<bucket>/ --exclude manifest.json. The backup bucket follows force_destroy. enabled = false: nothing is created."
  type = object({
    enabled   = bool
    every     = optional(string, "1d")
    keep_days = optional(number, 30)
  })
  default = { enabled = false }

  validation {
    condition = can(regex("^[1-9][0-9]*[hd]$", var.s3_backup.every)) && var.s3_backup.keep_days >= 1 && try(
      tonumber(trimsuffix(trimsuffix(var.s3_backup.every, "h"), "d")) * (endswith(var.s3_backup.every, "h") ? 1 : 24)
      <= max(1, floor(var.s3_backup.keep_days / 2)) * 24, false
    )
    error_message = "s3_backup: every is <n>h or <n>d (e.g. 6h, 1d), at most half of keep_days (rounded down, at least 1d); keep_days at least 1."
  }
}
