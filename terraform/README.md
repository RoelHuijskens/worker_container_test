# Supporting Azure infrastructure

This configuration provisions the infrastructure for the
[containerized Terraform worker](../container_job/README.md). See the
[project overview](../README.md) for the full execution flow.

## Resources and access

- Resource group `test_app_job` and Basic Azure Container Registry
  `roelsregistry`, with its admin account disabled.
- Container Apps environment, Log Analytics workspace, and manually triggered
  job. The job pulls `storage-container-job:latest` from the registry.
- Storage account `roelsstateofmind`, with private `tfstate` and `job-logs`
  containers. Blob versioning is enabled and a lifecycle policy deletes logs,
  their snapshots, and versions after approximately 30 days.
- A Microsoft Entra application and service principal for alternative local
  authentication. No credentials are created for it.
- Role assignments for the job identity: `AcrPull` on the registry, `Storage
  Account Contributor` on the resource group, and `Storage Blob Data
  Contributor` on each state and log container. The service principal receives
  the storage-account role and state-container data access.

`Storage Account Contributor` is a broad management role, including access to
storage account keys. The registry uses a public endpoint; restrict network
access separately if required. The AzureAD provider's authenticated identity
owns the application and service principal; changing that identity on a later
apply can change their owners.

The resource group, registry, and state account are in Sweden Central. The
Container Apps environment, job, and workspace default to West Europe. Set
`TF_VAR_container_apps_location` to change the latter region. Set
`TF_VAR_container_job_storage_account_name` to the globally unique name of the
storage account the worker will create. The registry and state account names are
hard-coded in `main.tf`; if changing the state account, also update the worker's
`backend.tf` before rebuilding the image.

## Prerequisites and bootstrap

Install Terraform 1.5 or later, the Azure CLI, and Docker. Sign in as the
intended application owner. The deploying identity needs Azure resource and
role-assignment permissions, permission to create Entra applications and service
principals, and the storage data-plane permissions needed by the AzureRM
provider. The identity pushing the image needs registry push access.

The job references an **existing** Container Apps environment storage mapping
named `roelmount`; neither this mapping nor its Azure Files share is created
here. Create the share and mapping separately, configure the mapping's access
and any required permissions, and put the worker's input file in the share.
The environment must exist before its storage mapping can be created.

For a new deployment, the environment and registry therefore need to exist
before the mapping is configured and the image is pushed. Provision those
prerequisites first, then apply the complete configuration after the mapping and
image are available. If resources already exist outside this Terraform state,
import them rather than attempting to create duplicates. Review every plan,
especially for existing resources.

From this directory, sign in and initialize Terraform, in PowerShell:

```powershell
az login
az account set --subscription "<subscription-id>"
$env:ARM_SUBSCRIPTION_ID = (az account show --query id --output tsv)
$env:TF_VAR_container_job_storage_account_name = "<globally-unique-storage-account-name>"
terraform init
terraform validate
```

For an initial bootstrap where the registry and environment do not yet exist,
one option is to target those prerequisites and their dependencies:

```powershell
terraform plan -target=azurerm_container_registry.registry `
  -target=azurerm_container_app_environment.container_apps
terraform apply -target=azurerm_container_registry.registry `
  -target=azurerm_container_app_environment.container_apps
```

Targeting is for this exceptional bootstrap, not routine updates. Next, create
the `roelmount` mapping, place the input file in the share, and build and push
the image using the [worker guide](../container_job/README.md). Finally, review
and apply the **complete**, untargeted configuration:

```powershell
terraform plan
terraform apply
terraform output
```

New role assignments may take several minutes to propagate. Then start the job:

```powershell
az containerapp job start `
  --name (terraform output -raw container_app_job_name) `
  --resource-group (terraform output -raw resource_group_name)
```

The root configuration stores its own Terraform state locally by default.
Protect it and use a secured remote backend for shared environments. The
worker's state is separate: do not delete its state account or container while
its resources are managed. Azure resources incur charges.
