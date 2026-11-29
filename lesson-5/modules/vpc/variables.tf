variable "vpc_cidr_block" {
  description = "CIDR-блок для VPC"
  type        = string
}

variable "public_subnets" {
  description = "Список CIDR-блоків для публічних підмереж"
  type        = list(string)
}

variable "private_subnets" {
  description = "Список CIDR-блоків для приватних підмереж"
  type        = list(string)
}

variable "availability_zones" {
  description = "Список зон доступності (по одній на кожну пару підмереж)"
  type        = list(string)

  validation {
    condition     = length(var.availability_zones) >= 1
    error_message = "Потрібно вказати хоча б одну зону доступності."
  }
}

variable "vpc_name" {
  description = "Назва VPC (використовується в тегах)"
  type        = string
}
