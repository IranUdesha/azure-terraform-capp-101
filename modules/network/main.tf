

resource "azurerm_virtual_network" "vnet" {

  name                = var.vnet_name
  address_space       = var.vnet_address_space
  location            = var.vnet_location
  resource_group_name = var.vnet_rg_name

  tags = {
    Environment = var.environment_type
  }

  lifecycle {
    prevent_destroy = false
  }

}

resource "azurerm_subnet" "subnets" {
  for_each = var.subnets

  name                 = each.key
  resource_group_name  = var.vnet_rg_name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = [each.value]

  dynamic "delegation" {
    
    for_each = contains(keys(var.subnet_delegations), each.key) ? [var.subnet_delegations[each.key]] : []

    content {
      name = "${each.key}-delegation"

      service_delegation {
        name    = delegation.value
        actions = ["Microsoft.Network/virtualNetworks/subnets/action"]
      }
    }
  }

  lifecycle {
    prevent_destroy = false
  }
  depends_on = [azurerm_virtual_network.vnet]
}