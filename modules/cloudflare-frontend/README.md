# cloudflare-frontend

One hostname in front of one Lambda Function URL, entered only through Cloudflare Access.

One apply creates the whole Cloudflare side of a service:

| Resource | What it does |
|---|---|
| DNS record | `<hostname>` → the Function URL host, proxied |
| Worker + route | forwards `<hostname>/*` to the Function URL (a Function URL rejects a foreign `Host`) |
| Access application | the lock on the hostname |
| Access policies | people by email (`sso_emails`), programs by this service's own service token |
| Service token | optional; opens this application only |

People and programs share the one URL: a person signs in through Access in the browser, a program sends
`CF-Access-Client-Id` and `CF-Access-Client-Secret` with every request.

## Use

```hcl
provider "cloudflare" {
  api_token = var.cloudflare_api_token
}

module "keepass" {
  source  = "cloudformer/infra/aws//modules/s3keepass"
  # ...
  cloudflare_auth = { enabled = true, team = var.cloudflare_team, aud = module.frontend.aud }
}

module "frontend" {
  source = "cloudformer/infra/aws//modules/cloudflare-frontend"

  project_name  = "keepass"
  account_id    = var.cloudflare_account_id
  zone_id       = var.cloudflare_zone_id
  hostname      = "key.example.com"
  origin_url    = module.keepass.console_url
  sso_emails    = ["user1@example.com", "user2@example.com"]
  service_token = true # false = no program may enter
}
```

The service module checks the Access JWT again with `aud = module.frontend.aud`, so the raw Function URL is
closed as well.

## The API token Terraform needs

A Cloudflare API token with:

- Account › Workers Scripts: Edit
- Account › Access: Apps and Policies: Edit
- Account › Access: Service Tokens: Edit
- Zone › DNS: Edit
- Zone › Workers Routes: Edit

## The service token

Terraform creates the token and outputs it; everything after that is done by hand.

1. After the first apply, read `terraform output service_token_client_id` and
   `terraform output -raw service_token_client_secret`, and store both where the programs fetch them (SSM).
2. Rotate in the Cloudflare dashboard, then update the stored value. Terraform ignores the rotation: the plan
   stays empty, and the secret in the state is the first one, dead after the rotation.

Cloudflare shows a secret only once, so the first one is kept in the Terraform state: keep the state in a
private, encrypted backend. The token stops working after `service_token_duration` (one year by default).
