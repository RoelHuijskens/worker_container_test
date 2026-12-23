terraform {
  backend "azurerm" {
    storage_account_name = "roelsstateofmind"
    container_name       = "tfstate"
    key                  = "container-job.tfstate"
    use_azuread_auth     = true
  }
}