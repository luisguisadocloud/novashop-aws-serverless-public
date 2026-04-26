variable "prefix" {
  description = "Prefijo para nombrar recursos (project-env)."
  type        = string
}

variable "bus_name" {
  description = "Nombre del event bus."
  type        = string
}

variable "state_machine_arn" {
  description = "ARN de la State Machine de Step Functions que se activa con OrderSubmitted."
  type        = string
}
