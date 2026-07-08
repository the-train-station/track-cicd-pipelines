variable "aws_region" {
  description = "AWS region to provision CI/CD infrastructure in"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Name used to tag and identify all resources created by this lab (bucket, role, log group, CodeBuild project)"
  type        = string
  default     = "train-station-cicd-lab"
}

variable "source_repo_url" {
  description = "HTTPS URL of the GitHub repository CodeBuild pulls source from"
  type        = string
}
