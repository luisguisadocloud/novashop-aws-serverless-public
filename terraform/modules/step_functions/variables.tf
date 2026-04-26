variable "prefix" {
  description = "Prefijo para nombrar recursos (project-env)."
  type        = string
}

variable "reserve_inventory_arn" {
  description = "ARN de la Lambda reserve-inventory."
  type        = string
}

variable "fraud_check_arn" {
  description = "ARN de la Lambda fraud-check."
  type        = string
}

variable "authorize_payment_arn" {
  description = "ARN de la Lambda authorize-payment."
  type        = string
}

variable "complete_order_arn" {
  description = "ARN de la Lambda complete-order."
  type        = string
}

variable "refund_payment_arn" {
  description = "ARN de la Lambda refund-payment (compensacion)."
  type        = string
}

variable "release_inventory_arn" {
  description = "ARN de la Lambda release-inventory (compensacion)."
  type        = string
}

variable "fail_order_arn" {
  description = "ARN de la Lambda fail-order."
  type        = string
}
