variable "project_name" {
  description = "Names everything: functions <project_name>-lambda (Vault) and <project_name>-proxy-lambda (the URL), their roles <project_name>-lambda-role / <project_name>-proxy-role, the ECR repository <project_name>, the bucket <project_name>-data-<account id> unless bucket is set, the KMS alias alias/<project_name>-seal (seal = kms) or the SSM parameter /<project_name>/unseal-key (seal = ssm). Unique per AWS account."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,38}[a-z0-9]$", var.project_name))
    error_message = "project_name: 2-40 characters, lowercase letters, digits and '-' (it becomes part of an S3 bucket name)."
  }
}

variable "lambdavault_version" {
  description = "lambdavault release deployed from PyPI (lambdavault==<version>): the Vault image and the proxy are built from it. The default is the version this module was tested with; set another to upgrade without a new module version."
  type        = string
  default     = "0.1.2"

  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+$", var.lambdavault_version))
    error_message = "lambdavault_version: X.Y.Z, e.g. 0.1.2."
  }
}

variable "seal" {
  description = "How Vault is unsealed at a cold start. type = ssm (free): Shamir seal with one key, kept as an SSM SecureString /<project_name>/unseal-key (AWS's aws/ssm key, standard tier), written at `vault operator init -key-shares=1 -key-threshold=1`. type = kms (≈ $1 a month): a KMS key, Vault's awskms auto-unseal (`vault operator init -recovery-shares=1 -recovery-threshold=1`); kms_deletion_window_days = how long a destroyed key can still be recovered. Do not change type on an initialized vault: that needs a seal migration."
  type = object({
    type                     = string
    kms_deletion_window_days = optional(number, 7) # type = kms only: 7 to 30
  })
  default = { type = "ssm" }

  validation {
    condition     = contains(["ssm", "kms"], var.seal.type)
    error_message = "seal.type must be ssm or kms."
  }

  validation {
    condition     = var.seal.kms_deletion_window_days >= 7 && var.seal.kms_deletion_window_days <= 30
    error_message = "seal.kms_deletion_window_days: 7 to 30."
  }
}

variable "cloudflare_auth" {
  description = "Cloudflare Access in front of the URL: enabled = true and every request, the UI and the API alike, must carry the Access JWT Cloudflare adds (a person signs in, a program sends its service token); the proxy checks it against team (<team>.cloudflareaccess.com) and aud (the Access application's AUD tag), so the Function URL opened directly serves nothing. Vault's own tokens are still needed behind it. enabled = false: the other fields are ignored and Vault's tokens are the only gate."
  type = object({
    enabled = bool
    team    = optional(string, "")
    aud     = optional(string, "")
  })
  default = { enabled = false }

  validation {
    condition     = !var.cloudflare_auth.enabled || (can(regex("^[a-z0-9-]+$", var.cloudflare_auth.team)) && length(var.cloudflare_auth.aud) > 0)
    error_message = "cloudflare_auth: enabled needs team and aud (the Access application's AUD tag)."
  }

  # an older proxy ignores the setting and would leave the URL guarded by Vault's tokens alone
  validation {
    condition = !var.cloudflare_auth.enabled || try(
      sum([for i, part in split(".", var.lambdavault_version) : tonumber(part) * pow(1000, 2 - i)]) >= 1004, false
    )
    error_message = "cloudflare_auth: the proxy checks the Access JWT from lambdavault 0.1.4 on; set lambdavault_version to 0.1.4 or later."
  }
}

variable "function_url" {
  description = "Give the proxy a Function URL. false = no URL, nothing on the internet reaches Vault (a main breaker); vault_addr and ui_url are null, auth settings untouched."
  type        = bool
  default     = true
}

variable "function_url_auth" {
  description = "How the proxy's Function URL is protected. NONE = public URL, the proxy checks cloudflare_auth and Vault checks its tokens. AWS_IAM = AWS checks a SigV4 signature + IAM permission first: nothing on the internet reaches Vault; the vault CLI and the browser UI cannot sign requests, so they are unusable in this mode."
  type        = string
  default     = "NONE"

  validation {
    condition     = contains(["NONE", "AWS_IAM"], var.function_url_auth)
    error_message = "function_url_auth must be NONE or AWS_IAM."
  }
}

variable "bucket" {
  description = "Bucket name (global across AWS). null = <project_name>-data-<account id>."
  type        = string
  default     = null
}

variable "architecture" {
  description = "The architecture the Vault and proxy functions run: arm64 (Graviton, ~20% cheaper) or x86_64. Both images are always built, so switching needs no rebuild."
  type        = string
  default     = "arm64"

  validation {
    condition     = contains(["arm64", "x86_64"], var.architecture)
    error_message = "architecture must be arm64 or x86_64."
  }
}

variable "memory_size" {
  description = "The Vault function's memory in MB (CPU scales with it; Vault starts faster with more)."
  type        = number
  default     = 1024
}

variable "force_destroy" {
  description = "true = terraform destroy deletes the bucket WITH all of Vault's data. false = destroy stops at a non-empty bucket and the data survives. Keep false for real secrets."
  type        = bool
  default     = false
}

variable "build_image" {
  description = "Build the Vault image with Docker on the machine running Terraform and push it to the ECR repository. false = it is pushed some other way (CI); the mock tests use false (no Docker, no ECR login)."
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
