# terraform-aws-infra — working notes for Claude

The Terraform modules of the **IdleFree** series (https://cloudformer.github.io), published on the
public Terraform Registry as `cloudformer/infra/aws`. One repository for every project's infrastructure; a
user calls one project module and passes a few variables:

```hcl
module "db" {
  source  = "cloudformer/infra/aws//modules/s3rds"
  version = "~> 0.1"
  project_name          = "myapp"
  http_auth = {
    enabled  = true
    username = "admin"
    password = var.db_password
  }
}
```

## Layout

```
main.tf          empty: the Registry requires a root module; nobody calls it
modules/<p>/     one per project: the public entry, shown on the Registry. Composes components/,
                 pins the project's package (e.g. s3rds[server]==0.3.5). README.md = the usage docs.
components/<c>/  building blocks used by modules/*: s3_bucket, lambda, (dynamodb_table, iam_role … when needed)
examples/<p>/    a minimal call of modules/<p> from the Registry (stable); latest / local sources as comments.
                 make smoke deploys a copy in .smoke/<p>/ with source = this repo's modules/<p>
tests/mock/      <p>.tftest.hcl: terraform test with mocked providers, plan only, no AWS
tests/smoke/     <p>.py: run against the deployed examples/<p>
tests/unit/      pytest for a component's own code, against a fake S3 (moto), no AWS: test_s3_backup.py
Makefile         test / smoke PROJECT=<p> / release PROJECT=<p> VERSION=vX.Y.Z
```

## Principles

1. **People call `modules/<p>` only.** A project module composes components; it holds no resource another
   project would need too. Entries live under `modules/` because the Registry lists only that directory.
2. **Components are building blocks, one AWS service each.** `lambda` bundles what belongs to one function:
   its IAM role and policy, log group (14 days, IAM may write only there), Function URL, concurrency. Other
   services (s3, dynamodb, standalone iam) are separate components. A component is written when the first
   project needs it, not before.
3. **Typed variables with a `description` each**, `validation` where a wrong value would deploy something
   broken or open. The Registry builds the Inputs / Outputs pages from them — no hand-written variable tables.
4. **Defaults are Frank's own setup** (e.g. `force_destroy = true`, `db_ro = true`); others override what
   they need. Required variables are only what has no sensible default (project name, credentials).
5. **No `provider` or `backend` in modules or components** — the caller owns them. Required provider
   versions are declared once per module in `versions.tf`.
6. **`project_name` derives every name** (bucket, functions, roles); names must not collide across
   projects in one account. Least-privilege IAM; destroy must work.
7. **The public surface of `modules/` only grows**: paths, variable names, output names — add, never rename
   or remove; every module shares one version tag, so one break breaks everybody. `components/` may change
   freely (callable, but not promised). A break is Frank's call first.
8. **A project module deploys a released package from PyPI**, never a working tree. Its version is a
   variable (`<project>_version`) whose default is the release this module was tested with; users upgrade
   by setting it, Frank moves the default once a release is proven. The project's own repo keeps its own
   `terraform/` that deploys its working tree for pre-release tests; this repo is distribution.
9. **Docs live in one place**: `modules/<p>/README.md` (the Registry shows the same file). The root README,
   project READMEs, PyPI pages and the org profile only link to it.

## Secrets (the constitution, settled 2026-11-27; service tokens per service since 2026-11-29)

What a module's variables and env may carry:

| Kind | In tfvars / variables | In the Lambda env | At runtime |
|---|---|---|---|
| Plain config (region, names, flags) | the real value | the real value | used as-is |
| Ordinary console sign-in (`http_auth.password`, lambdachecks' `secret_key`) | the real password (tfvars, gitignored), or `ssm:/<parameter>`: Terraform reads that hand-made parameter when it runs (`components/secret`), so the tfvars carries no secret | value (in the state too, either way) | compared directly |
| Important consoles (s3keepass, vault UI) | nothing — Cloudflare Access in front | — | email verification |
| Machine bootstrap (a service's own CF service token: one per service, it opens that service only) | **only its SSM reference** (`ssm:/<service>/cloudflare/service-token/client_id` and `…/client_secret`, or the ARNs) | those pointer strings | program reads SSM via its own IAM role (the module grants read on exactly those parameters) |
| Business secrets (Claude/GitHub/PyPI/game tokens) | nothing, ever | only `VAULT_ADDR` + the vault role name | program logs in with its IAM identity (vault `aws` auth), gets a 15-min token, reads its own kv path |

Never bake a secret value into tfvars-for-machines, env, images or state. lambdavault serves
running programs only (Lambda/EC2/CodeBuild) — it is not a terraform value source.

One exception, in the owning service's state only: the first secret of the service token that
`cloudflare-frontend` creates. Cloudflare returns a secret once, at creation, so Terraform holds it;
Frank puts it into SSM by hand (README → Bootstrap) and a rotation in the Cloudflare dashboard kills
the copy in the state. The module never rotates and never writes SSM.

### Who provisions secrets, and the paths

Terraform (modules and deployments) only **reads** SSM and Vault secrets — it never creates or
rotates them. They are provisioned **by hand** (bootstrap / operator), the one machine-written
exception being the vault unseal key, which the running vault writes once at `vault operator init`.
To add a secret: put it in SSM or Vault first, then reference it (SSM via an `ssm:/…` pointer
resolved by `ephemeral` / `data` in the deployment root; Vault via the running program's own `aws`
auth).

Paths:
- SSM `/terraform/<vendor>/<secret>` — read by Terraform at apply (e.g. the Cloudflare / Vultr
  provider token). Account-level, shared across deployments.
- SSM `/<project_name>/<secret>` — read by that deployment's running compute via its IAM role
  (service token, unseal key). Keyed on `project_name`, never the module type, so instances never
  collide and IAM scopes to `/<project_name>/*`.
- Vault `secret/<domain>/<vendor>` — business / AI keys a running program reads (e.g.
  `secret/ai/openai`). Never SSM unless Terraform apply itself needs the value.

## How we work

- Discuss first, build after an explicit go ("开始 / 建吧 / 可以了").
- Frank runs every command (terraform, git, tags, Registry). Claude edits code and gives the commands, with
  `-chdir` / `git -C`, never `cd`.
- English everywhere.
- Version tags are Frank's call; never propose a number.

## Tests

| | mock (`make test`) | smoke (`make smoke PROJECT=<p>`) |
|---|---|---|
| Question | is the plan right? (endpoints, names, IAM scope, rejected input, public surface) | does a real deployment work? |
| How | `terraform test` on `tests/mock/`, providers mocked; seconds, no AWS | apply `examples/<p>`, run `tests/smoke/<p>.py`, destroy |
| When | every change; CI on every push / PR to main | before a release, for the projects it touches |
| Scope | always all of `tests/mock/` | only the project being released |

- One file per project on each side, same name: `tests/mock/<p>.tftest.hcl`, `tests/smoke/<p>.py`.
- **Boundary rule:** smoke a project only when its own files changed: `modules/<p>/`, `examples/<p>/` or
  `tests/smoke/<p>.py`. A change in `components/` is covered by mock tests only (the projects' mock tests, or a
  component's own one) — no smoke.
- Components are covered through the modules that use them. A component gets its own
  `tests/mock/<c>_component.tftest.hcl` only when a branch of it is used by no module, or it is shared by
  three or more modules.

## Release

1. Change a module or component; for a new package version, move the `<project>_version` default in `modules/<p>`.
2. Commit and push; CI runs the mock tests.
3. `AWS_PROFILE=… TF_VAR_…=… make release PROJECT=<project> VERSION=vX.Y.Z`: mock tests, smoke tests, then tag + push — the Registry
   picks the tag up by webhook.
