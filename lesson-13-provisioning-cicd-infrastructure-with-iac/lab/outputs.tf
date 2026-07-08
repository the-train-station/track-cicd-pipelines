output "codebuild_project_name" {
  description = "Name of the provisioned CodeBuild project"
  value       = aws_codebuild_project.this.name
}

output "artifact_bucket_name" {
  description = "S3 bucket holding build artifacts — verify this is gone after `terraform destroy`"
  value       = aws_s3_bucket.artifacts.bucket
}

output "log_group_name" {
  description = "CloudWatch log group holding build logs"
  value       = aws_cloudwatch_log_group.codebuild.name
}

output "codebuild_role_arn" {
  description = "IAM role assumed by CodeBuild to run builds"
  value       = aws_iam_role.codebuild.arn
}
