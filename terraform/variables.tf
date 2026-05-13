variable "resource_group_name" {
  type    = string
  default = "rg-myportfolio"
}
variable "location" {
  type    = string
  default = "Southeast Asia"
}
variable "acr_name" {
  type    = string
  default = "myportfolioacr"
}
variable "docker_image_name" {
  type    = string
  default = "portfolio-app"
}
variable "app_service_plan_name" {
  type    = string
  default = "asp-myportfolio"
}
variable "web_app_name" {
  type    = string
  default = "myportfolio-webapp"
}
variable "sku_name" {
  type    = string
  default = "B1"
}