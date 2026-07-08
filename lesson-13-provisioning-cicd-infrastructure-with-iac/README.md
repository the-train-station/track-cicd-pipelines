---
title: "Provisioning CI/CD Infrastructure with IaC"
type: lab
difficulty: intermediate
tier: free
tags: ["iac", "terraform", "cicd", "runners"]
---

# Provisioning CI/CD Infrastructure with IaC

## Overview

CI/CD infrastructure — build projects, artifact storage, log groups, the IAM roles that tie them together — is infrastructure like any other, which means it should be defined in code, not clicked together in a console. When it's captured as Terraform, standing up an entire build pipeline's supporting infrastructure becomes a single `terraform apply`, tearing it down becomes a single `terraform destroy`, and the exact configuration that exists in production is readable in a diff instead of scattered across console screenshots and tribal knowledge. This lab provisions a small, real CI/CD build environment: an AWS CodeBuild project, the S3 bucket it stores artifacts in, the CloudWatch log group it writes build logs to, and the IAM role and scoped policy CodeBuild assumes to do its job. CodeBuild is a deliberate choice for this lab — it's fully serverless and scriptable without needing to provision, patch, or scale an EC2 runner fleet yourself.

The acceptance criteria this lab is built around are explicit about the full lifecycle, not just creation: infrastructure provisioned automatically via IaC, documentation for recreating it, and — just as important — a teardown process that actually cleans up so you're not paying for orphaned resources. That last point matters enough to repeat here directly: **this lab provisions real, billable AWS resources.** The example is deliberately minimal (no NAT gateways, no always-on compute, small S3/CloudWatch footprint) to keep the cost low, but "low" is not "zero," and forgetting to run `terraform destroy` after the lab is the single most common way a learning exercise turns into a surprise line item. Treat teardown as a required step of this lab, not an optional cleanup.

## Prerequisites

- An AWS account with credentials configured locally (`aws configure` or equivalent) and permission to create IAM roles, S3 buckets, CloudWatch log groups, and CodeBuild projects
- Terraform installed locally (this lab was written against Terraform >= 1.5 and the `hashicorp/aws` provider ~> 5.0)
- AWS CLI installed for the verification steps in Cleanup
- A GitHub repository URL to use as the CodeBuild source (a public repo with any `buildspec.yml` is enough for this lab — you are not required to run a real build)
- Familiarity with core Terraform commands: `init`, `plan`, `apply`, `destroy`

## Key Takeaways

1. **CI/CD infrastructure is infrastructure — put it in code.** A CodeBuild project, its IAM role, its artifact bucket, and its log group defined in Terraform are reproducible, reviewable, and diffable, unlike anything clicked together in a console.
2. **`terraform plan` is a required checkpoint, not a formality.** Reading the plan before every apply catches unintended changes (a role policy widening, a bucket being replaced) before they happen against real infrastructure.
3. **IAM policies should be scoped to exact resource ARNs.** The lab's CodeBuild role can only write to its own log group and its own artifact bucket — not `*` — which limits the blast radius if the role's credentials ever leak.
4. **Provisioning and teardown are the same discipline.** A `terraform destroy` that actually removes everything (including a non-empty S3 bucket, via `force_destroy`) is as much a part of this lab as the `apply` — cost governance depends on teardown actually working, not just existing as a command you meant to run.
5. **Documentation belongs next to the code it describes.** The `lab/README.md` walkthrough lives inside `lab/` alongside the `.tf` files it explains, so anyone who finds the module later has the usage and teardown instructions in the same place as the code.

## How to Use

### Step 1: Review the Module

Read [lab/main.tf](lab/main.tf), [lab/variables.tf](lab/variables.tf), and [lab/outputs.tf](lab/outputs.tf). Note the resources being created: an S3 bucket (with `force_destroy = true` so teardown works even if artifacts exist), a CloudWatch log group with a short retention period, an IAM role and scoped policy, and the CodeBuild project itself.

### Step 2: Initialize and Plan

```bash
cd lab
terraform init
terraform plan -var="source_repo_url=https://github.com/YOUR-ORG/YOUR-REPO"
```

Read the plan output line by line before proceeding. Confirm it shows only the resources you expect to create — nothing should show as destroyed or replaced on a first run.

### Step 3: Apply

```bash
terraform apply -var="source_repo_url=https://github.com/YOUR-ORG/YOUR-REPO"
```

Type `yes` to confirm. Terraform provisions the S3 bucket, log group, IAM role/policy, and CodeBuild project, then prints the outputs defined in `outputs.tf` (project name, bucket name, log group name, role ARN).

