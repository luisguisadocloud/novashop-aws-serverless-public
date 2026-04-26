output "arn" {
  description = "ARN de la State Machine."
  value       = aws_sfn_state_machine.this.arn
}

output "name" {
  description = "Nombre de la State Machine."
  value       = aws_sfn_state_machine.this.name
}
