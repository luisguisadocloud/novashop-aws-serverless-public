variable "prefix" {
  description = "Prefijo para nombrar recursos (project-env)."
  type        = string
}

variable "env" {
  description = "Nombre del stage de API Gateway."
  type        = string
}

variable "create_order_invoke_arn" {
  description = "ARN de invocación de la Lambda create-order."
  type        = string
}

variable "create_order_function_name" {
  description = "Nombre de la Lambda create-order (para el aws_lambda_permission)."
  type        = string
}

variable "get_order_invoke_arn" {
  description = "ARN de invocación de la Lambda get-order."
  type        = string
}

variable "get_order_function_name" {
  description = "Nombre de la Lambda get-order (para el aws_lambda_permission)."
  type        = string
}

variable "process_order_blocking_invoke_arn" {
  description = "ARN de invocación de la Lambda process-order-blocking."
  type        = string
}

variable "process_order_blocking_function_name" {
  description = "Nombre de la Lambda process-order-blocking (para el aws_lambda_permission)."
  type        = string
}
