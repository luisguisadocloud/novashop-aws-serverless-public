variable "table_name" {
  description = "Nombre de la tabla DynamoDB."
  type        = string
}

variable "hash_key" {
  description = "Partition key de la tabla."
  type        = string
  default     = "orderId"
}

variable "range_key" {
  description = "Sort key de la tabla. null si la tabla no tiene sort key."
  type        = string
  default     = null
}

variable "range_key_type" {
  description = "Tipo del sort key: S (String), N (Number), B (Binary)."
  type        = string
  default     = "N"
}

variable "enable_streams" {
  description = "Habilita DynamoDB Streams en la tabla."
  type        = bool
  default     = false
}

variable "stream_view_type" {
  description = "Tipo de vista del stream: NEW_IMAGE, OLD_IMAGE, NEW_AND_OLD_IMAGES, KEYS_ONLY."
  type        = string
  default     = "NEW_IMAGE"
}
