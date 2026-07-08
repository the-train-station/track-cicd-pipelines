# =============================================================================
# CI/CD Build Infrastructure: AWS CodeBuild + Supporting Resources
# =============================================================================
# Provisions a minimal, learner-reproducible CI/CD build environment:
#   - An S3 bucket for build artifacts
#   - A CloudWatch log group for build logs (short retention to limit cost)
#   - An IAM role + scoped policy CodeBuild assumes to run builds
#   - The CodeBuild project itself
#
# No EC2 runner fleet, no NAT gateway, no always-on compute. CodeBuild is
# fully serverless: you pay per build-minute when a build actually runs, plus
# small S3 and CloudWatch storage costs. Run `terraform destroy` after this
# lab to avoid ongoing storage charges — see lab/README.md for the teardown
# walkthrough and verification checklist.
# =============================================================================

terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

data "aws_caller_identity" "current" {}

# -----------------------------------------------------------------------------
# S3 bucket for CodeBuild artifacts
# -----------------------------------------------------------------------------
resource "aws_s3_bucket" "artifacts" {
  bucket = "${var.project_name}-artifacts-${data.aws_caller_identity.current.account_id}"

  # Required so `terraform destroy` can remove the bucket even if it still
  # holds artifact objects from past builds — without this, destroy fails
  # and the bucket (and its storage cost) lingers.
  force_destroy = true
}

resource "aws_s3_bucket_lifecycle_configuration" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id

  rule {
    id     = "expire-old-artifacts"
    status = "Enabled"

    filter {}

    expiration {
      days = 14
    }
  }
}

# -----------------------------------------------------------------------------
# CloudWatch log group for build logs
# -----------------------------------------------------------------------------
resource "aws_cloudwatch_log_group" "codebuild" {
  name              = "/codebuild/${var.project_name}"
  retention_in_days = 14 # short retention — CloudWatch log storage is billed per GB
}

# -----------------------------------------------------------------------------
# IAM role CodeBuild assumes to run builds
# -----------------------------------------------------------------------------
resource "aws_iam_role" "codebuild" {
  name = "${var.project_name}-codebuild-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "codebuild.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "codebuild" {
  name = "${var.project_name}-codebuild-policy"
  role = aws_iam_role.codebuild.id

  # Scoped to exactly the resources this project needs: its own log group
  # and its own artifact bucket. No wildcard resource ARNs.
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents",
        ]
        Resource = [
          "${aws_cloudwatch_log_group.codebuild.arn}:*",
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:GetBucketAcl",
          "s3:GetBucketLocation",
        ]
        Resource = [
          aws_s3_bucket.artifacts.arn,
          "${aws_s3_bucket.artifacts.arn}/*",
        ]
      },
    ]
  })
}

# -----------------------------------------------------------------------------
# CodeBuild project
# -----------------------------------------------------------------------------
resource "aws_codebuild_project" "this" {
  name          = var.project_name
  description   = "CI build project provisioned by Terraform for the ${var.project_name} lab"
  service_role  = aws_iam_role.codebuild.arn
  build_timeout = 10 # minutes — keep short; this is a lab project, not production

  artifacts {
    type      = "S3"
    location  = aws_s3_bucket.artifacts.bucket
    packaging = "ZIP"
  }

  environment {
    # BUILD_GENERAL1_SMALL is the cheapest compute type CodeBuild offers.
    compute_type                = "BUILD_GENERAL1_SMALL"
    image                       = "aws/codebuild/amazonlinux2-x86_64-standard:5.0"
    type                        = "LINUX_CONTAINER"
    image_pull_credentials_type = "CODEBUILD"
  }

  source {
    type      = "GITHUB"
    location  = var.source_repo_url
    buildspec = "buildspec.yml"
  }

  logs_config {
    cloudwatch_logs {
      group_name = aws_cloudwatch_log_group.codebuild.name
    }
  }
}
