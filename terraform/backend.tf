terraform {
  backend "azurerm" {
    resource_group_name  = "rg-tfstate"
    storage_account_name = "myportfoliotfstate"
    container_name       = "tfstate"
    key                  = "react-webapp.terraform.tfstate"
  }
}