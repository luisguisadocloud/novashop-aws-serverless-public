variable "name" {
  description = "Nombre de la función Lambda. Se prefija con project-env."
  type        = string
}

variable "prefix" {
  description = "Prefijo para nombrar recursos (project-env)."
  type        = string
}

variable "handler" {
  description = "Handler de la función Lambda (archivo.función)."
  type        = string
  default     = "app.handler"
}

variable "runtime" {
  description = "Runtime de Lambda."
  type        = string
  default     = "nodejs22.x"
}

variable "zip_path" {
  description = "Ruta al archivo zip con el código de la función."
  type        = string
}

variable "timeout" {
  description = "Timeout de la función en segundos."
  type        = number
  default     = 30
}

variable "memory_size" {
  description = "Memoria asignada a la función en MB."
  type        = number
  default     = 128
}

variable "environment_variables" {
  description = "Variables de entorno para la función."
  type        = map(string)
  default     = {}
}

variable "extra_policy_json" {
  description = "Política IAM inline en JSON con permisos adicionales para la función."
  type        = string
  default     = ""
}

variable "has_extra_policy" {
  description = "Indica si la función tiene permisos adicionales. Controla si se crea aws_iam_role_policy."
  type        = bool
  default     = true
}
