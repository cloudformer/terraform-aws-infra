variable "project_name" {
  description = "Names everything on the Cloudflare side: the Access application <project_name>, its policies <project_name>-sso / <project_name>-service-token, the service token <project_name> and the Worker <project_name>-forward. Unique per Cloudflare account."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,38}[a-z0-9]$", var.project_name))
    error_message = "project_name: 2-40 characters, lowercase letters, digits and '-'."
  }
}

variable "account_id" {
  description = "The Cloudflare account that owns the zone, the Worker and Zero Trust (32 hex characters, shown on the account's overview page)."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{32}$", var.account_id))
    error_message = "account_id: 32 hex characters."
  }
}

variable "zone_id" {
  description = "The Cloudflare zone the hostname belongs to (32 hex characters, shown on the zone's overview page)."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{32}$", var.zone_id))
    error_message = "zone_id: 32 hex characters."
  }
}

variable "hostname" {
  description = "The public name of the service, inside the zone: e.g. key.example.com. People and programs use https://<hostname>; nothing else is published."
  type        = string

  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", var.hostname))
    error_message = "hostname: a lowercase DNS name such as key.example.com (no scheme, no path)."
  }
}

variable "origin_url" {
  description = "The Lambda Function URL behind the hostname, as the service module outputs it (https://<id>.lambda-url.<region>.on.aws/). The Worker forwards every request there; a destroy/apply that changes the URL is picked up by the next apply."
  type        = string

  validation {
    condition     = can(regex("^https://[a-z0-9.-]+/?$", var.origin_url))
    error_message = "origin_url: https://<host>/ with no path."
  }
}

# Who may enter: two doors on the one hostname, each on or off (at least one must be on).
variable "sso_emails" {
  description = "People: the email addresses allowed to sign in through Cloudflare Access (SSO / one-time PIN). [] = no person may enter."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for e in var.sso_emails : can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", e))])
    error_message = "sso_emails: each entry is an email address."
  }

  validation {
    condition     = length(var.sso_emails) > 0 || var.service_token
    error_message = "List at least one address in sso_emails or turn on service_token: with neither, nobody can reach the service."
  }
}

variable "allowed_idps" {
  description = "The sign-in methods people are offered, as Zero Trust identity provider ids. [] = the account's one-time PIN (a code sent to the email address), looked up at plan time. Exactly one method, looked up or given: people are sent straight to it, no page in between."
  type        = list(string)
  default     = []
}

variable "service_token" {
  description = "Programs: true creates this service's own Access service token (it opens this application only) and outputs its client id and secret. false = no program may enter."
  type        = bool
  default     = false
}

variable "service_token_duration" {
  description = "How long the service token stays valid, in hours (e.g. 8760h = one year). Cloudflare rejects the token after that: rotate before it runs out."
  type        = string
  default     = "8760h"

  validation {
    condition     = can(regex("^[0-9]+h$", var.service_token_duration))
    error_message = "service_token_duration: hours, e.g. 8760h."
  }
}

variable "session_duration" {
  description = "How long a person's sign-in lasts before Access asks again (e.g. 24h)."
  type        = string
  default     = "24h"

  validation {
    condition     = can(regex("^[0-9]+(m|h)$", var.session_duration))
    error_message = "session_duration: minutes or hours, e.g. 30m or 24h."
  }
}
