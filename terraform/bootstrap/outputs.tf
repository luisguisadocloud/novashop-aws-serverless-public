output "state_bucket_name" {
  description = "Nombre del bucket S3 para el estado remoto. Cópialo en backend.tf."
  value       = aws_s3_bucket.terraform_state.bucket
}

output "lock_table_name" {
  description = "Nombre de la tabla DynamoDB para bloqueo de estado."
  value       = aws_dynamodb_table.terraform_locks.name
}

output "github_actions_role_arn" {
  description = "ARN del rol que GitHub Actions asume. Guárdalo como AWS_ROLE_ARN en los secrets del repo."
  value       = aws_iam_role.github_actions.arn
}
