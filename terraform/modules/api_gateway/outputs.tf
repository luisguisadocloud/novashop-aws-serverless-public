output "api_id" {
  description = "ID del REST API."
  value       = aws_api_gateway_rest_api.this.id
}

output "base_url" {
  description = "URL base del API Gateway (incluye el stage)."
  value       = aws_api_gateway_stage.this.invoke_url
}
