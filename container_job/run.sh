#!/usr/bin/env bash
set -euo pipefail

if [[ ${JOB_LOG_CAPTURE_ACTIVE:-false} != true ]] &&
   [[ -n ${JOB_LOG_STORAGE_ACCOUNT:-} || -n ${JOB_LOG_CONTAINER:-} ]]; then
  : "${JOB_LOG_STORAGE_ACCOUNT:?JOB_LOG_STORAGE_ACCOUNT is required}"
  : "${JOB_LOG_CONTAINER:?JOB_LOG_CONTAINER is required}"
  : "${CONTAINER_APP_JOB_EXECUTION_NAME:?CONTAINER_APP_JOB_EXECUTION_NAME is required}"

  log_file=$(mktemp)
  trap 'rm -f -- "$log_file"' EXIT

  set +e
  JOB_LOG_CAPTURE_ACTIVE=true bash "$0" 2>&1 | tee "$log_file"
  statuses=("${PIPESTATUS[@]}")
  set -e

  if ! az storage blob upload \
    --account-name "$JOB_LOG_STORAGE_ACCOUNT" \
    --container-name "$JOB_LOG_CONTAINER" \
    --name "${CONTAINER_APP_JOB_EXECUTION_NAME}.log" \
    --file "$log_file" \
    --auth-mode login \
    --overwrite false \
    --output none; then
    echo "Failed to upload execution log to Blob Storage." >&2
    exit 1
  fi

  if (( statuses[1] != 0 )); then
    echo "Failed to capture complete execution log." >&2
    exit 1
  fi
  exit "${statuses[0]}"
fi

if [[ ${USE_AZURE_CLI_MANAGED_IDENTITY:-false} == true ]]; then
  : "${ARM_SUBSCRIPTION_ID:?ARM_SUBSCRIPTION_ID is required}"
  az login --identity --output none
  az account set --subscription "$ARM_SUBSCRIPTION_ID"
fi

if [[ -n ${JOB_TFVARS_FILE:-} ]]; then
  if [[ ! -f $JOB_TFVARS_FILE || ! -r $JOB_TFVARS_FILE ]]; then
    echo "Terraform input file is missing or unreadable: $JOB_TFVARS_FILE" >&2
    exit 1
  fi
  unset TF_VAR_container_names
else
  TF_VAR_container_names=$(python3 generate_names.py)
  export TF_VAR_container_names
fi

terraform init -input=false
if [[ -n ${JOB_TFVARS_FILE:-} ]]; then
  exec terraform apply -input=false -auto-approve -var-file="$JOB_TFVARS_FILE"
fi
exec terraform apply -input=false -auto-approve
