output "arn" {
  description = "ARN de la tabla DynamoDB."
  value       = aws_dynamodb_table.this.arn
}

output "name" {
  description = "Nombre de la tabla DynamoDB."
  value       = aws_dynamodb_table.this.name
}

output "stream_arn" {
  description = "ARN del DynamoDB Stream. Vacío si los streams no están habilitados."
  value       = aws_dynamodb_table.this.stream_arn
}
