output "arn" {
  description = "ARN de la función Lambda."
  value       = aws_lambda_function.this.arn
}

output "name" {
  description = "Nombre de la función Lambda."
  value       = aws_lambda_function.this.function_name
}

output "invoke_arn" {
  description = "ARN de invocación de la función (usado por API Gateway)."
  value       = aws_lambda_function.this.invoke_arn
}

output "role_name" {
  description = "Nombre del rol IAM de la función."
  value       = aws_iam_role.this.name
}
