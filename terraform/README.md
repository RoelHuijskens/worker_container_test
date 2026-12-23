# Azure Container Registry

This Terraform configuration creates a resource group and a Basic Azure Container Registry.
The registry's admin account is disabled; grant users or managed identities appropriate
registry roles to push or pull images. The registry uses a public endpoint; restrict network
access separately if required.

It also creates a Microsoft Entra application and service principal with the Storage Account
Contributor role on the resource group. This role can manage storage accounts, including
accessing their keys; it is not limited to creating accounts. A separate storage account
holds the container job's Terraform state; the service principal has Storage Blob Data
Contributor access to its `tfstate` container.

The configuration also creates a Container Apps environment, Log Analytics workspace, and
manually triggered Container Apps Job. The job uses a system-assigned managed identity to
pull its image from ACR, manage the job's storage account, and access its Terraform state.
The job also writes each execution's console output to a private `job-logs` container in
the state storage account; a lifecycle policy removes logs after approximately 30 days.
The job expects the existing environment storage `roelmount` to point to an Azure Files
share containing `inputs.auto.tfvars`; it mounts that share at `/inputs`.
The Container Apps environment, job, and logs default to West Europe; change
`TF_VAR_container_apps_location` to override the region. Set
`TF_VAR_container_job_storage_account_name` to a globally unique name before applying.

The identity authenticated to the AzureAD provider owns both the application and service
principal. Run Terraform while signed in as the intended owner: using another identity can
change the configured owners on a later apply. No credentials are created for the service
principal; configure federated credentials or a certificate separately before using it.

## Usage

Install Terraform and the Azure CLI, then sign in as the intended owner and select a
subscription. The signed-in identity needs permission to create Entra applications and
service principals and to assign Azure roles on the resource group. The AzureRM provider
uses Entra authentication for storage Blob and Queue APIs, so the signed-in identity also
needs the relevant storage data-plane permissions. In PowerShell:

```powershell
az login
az account set --subscription "<subscription-id>"
$env:ARM_SUBSCRIPTION_ID = (az account show --query id --output tsv)
$env:TF_VAR_container_job_storage_account_name = "<globally-unique-storage-account-name>"
terraform init
terraform validate
$env:TF_VAR_state_storage_account_name = "<globally-unique-state-storage-account-name>"
terraform plan
terraform apply
terraform output -raw state_storage_account_name
```

After building and pushing the image from [container_job/README.md](../container_job/README.md),
start the job on demand:

```powershell
az containerapp job start `
  --name (terraform output -raw container_app_job_name) `
  --resource-group (terraform output -raw resource_group_name)
```

The identity used for `terraform apply` needs permission to create role assignments. Newly
assigned roles can take several minutes to propagate before the first job execution succeeds.

The resource group, registry, and state storage account are in Sweden Central; the Container
Apps region is configurable with `container_apps_location`. Registry names must be globally
unique and contain 5-50 letters and digits. The state storage account name must be globally
unique and contain 3-24 lowercase letters and digits. The
[container job](container_job/README.md) uses this state account after the root setup is applied.
Creating Azure resources incurs charges. The root configuration itself still stores its state
locally by default; protect that state file and use a secured remote backend for shared environments.
Do not delete the state account while the container job's resources are managed.

References: [AzureRM provider](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs),
[container registry resource](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/container_registry),
[AzureAD application resource](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/application).
