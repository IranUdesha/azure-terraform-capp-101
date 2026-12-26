variable "environment_type" {
  description = "Environment type, applied as a tag"
  type        = string
}

variable "rg_location" {
  description = "Azure region for the resource group"
  type        = string
}

variable "rg_name" {
  description = "Name of the resource group"
  type        = string
}
