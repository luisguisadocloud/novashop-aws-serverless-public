locals {
  prefix = "${var.project}-${var.env}"

  # ARN del event bus calculado localmente para romper dependencias circulares.
  # project-order-state necesita este ARN en su política IAM, pero el bus
  # lo crea el módulo eventbridge. Calcularlo aquí evita el ciclo.
  event_bus_name = "${local.prefix}-bus"
  event_bus_arn  = "arn:aws:events:${data.aws_region.current.id}:${data.aws_caller_identity.current.account_id}:event-bus/${local.event_bus_name}"

  common_tags = {
    Project     = var.project
    Environment = var.env
    ManagedBy   = "terraform"
  }
}
