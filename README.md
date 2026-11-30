# terraform-aws-infra

Terraform modules for the [IdleFree](https://cloudformer.github.io/) series, published on the Terraform Registry as
`cloudformer/infra/aws`. Call a project with `source = "cloudformer/infra/aws//modules/<project>"`.

| Project | What |
|---|---|
| [s3rds](modules/s3rds) | Serverless MySQL / PostgreSQL / SQLite-compatible database on Lambda + S3 |
| [s3keepass](modules/s3keepass) | KeePass vaults (.kdbx) on S3 with a web UI; decrypted only in the browser |
| [s3shift](modules/s3shift) | Serverless Redshift: Redshift SQL on DuckDB in a Lambda, over your own S3 and RDS data |
| [lambdaflow](modules/lambdaflow) | Serverless Airflow: Airflow 3 DAG files on Lambda, Step Functions, EventBridge Scheduler and DynamoDB |
| [lambdachecks](modules/lambdachecks) | Healthchecks (cron job monitoring), unchanged, on Lambda with its database on s3rds |
| [lambdavault](modules/lambdavault) | Serverless HashiCorp Vault: the official binary in a Lambda, data in S3, unseal key in SSM (or KMS) |
| [lambdazap](modules/lambdazap) | OWASP ZAP scans of your own sites from a web UI; scanners are fresh CodeBuild instances you start and shut down |
| [lambdakali](modules/lambdakali) | A serverless Kali command console; start a scanner, type shell commands, they run on a fresh CodeBuild instance |
| [cloudflare-frontend](modules/cloudflare-frontend) | One hostname in front of a project's Function URL, entered only through Cloudflare Access: DNS record, Worker, Access application, who may sign in, the service's own token for programs |

## Layout

```
modules/
  <project>/           published module (server side): what users call
examples/
  <project>/           how a user calls modules/<project> (client side)
components/
  <project part>/      a part the projects are built from, reused across projects
tests/
  mock/                checks every project's plan without AWS, on every push
  smoke/               deploys a project for real, then destroys it, before a release
  unit/                a component's own code against a fake S3 (s3_backup), no AWS
.github/workflows/     runs the mock tests on GitHub
```

Release: `make release PROJECT=<project> VERSION=vX.Y.Z` runs both tests, then pushes the tag; the Registry publishes that version.

## Bootstrap (two things created by hand, on purpose)

Everything in this repo is Terraform — except two bootstrap items that deliberately live
outside it. Do not "adopt" them into a module later: being outside is the design.

**1. The state bucket** — Terraform cannot manage its own filing cabinet (the bucket that
holds the state would need its state held somewhere). Created once per account, versioned
(the time machine for every deployment's state):

```sh
bucket_name=<your-tfstate-bucket>
region=<your-region>
profile=<your-aws-profile>

aws --profile $profile --region $region s3 mb s3://$bucket_name
aws --profile $profile --region $region s3api put-public-access-block --bucket $bucket_name --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws --profile $profile --region $region s3api put-bucket-versioning --bucket $bucket_name --versioning-configuration Status=Enabled
aws --profile $profile --region $region s3api put-bucket-encryption --bucket $bucket_name --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
aws --profile $profile --region $region s3api put-bucket-lifecycle-configuration --bucket $bucket_name --lifecycle-configuration '{"Rules":[
  {"ID":"expire-old-state-versions","Status":"Enabled","Filter":{},
   "NoncurrentVersionExpiration":{"NoncurrentDays":90}},
  {"ID":"abort-incomplete-uploads","Status":"Enabled","Filter":{},
   "AbortIncompleteMultipartUpload":{"DaysAfterInitiation":7}}]}'
```

Private (all public access blocked), versioned (every old state kept 90 days — the undo
button), encrypted at rest, incomplete uploads swept. Backends set `use_lockfile = true`
(Terraform ≥ 1.10): concurrent applies lock through S3 itself, no DynamoDB table.

Every deployment directory points at it with a hardcoded `backend "s3"` block (backend config
cannot use variables — hardcoding is both forced and honest).

**2. The SSM parameters of the Cloudflare service tokens** — each service behind Cloudflare Access has its own
token for programs (it opens that service only). The [cloudflare-frontend](modules/cloudflare-frontend) module
creates the token (`service_token = true`) and outputs it; putting it where the programs fetch it is done by hand,
one pair of parameters per service:

```sh
service=<the service, e.g. vault>
dir=<the service's deployment directory>
region=<your-region>
profile=<your-aws-profile>

aws --profile $profile --region $region ssm put-parameter --name /$service/cloudflare/service-token/client_id \
  --type String --value "$(terraform -chdir=$dir output -raw service_token_client_id)" --overwrite
aws --profile $profile --region $region ssm put-parameter --name /$service/cloudflare/service-token/client_secret \
  --type SecureString --value "$(terraform -chdir=$dir output -raw service_token_client_secret)" --overwrite
```

Cloudflare shows a token's secret only when it is created, so that first secret is in the service's Terraform
state. Rotate in the Cloudflare dashboard (the module ignores a rotation: the plan stays empty) and store the new
secret with the second command, giving the value by hand: the copy in the state is dead from then on. Rotate
again before the token expires (one year by default).

A program that calls the service only ever receives the parameters' PATH as a plain string, in its env, with its
role allowed to read exactly those parameters; it resolves them at run time and sends them as the
`CF-Access-Client-Id` and `CF-Access-Client-Secret` headers.

MIT, see [LICENSE](LICENSE).
