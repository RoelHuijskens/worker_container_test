# Terraform storage worker on Azure Container Apps

This project runs a manually triggered Azure Container Apps Job that uses
Terraform to manage an Azure Storage account and its private blob containers.
The job reads its desired container names from a shared Azure Files mount and
uploads its execution log to Blob Storage.

## Project layout

- [`terraform/`](terraform/README.md) provisions the supporting Azure resources,
  identities, access assignments, and Container Apps Job.
- [`container_job/`](container_job/README.md) contains the Docker image, worker
  Terraform configuration, input handling, and tests.
- [`start_job.py`](start_job.py) starts an execution using the Azure SDK. It can
  be called by another application; there is no HTTP API server in this project.

## How it works

1. The root Terraform configuration provisions an Azure Container Registry,
   Container Apps environment and job, Log Analytics workspace, and a storage
   account for the worker's Terraform state and execution logs.
2. An existing Container Apps environment storage named `roelmount` points to
   an Azure Files share. The job mounts it at `/inputs`; configure the mapping
   as read-only.
3. An operator or application starts the job. The worker signs in with its
   system-assigned managed identity, reads `/inputs/inputs.auto.tfvars`, and
   automatically applies its Terraform configuration.
4. The worker manages one Standard LRS storage account and the private blob
   containers named in the input file. It stores state in the `tfstate` blob
   container and uploads the execution's combined output to `job-logs`.

The root Terraform state is local by default and is separate from the worker's
remote state. The Azure Files share and its environment storage mapping must be
created separately; the root configuration only references `roelmount`.

## Getting started

1. Review the names, regions, prerequisites, and bootstrap dependencies in the
   [infrastructure guide](terraform/README.md).
2. Build and push the worker image, configure the Azure Files mount and input
   file, and apply the root configuration as described in the guides.
3. Start an execution with Azure CLI or [`start_job.py`](start_job.py). See the
   [worker guide](container_job/README.md) for commands and log retrieval.

All executions share one input file and one Terraform state key. Concurrent
executions contend for the state lock. **Removing or renaming a managed blob
container in the input can delete it and its contents** during the automatic
apply. Protect both state and logs because they may contain sensitive data.
Azure resources incur charges.
