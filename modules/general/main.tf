
resource "azurerm_resource_group" "rg" {
  name     = var.rg_name
  location = var.rg_location

  tags = {
    Environment = var.environment_type
  }

    lifecycle {
    prevent_destroy = true
  }
}