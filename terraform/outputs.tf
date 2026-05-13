output "web_app_url" {
  value = "https://${azurerm_linux_web_app.main.default_hostname}"
}
output "web_app_name" {
  value = azurerm_linux_web_app.main.name
}
output "resource_group_name" {
  value = azurerm_resource_group.main.name
}
output "acr_login_server" {
  value = azurerm_container_registry.main.login_server
}
output "acr_name" {
  value = azurerm_container_registry.main.name
}