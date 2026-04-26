output "bus_arn" {
  description = "ARN del event bus."
  value       = aws_cloudwatch_event_bus.this.arn
}

output "bus_name" {
  description = "Nombre del event bus."
  value       = aws_cloudwatch_event_bus.this.name
}
