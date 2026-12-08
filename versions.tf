terraform {
  required_version = ">= 1.11"

  required_providers {
    saviynt = {
      source  = "saviynt/saviynt"
      version = "~> 0.3.11"
    }
  }

  # Remote state in Azure Blob Storage, one state file per environment.
  # Storage account, container and key are passed with -backend-config at init time.
  backend "azurerm" {
    use_oidc         = true
    use_azuread_auth = true
  }
}
