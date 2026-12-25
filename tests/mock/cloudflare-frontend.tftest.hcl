# Mock tests for modules/cloudflare-frontend: plan only, the provider mocked — no Cloudflare account.
# Run from the repo root: make test

#
# The sign-in method is given (allowed_idps) in every run but one: a mocked provider cannot return list elements,
# so the lookup of the account's one-time PIN always comes back empty here. What the lookup finds on a real
# account is proven by a real plan; the mock proves that finding nothing is refused.
mock_provider "cloudflare" {
  override_during = plan
}

variables {
  project_name = "test"
  account_id   = "0123456789abcdef0123456789abcdef"
  zone_id      = "fedcba9876543210fedcba9876543210"
  hostname     = "key.example.com"
  origin_url   = "https://abc123.lambda-url.us-east-2.on.aws/"
  sso_emails   = ["user1@example.com", "user2@example.com"]
  allowed_idps = ["00000000-0000-0000-0000-00000000aaaa"]
}

# Defaults: people only. The hostname is proxied to the Function URL host, the Worker forwards <hostname>/*.
run "defaults" {
  command = plan

  module {
    source = "./modules/cloudflare-frontend"
  }

  assert {
    condition     = cloudflare_dns_record.this.content == "abc123.lambda-url.us-east-2.on.aws" && cloudflare_dns_record.this.proxied
    error_message = "the DNS record should point at the Function URL host, proxied"
  }

  assert {
    condition     = cloudflare_workers_route.forward.pattern == "key.example.com/*"
    error_message = "the Worker route should cover <hostname>/*"
  }

  assert {
    condition     = cloudflare_workers_script.forward.script_name == "test-forward"
    error_message = "the Worker should be named <project_name>-forward"
  }

  assert {
    condition     = cloudflare_zero_trust_access_application.this.domain == "key.example.com" && cloudflare_zero_trust_access_application.this.type == "self_hosted"
    error_message = "the Access application should lock the hostname"
  }

  assert {
    condition     = length(cloudflare_zero_trust_access_policy.sso) == 1 && length(cloudflare_zero_trust_access_policy.sso["sso"].include) == 2
    error_message = "one SSO policy with one rule per address"
  }

  assert {
    condition     = length(cloudflare_zero_trust_access_service_token.this) == 0 && length(cloudflare_zero_trust_access_policy.service_token) == 0
    error_message = "service_token = false: no token, no policy for programs"
  }

  assert {
    condition     = output.service_token_client_id == null
    error_message = "service_token = false: the token outputs are null"
  }

  assert {
    condition     = cloudflare_zero_trust_access_application.this.allowed_idps == toset(["00000000-0000-0000-0000-00000000aaaa"]) && cloudflare_zero_trust_access_application.this.auto_redirect_to_identity
    error_message = "one sign-in method: only that one, with the redirect straight to it"
  }

  assert {
    condition     = length(data.cloudflare_zero_trust_access_identity_providers.account) == 0
    error_message = "allowed_idps given: the account's methods are not looked up"
  }
}

# allowed_idps = []: the account's one-time PIN is looked up; an account without one is refused, not left open to
# every method.
run "no_one_time_pin_rejected" {
  command = plan

  module {
    source = "./modules/cloudflare-frontend"
  }

  variables {
    allowed_idps = []
  }

  expect_failures = [cloudflare_zero_trust_access_application.this]
}

# service_token = true: the service's own token and a non_identity policy next to the SSO one.
run "service_token" {
  command = plan

  module {
    source = "./modules/cloudflare-frontend"
  }

  variables {
    service_token = true
  }

  assert {
    condition     = cloudflare_zero_trust_access_service_token.this[0].name == "test"
    error_message = "the service token should be named <project_name>"
  }

  assert {
    condition     = cloudflare_zero_trust_access_policy.service_token["service_token"].decision == "non_identity"
    error_message = "programs enter through a non_identity policy"
  }

  assert {
    condition     = length(cloudflare_zero_trust_access_application.this.policies) == 2
    error_message = "the application should carry both policies"
  }
}

# Programs only: no SSO policy.
run "programs_only" {
  command = plan

  module {
    source = "./modules/cloudflare-frontend"
  }

  variables {
    sso_emails    = []
    service_token = true
  }

  assert {
    condition     = length(cloudflare_zero_trust_access_policy.sso) == 0
    error_message = "sso_emails = []: no policy for people"
  }
}

# Nobody may enter: rejected.
run "rejects_no_door" {
  command = plan

  module {
    source = "./modules/cloudflare-frontend"
  }

  variables {
    sso_emails = []
  }

  expect_failures = [var.sso_emails]
}

# origin_url with a path: rejected.
run "rejects_origin_path" {
  command = plan

  module {
    source = "./modules/cloudflare-frontend"
  }

  variables {
    origin_url = "https://abc123.lambda-url.us-east-2.on.aws/ui/"
  }

  expect_failures = [var.origin_url]
}
