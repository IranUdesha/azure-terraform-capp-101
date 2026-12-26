variable "environment_type" {
  description = "Environment type, applied as a tag"
  type        = string
}

variable "subnet_delegations" {
  description = "Map of subnet name => service to delegate the subnet to"
  type        = map(string)
  default     = {}
}

variable "subnets" {
  description = "Map of subnet name => CIDR block"
  type        = map(string)
}

variable "vnet_address_space" {
  description = "Address space of the virtual network"
  type        = list(string)
}

variable "vnet_location" {
  description = "Azure region for the virtual network"
  type        = string
}

variable "vnet_name" {
  description = "Name of the virtual network"
  type        = string
}

variable "vnet_rg_name" {
  description = "Name of the resource group that holds the virtual network"
  type        = string
}
