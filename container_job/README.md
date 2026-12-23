# Containerized Terraform storage worker

This image runs Terraform to manage a Standard LRS storage account and private
blob containers. The [infrastructure configuration](../terraform/README.md)
provides the Azure Container Apps Job, registry, identities, state and logs.
See the [project overview](../README.md) for the complete workflow.

Azure job executions read container names from an Azure Files share. Without an
input-file setting, the local Docker run generates `worker-1` through
`worker-3` and passes them to Terraform through `TF_VAR_container_names`. The
worker defaults to the existing `test_app_job` resource group in
`swedencentral`.

## Build, push, and run locally

Run these Bash commands from this directory. The registry must exist before the
push; the state account and the service principal's access must exist before the
local run. The subscription, tenant, and client IDs come from root Terraform
outputs. Terraform does not create a service principal secret: provision one
separately before using this local example. Choose a globally unique storage
account name. The Azure CLI identity used for the push needs registry push access.

```bash
set -euo pipefail
ACR_NAME="$(terraform -chdir=../terraform output -raw registry_name)"
ACR_LOGIN_SERVER="$(terraform -chdir=../terraform output -raw registry_login_server)"
IMAGE="$ACR_LOGIN_SERVER/storage-container-job:latest"
az acr login --name "$ACR_NAME"
docker build -t storage-container-job -t "$IMAGE" .
docker push "$IMAGE"

export ARM_SUBSCRIPTION_ID="$(terraform -chdir=../terraform output -raw subscription_id)"
export ARM_TENANT_ID="$(terraform -chdir=../terraform output -raw tenant_id)"
export ARM_CLIENT_ID="$(terraform -chdir=../terraform output -raw storage_service_principal_client_id)"
read -rsp "Service principal client secret: " ARM_CLIENT_SECRET
printf '\n'
export ARM_CLIENT_SECRET
export TF_VAR_storage_account_name="<globally-unique-storage-account-name>"

docker run --rm \
  -e ARM_SUBSCRIPTION_ID -e ARM_TENANT_ID -e ARM_CLIENT_ID -e ARM_CLIENT_SECRET \
  -e TF_VAR_storage_account_name storage-container-job
```

The storage account name must be 3-24 lowercase letters or digits. To override
defaults, pass `-e
TF_VAR_resource_group_name`, `-e TF_VAR_location`, or `-e CONTAINER_PREFIX`
after setting the corresponding environment variable. The prefix must be at
most 61 characters, using lowercase letters, digits, and single hyphens, and
must start and end with a letter or digit.

After changing the Dockerfile or job scripts, rebuild the image before running it.

## Start the Azure Container Apps Job

The Azure job mounts the existing Container Apps environment storage `roelmount`
at `/inputs`. Create the mapping and underlying Azure Files share separately as
described in the [infrastructure guide](../terraform/README.md). Put
`inputs.auto.tfvars` at the root of that share, saved as UTF-8, with at least
one valid blob container name:

```hcl
container_names = ["reports", "uploads", "archive"]
```

The job explicitly passes this file to Terraform. It fails if the file is absent
or unreadable. The file can also set other declared Terraform inputs; its values
take precedence over `TF_VAR_` environment variables. Every execution uses this
shared file. Since the job automatically applies changes, removing or renaming a
container in the file can delete the corresponding managed Azure container and
its contents. If Terraform reports an invalid character encoding, re-save the
file as UTF-8 rather than UTF-16.

After applying the root Terraform configuration and pushing the image to ACR,
start the manually triggered job with Azure CLI:

```bash
az containerapp job start \
  --name "$(terraform -chdir=../terraform output -raw container_app_job_name)" \
  --resource-group "$(terraform -chdir=../terraform output -raw resource_group_name)"
```

Alternatively, start it with Python and print the execution name:

```bash
python -m pip install -r requirements-start-job.txt
az login
python ../start_job.py --subscription-id "$(terraform -chdir=../terraform output -raw subscription_id)"
```

The root-level script defaults to `test_app_job` and `worker-container-job`; use
`--resource-group` and `--job-name` to override them. It uses Azure's default
credential chain, including Azure CLI login locally or managed identity in Azure.
The calling identity needs permission to start the job. A successful start does
not mean the execution has completed successfully.

The job's system-assigned identity authenticates to Azure and the Terraform state
account through Azure CLI managed-identity login. No client secret is needed in
the job configuration. After changing the image, rebuild and push it, apply the
root Terraform configuration, and start a new job execution.

### Download an execution log

Each job execution uploads its combined console output to the private `job-logs`
container in the state storage account as `<execution-name>.log`. The job fails
if the upload fails. Logs may be missing if the container is terminated abruptly
or cannot authenticate. Logs can contain sensitive Terraform output; restrict
access to the container. A lifecycle policy deletes base log blobs approximately
30 days after their last modification and their snapshots and versions according
to their age.

To download a log, replace the execution name below with the name returned when
starting the job. Your Azure CLI identity needs Storage Blob Data Reader access
to the log container:

```bash
EXECUTION_NAME="<execution-name>"
az storage blob download \
  --account-name "$(terraform -chdir=../terraform output -raw state_storage_account_name)" \
  --container-name "$(terraform -chdir=../terraform output -raw job_logs_container_name)" \
  --name "$EXECUTION_NAME.log" --file "$EXECUTION_NAME.log" --auth-mode login
```

The file is uploaded at the end of the run, so it isn't available for live
streaming. Local Docker runs don't upload logs unless the log environment
variables and an execution name are explicitly supplied.

## State and safety

The job automatically applies changes and may incur Azure charges. Its Terraform
state is stored in the `tfstate` container of the `roelsstateofmind` state account
using Entra authentication. Terraform uses blob leases to lock state during operations.
State can contain sensitive values; protect access to the state container and do not
delete it while the job's resources are managed. This configuration uses one fixed
state key (`container-job.tfstate`) for one deployment. Rerunning against the same
state account manages that deployment; changing names can replace resources.
For an independent deployment, configure a different state account or key in
`backend.tf` and rebuild the image. New role assignments may take time to propagate
before the first run succeeds.

The job is manually triggered; this project does not include an HTTP endpoint.
An external application can use the Azure SDK or API to start it.
