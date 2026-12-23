output "resource_group_name" {
  description = "Name of the resource group."
  value       = azurerm_resource_group.registry.name
}

output "registry_name" {
  description = "Name of the container registry."
  value       = azurerm_container_registry.registry.name
}

output "registry_login_server" {
  description = "Container registry login server."
  value       = azurerm_container_registry.registry.login_server
}

output "storage_service_principal_client_id" {
  description = "Application (client) ID of the storage service principal."
  value       = azuread_application.storage.client_id
}

output "storage_service_principal_object_id" {
  description = "Object ID of the storage service principal."
  value       = azuread_service_principal.storage.object_id
}

output "tenant_id" {
  description = "Microsoft Entra tenant ID."
  value       = data.azuread_client_config.current.tenant_id
}

output "subscription_id" {
  description = "Azure subscription ID."
  value       = data.azurerm_client_config.current.subscription_id
}

output "state_storage_account_name" {
  description = "Storage account containing the container job's Terraform state."
  value       = azurerm_storage_account.state.name
}

output "job_logs_container_name" {
  description = "Private container holding Container Apps Job execution logs."
  value       = azurerm_storage_container.job_logs.name
}

output "container_apps_environment_name" {
  description = "Name of the Container Apps environment."
  value       = azurerm_container_app_environment.container_apps.name
}

output "container_app_job_name" {
  description = "Name of the manually triggered Container Apps Job."
  value       = azurerm_container_app_job.container_job.name
}

output "container_job_storage_account_name" {
  description = "Storage account name configured for the Container Apps Job."
  value       = var.container_job_storage_account_name
}
