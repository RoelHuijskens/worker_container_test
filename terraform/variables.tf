variable "container_apps_location" {
  description = "Azure region for the Container Apps environment, job, and logs."
  type        = string
  default     = "westeurope"
}

variable "container_job_storage_account_name" {
  description = "Globally unique storage account name created by the Container Apps Job."
  type        = string
  default     = "roelsteststrogae"

  validation {
    condition     = can(regex("^[a-z0-9]{3,24}$", var.container_job_storage_account_name))
    error_message = "The Container Apps Job storage account name must contain 3-24 lowercase letters and digits."
  }
}