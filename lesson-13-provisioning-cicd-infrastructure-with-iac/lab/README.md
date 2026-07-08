# CI/CD Infrastructure Lab — Terraform Usage Walkthrough

This module provisions a minimal AWS CodeBuild environment: the CodeBuild
project, its S3 artifact bucket, its CloudWatch log group, and the IAM role
and scoped policy CodeBuild assumes. Everything here is real, billable AWS
infrastructure — see **Cost note** and **Teardown** below before you `apply`.

## Files

| File | Purpose |
| ---- | ------- |
| `main.tf` | Provider config and all resources (S3 bucket, log group, IAM role/policy, CodeBuild project) |
| `variables.tf` | Input variables: `aws_region`, `project_name`, `source_repo_url` |
| `outputs.tf` | Outputs: project name, bucket name, log group name, role ARN |

## Cost Note

This module creates:

- An **S3 bucket** — storage cost is negligible for a lab (a handful of small artifact ZIPs), with a 14-day lifecycle rule that expires old artifacts automatically.
- A **CloudWatch log group** with 14-day retention — negligible cost unless you run a very large number of builds.
- A **CodeBuild project** using `BUILD_GENERAL1_SMALL` — CodeBuild has no idle cost; you are billed per build-minute only when a build actually runs. Defining the project and never running a build costs nothing beyond the S3/CloudWatch storage above.

There is no EC2 runner fleet, no NAT gateway, and no always-on compute in this module. The realistic cost of leaving this deployed for a few hours while you do this lab is a fraction of a cent. The realistic cost of forgetting to tear it down for months, across many labs, adds up — always destroy when you're done (see below).

## Usage: Recreating This Infrastructure From Scratch

```bash
cd lab

# 1. Initialize the working directory and download the AWS provider
terraform init

# 2. Review the plan — read every line before applying
terraform plan -var="source_repo_url=https://github.com/YOUR-ORG/YOUR-REPO"

# 3. Apply
terraform apply -var="source_repo_url=https://github.com/YOUR-ORG/YOUR-REPO"
```

To use a different AWS region or a custom project name, pass additional
`-var` flags, or create a `terraform.tfvars` file:

```hcl
aws_region      = "us-west-2"
project_name    = "my-team-cicd-lab"
source_repo_url = "https://github.com/my-org/my-repo"
```

After `apply` completes, Terraform prints the four outputs from
`outputs.tf`. Save the `artifact_bucket_name` value — you'll need it for the
teardown verification below.

## Teardown Verification Checklist

Run through this checklist every time you tear down this module, not just
once:

- [ ] Ran `terraform destroy -var="source_repo_url=..."` and confirmed with `yes`
- [ ] `aws codebuild list-projects` no longer lists the project name from `codebuild_project_name`
- [ ] `aws s3 ls` no longer lists the bucket name from `artifact_bucket_name`
- [ ] `aws logs describe-log-groups --log-group-name-prefix /codebuild/<project_name>` returns no log groups
- [ ] `aws iam list-roles --query "Roles[?contains(RoleName, '<project_name>')]"` returns an empty list
- [ ] No `terraform.tfstate` resources remain: `terraform state list` (run from `lab/`) prints nothing

If any check fails, the most common cause is a resource Terraform couldn't
delete automatically (for example, an S3 bucket with objects that predate
`force_destroy` being applied, or a manually-created resource with the same
name outside of Terraform's state). Delete the leftover resource manually
with the AWS CLI or console, then re-run `terraform destroy` to reconcile
state.
