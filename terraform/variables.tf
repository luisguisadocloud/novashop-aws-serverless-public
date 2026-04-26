variable "project" {
  description = "Nombre del proyecto. Se usa como prefijo en todos los recursos."
  type        = string
  default     = "novashop"
}

variable "env" {
  description = "Entorno de despliegue (dev, staging, prod)."
  type        = string
  default     = "dev"
}

variable "aws_region" {
  description = "Región AWS donde se crean todos los recursos."
  type        = string
  default     = "us-east-2"
}

variable "simulated_delay_ms" {
  description = "Delay artificial en milisegundos para las Lambdas del flujo de orden. 0 = sin delay."
  type        = number
  default     = 3000
}
