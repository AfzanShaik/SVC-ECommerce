# Storefront infrastructure

Run Terraform from `terraform/` with Terraform 1.11 or later. The default workspace manages the development storefront in Mumbai. The CloudFront web ACL and the pricing subscription use the `aws.global` provider in `us-east-1`.

## Layout

| Path | Responsibility |
| --- | --- |
| `main.tf` | Connects the service modules |
| `terraform.tfvars`, `variables.tf` | Non-secret environment settings and input validation |
| `data.tf`, `locals.tf` | Account ID, names, tags, and the storefront and GitHub Actions policies |
| `versions.tf` | Terraform and AWS provider versions, regions and default tags |
| `backend.tf` | S3 state location, encryption and locking |
| `output.tf` | Bucket name, CloudFront URL, distribution ID and plan status |
| `iam/` | GitHub OIDC provider, trust and roles |
| `s3/` | Private storefront bucket, public access block and read policy |
| `cloudfront/` | Distribution, HTTPS redirect, cache policy and signed origin access |
| `wafv2/` | Dedicated global web ACL and IP rate limit |
| `pricing_plan_manager/` | CloudFront Free subscription and activation check |
| `tests/` | Terraform tests with mocked AWS providers |

Each service folder has one `main.tf` with its inputs, resources and outputs.

## Run locally

Terraform automatically reads `terraform.tfvars`. Use a named AWS profile for credentials. If you use the project-local credentials file, select that file and your profile in the current PowerShell session.

```powershell
$env:AWS_SHARED_CREDENTIALS_FILE = (Resolve-Path '../.aws/credentials').ProviderPath
$env:AWS_PROFILE = '<project-profile>'
aws sts get-caller-identity
terraform init
terraform fmt -check -recursive
terraform validate
terraform test
terraform plan '-out=storefront.tfplan'
```

The last CloudFront creation attempt returned an AWS account verification error. Resolve that restriction before applying. The web ACL is created first and can accrue [separate charges](https://aws.amazon.com/waf/pricing/) if a distribution or subscription fails.

After reviewing the plan, use `terraform apply storefront.tfplan`. Check that `terraform output cloudfront_plan` reports `FREE` and `ACTIVE`. Publish the built site, including `index.html`, to the bucket named by `terraform output -raw storefront_bucket`. The CloudFront hostname includes HTTPS.

## State and access

The independently managed S3 bucket in `backend.tf` stores the development state at `dev/terraform.tfstate`. It has versioning, server-side encryption, public access blocking and an HTTPS-only bucket policy. Terraform uses a temporary `.tflock` object alongside the state. Keep state, plans, credentials and local backups out of Git.

Terraform initializes the backend before reading environment inputs. Changing `environment` in `terraform.tfvars` does not select a different state. Configure a distinct backend key before adding another environment.

The storefront bucket exposes its regional endpoint before the policy is attached. CloudFront uses that endpoint to create the distribution. The subscription module releases the distribution ARN to the bucket policy only after the Free plan is active. This keeps the bucket private throughout setup.

## GitHub Actions

The [workflow](../.github/workflows/terraform.yml) runs on owner pushes to this repository. Both GitHub and AWS check the repository and actor IDs. Pull requests and forks cannot trigger these deployments.

| Push branch | Operations |
| --- | --- |
| `feature/**` or `feature-*` | Check formatting, validate, run mocked tests and plan |
| `main` | Same checks, then run a separate apply job |

Run `terraform output github_role_arns` with the configured AWS profile. In GitHub **Settings → Secrets and variables → Actions → Variables**, set the following repository variables.

| Variable | Output field |
| --- | --- |
| `AWS_TERRAFORM_PLAN_ROLE_ARN` | `plan` |
| `AWS_TERRAFORM_APPLY_ROLE_ARN` | `apply` |

The plan role can read storefront configuration and state. Its only writes are for the state lock. The apply role can update the storefront resources and write the state. Neither role can administer IAM or configure the backend bucket. The Pricing Plan Manager API requires account-level subscription creation permission. The workflow has no paid-plan approval or subscription update permission.

Formatting and validation run without AWS credentials. The plan job previews changes under the plan role. On `main`, the apply job generates a fresh plan and checks that the commit is still the branch tip before applying that file. The preview can differ from the deployment plan if state changes between jobs. Plan files stay on the runner and the public logs show only change counts and errors.

Pushing to `main` deploys automatically. An authorized operator manages changes to the GitHub roles separately with Terraform.