### Step 4: Verify the Infrastructure Exists

```bash
aws codebuild batch-get-projects --names train-station-cicd-lab
aws s3 ls | grep train-station-cicd-lab
aws logs describe-log-groups --log-group-name-prefix /codebuild/train-station-cicd-lab
```

Confirm each command returns the resource you just created. This is the same pattern you'll use in reverse during Cleanup to confirm teardown actually worked.

### Step 5: Read the Full Usage Walkthrough

[lab/README.md](lab/README.md) inside the lab directory documents every variable, how to recreate this infrastructure from scratch in a new AWS account, and a teardown verification checklist — this is the documentation the acceptance criteria call for, kept next to the code it describes.

## Cleanup

This lab provisions billable AWS resources (S3 storage, CloudWatch log storage, and the CodeBuild project itself, which is billed per build-minute only when builds actually run — the project definition itself is free, but the bucket and log group are not). Destroy them as soon as you're done with the lab.

```bash
cd lab
terraform destroy -var="source_repo_url=https://github.com/YOUR-ORG/YOUR-REPO"
```

Type `yes` to confirm. Then verify nothing was left behind:

```bash
aws codebuild list-projects | grep train-station-cicd-lab
aws s3 ls | grep train-station-cicd-lab
aws logs describe-log-groups --log-group-name-prefix /codebuild/train-station-cicd-lab
```

Expected result: all three commands return **no output** for this project's resources. If any resource still appears (a common cause: the S3 bucket had objects Terraform couldn't delete despite `force_destroy`), delete it manually and re-run `terraform destroy` until the verification commands come back empty.

## Deliverable

A **provisioned-and-torn-down IaC bundle**:

- A working Terraform module based on [lab/main.tf](lab/main.tf), [lab/variables.tf](lab/variables.tf), and [lab/outputs.tf](lab/outputs.tf), applied against your own AWS account
- The `terraform apply` output showing the four resource outputs (project name, bucket name, log group name, role ARN)
- The verification command output from Step 4 confirming the resources exist
- The verification command output from Cleanup confirming the resources are gone after `terraform destroy`
- A completed teardown checklist from [lab/README.md](lab/README.md)

## Validation

```bash
terraform -chdir=lab validate
terraform -chdir=lab plan -var="source_repo_url=https://github.com/YOUR-ORG/YOUR-REPO" -detailed-exitcode
```

Expected result: `terraform validate` reports the configuration is valid. `terraform plan -detailed-exitcode` exits `0` (no changes) if the infrastructure already matches the applied state, or `2` (changes present) before you've applied, or immediately after a manual console change has caused drift.

## Self-Assessment

Scenario question for Train Station app integration: a teammate manually added an extra IAM permission to the CodeBuild role's policy directly in the AWS console to unblock a build, without updating the Terraform. What happens the next time someone runs `terraform plan`, and how would you get the infrastructure and the code back in sync?

## Practice Notes

- Run hands-on work in a sandbox and keep a short lab log with commands, screenshots or outputs, resources created, cleanup steps, and the one pattern you would reuse in production.
- Tie the lesson back to a real delivery path: source change, validation, artifact creation, deployment, rollback, and audit evidence. Note which step would become a required check in a production repository.
- Completion checkpoint: you can explain the core idea without notes and reproduce the smallest useful example from the resource.
- Portfolio artifact: create a short note titled "Provisioning CI/CD Infrastructure with IaC - applied takeaway" with the scenario you used, the decision you made, and one follow-up task you would assign to yourself or a team.

## Related Resources

- Terraform: AWS Provider `aws_codebuild_project` resource: https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/codebuild_project
- Terraform: `force_destroy` on `aws_s3_bucket` (required for a clean teardown of a non-empty bucket): https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket
- AWS: CodeBuild User Guide: https://docs.aws.amazon.com/codebuild/latest/userguide/welcome.html
- Terraform: Best practices for IAM least privilege: https://developer.hashicorp.com/terraform/tutorials/aws/aws-iam-policy
- HashiCorp: `terraform destroy` command reference: https://developer.hashicorp.com/terraform/cli/commands/destroy

## Estimated Time

- Reviewing the Terraform module: 15-20 minutes
- `terraform init` and `terraform plan`: 10-15 minutes
- `terraform apply` and verifying resources exist: 15-20 minutes
- Reading the lab README walkthrough and completing the teardown checklist: 15-20 minutes
- `terraform destroy` and verifying teardown: 10-15 minutes
- Total for this lesson: ~1.5-2 hours
