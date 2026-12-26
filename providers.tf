# Configure the Azure provider
terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~>5.1" # provider version 
    }
  }

  required_version = ">= 1.1.0" #terraform version
}

# Configure the Azure provider
provider "azurerm" {
    features {}

    # Register Providers on the Subscription
    resource_provider_registrations = "none" # set to 'none' to register only needed providers
    resource_providers_to_register = [
      "Microsoft.App",
      "Microsoft.KeyVault",
      "Microsoft.ManagedIdentity",
      "Microsoft.OperationalInsights"
    ]
  }

