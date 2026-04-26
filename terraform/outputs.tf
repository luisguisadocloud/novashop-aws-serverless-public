output "api_base_url" {
  description = "URL base del API Gateway. Úsala para POST /orders y GET /orders/{orderId}."
  value       = module.api_gateway.base_url
}

output "event_store_table" {
  description = "Nombre de la tabla DynamoDB del event store."
  value       = module.event_store.name
}

output "read_model_table" {
  description = "Nombre de la tabla DynamoDB del read model."
  value       = module.read_model.name
}

output "event_bus_name" {
  description = "Nombre del EventBridge event bus."
  value       = module.eventbridge.bus_name
}

output "state_machine_arn" {
  description = "ARN de la State Machine de Step Functions."
  value       = module.step_functions.arn
}
