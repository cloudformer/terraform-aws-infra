# cloudflare-frontend: one hostname in front of one Lambda Function URL, entered only through Cloudflare Access.
#   DNS record     <hostname> -> the Function URL host, proxied (so every request passes Cloudflare)
#   Worker + route <hostname>/* -> rewrites the host and forwards (a Function URL rejects a foreign Host header)
#   Access app     the one lock on the hostname: people by email (sso_emails), programs by this service's own token
# The service behind it checks the Access JWT again (its cloudflare_auth = { team, aud = this module's aud }),
# so the raw Function URL is closed too.

locals {
  origin_host = trimsuffix(trimprefix(var.origin_url, "https://"), "/")

  # for_each (not count): an orphaned instance keeps its key, so Terraform updates the application to drop the
  # policy before destroying it — turning service_token off is one apply, not a 409 "policy in use by app".
  policy_ids = concat(
    [for p in cloudflare_zero_trust_access_policy.sso : p.id],
    [for p in cloudflare_zero_trust_access_policy.service_token : p.id],
  )

  # how people prove who they are: the ids given, otherwise the account's one-time PIN (an account-level method,
  # one per account, shared by every application)
  one_time_pin_ids = [for p in flatten(data.cloudflare_zero_trust_access_identity_providers.account[*].result) : p.id if p.type == "onetimepin"]
  idps             = length(var.allowed_idps) > 0 ? var.allowed_idps : local.one_time_pin_ids
}

data "cloudflare_zero_trust_access_identity_providers" "account" {
  count      = length(var.sso_emails) > 0 && length(var.allowed_idps) == 0 ? 1 : 0
  account_id = var.account_id
}

# ---------------- DNS: the hostname, proxied ----------------
resource "cloudflare_dns_record" "this" {
  zone_id = var.zone_id
  name    = var.hostname
  type    = "CNAME"
  content = local.origin_host
  proxied = true
  ttl     = 1 # automatic: the only value a proxied record takes
}

# ---------------- Worker: forward to the Function URL ----------------
resource "cloudflare_workers_script" "forward" {
  account_id         = var.account_id
  script_name        = "${var.project_name}-forward"
  content            = file("${path.module}/worker.js")
  main_module        = "worker.js"
  compatibility_date = "2025-01-01"

  bindings = [
    { name = "ORIGIN_HOST", type = "plain_text", text = local.origin_host },
  ]
}

resource "cloudflare_workers_route" "forward" {
  zone_id = var.zone_id
  pattern = "${var.hostname}/*"
  script  = cloudflare_workers_script.forward.script_name
}

# ---------------- Access: who may enter ----------------
resource "cloudflare_zero_trust_access_service_token" "this" {
  count      = var.service_token ? 1 : 0
  account_id = var.account_id
  name       = var.project_name
  duration   = var.service_token_duration

  # rotation is done by hand in the Cloudflare dashboard: it must not show up as drift here
  lifecycle {
    ignore_changes = [client_secret_version, previous_client_secret_expires_at]
  }
}

resource "cloudflare_zero_trust_access_policy" "sso" {
  for_each   = length(var.sso_emails) > 0 ? toset(["sso"]) : toset([])
  account_id = var.account_id
  name       = "${var.project_name}-sso"
  decision   = "allow"
  include    = [for e in var.sso_emails : { email = { email = e } }]
}

resource "cloudflare_zero_trust_access_policy" "service_token" {
  for_each   = var.service_token ? toset(["service_token"]) : toset([])
  account_id = var.account_id
  name       = "${var.project_name}-service-token"
  decision   = "non_identity"
  include    = [{ service_token = { token_id = cloudflare_zero_trust_access_service_token.this[0].id } }]
}

# count -> for_each migration (<= 0.2.6 deployments): rename in state, never destroy. A deployment with the
# policy absent (e.g. service_token already off) has nothing at [0]; the matching moved block is then a no-op.
moved {
  from = cloudflare_zero_trust_access_policy.sso[0]
  to   = cloudflare_zero_trust_access_policy.sso["sso"]
}

moved {
  from = cloudflare_zero_trust_access_policy.service_token[0]
  to   = cloudflare_zero_trust_access_policy.service_token["service_token"]
}

resource "cloudflare_zero_trust_access_application" "this" {
  account_id       = var.account_id
  name             = var.project_name
  type             = "self_hosted"
  domain           = var.hostname
  session_duration = var.session_duration

  allowed_idps              = length(local.idps) > 0 ? local.idps : null
  auto_redirect_to_identity = length(local.idps) == 1

  # the Access cookie is the browser's alone: page scripts cannot read it, and it is not tied to one device
  http_only_cookie_attribute = true
  enable_binding_cookie      = false
  options_preflight_bypass   = false

  # a program without a valid token gets 401, not a redirect to the sign-in page
  service_auth_401_redirect = var.service_token

  policies = [for i, id in local.policy_ids : { id = id, precedence = i + 1 }]

  lifecycle {
    precondition {
      condition     = length(var.sso_emails) == 0 || length(local.idps) > 0
      error_message = "sso_emails is set but the account has no one-time PIN sign-in method: add it under Zero Trust > Settings > Authentication, or name the methods to use in allowed_idps."
    }
  }
}
