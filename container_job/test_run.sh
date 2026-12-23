#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
test_dir=$(mktemp -d)
trap 'rm -f "$test_dir/terraform" "$test_dir/az" "$test_dir/log" "$test_dir/uploaded" "$test_dir/inputs.auto.tfvars"; rmdir "$test_dir"' EXIT
log="$test_dir/log"
export log test_dir PATH="$test_dir:$PATH"

python3() {
  if [[ ${PYTHON_FAILURE:-0} == 1 ]]; then
    return 1
  fi
  printf '["test-1", "test-2", "test-3"]\n'
}
cat > "$test_dir/terraform" <<'EOF'
#!/usr/bin/env bash
  printf '%s|%s\n' "$*" "${TF_VAR_container_names:-<unset>}" >> "$log"
  printf 'terraform %s output\n' "$1"
  if [[ ${INIT_FAILURE:-0} == 1 && $1 == init ]]; then
    echo "terraform init failed" >&2
    exit 1
  fi
EOF
chmod +x "$test_dir/terraform"
cat > "$test_dir/az" <<'EOF'
#!/usr/bin/env bash
printf 'az %s\n' "$*" >> "$log"
if [[ ${AZ_FAILURE:-} == "$1" ]]; then
  exit 1
fi
if [[ $1 == storage && $2 == blob && $3 == upload ]]; then
  while [[ $# -gt 0 ]]; do
    if [[ $1 == --file ]]; then
      cp "$2" "$test_dir/uploaded"
      break
    fi
    shift
  done
fi
EOF
chmod +x "$test_dir/az"
export -f python3
bash "$script_dir/run.sh"
grep -Fx 'init -input=false|["test-1", "test-2", "test-3"]' "$log"
grep -Fx 'apply -input=false -auto-approve|["test-1", "test-2", "test-3"]' "$log"

: > "$log"
if PYTHON_FAILURE=1 bash "$script_dir/run.sh"; then
  echo "Python failure was ignored" >&2
  exit 1
fi
if [[ -s "$log" ]]; then
  echo "Terraform ran after an earlier failure" >&2
  exit 1
fi

if INIT_FAILURE=1 bash "$script_dir/run.sh"; then
  echo "Terraform init failure was ignored" >&2
  exit 1
fi
if grep -q '^apply ' "$log"; then
  echo "Terraform apply ran after init failed" >&2
  exit 1
fi

: > "$log"
USE_AZURE_CLI_MANAGED_IDENTITY=true ARM_SUBSCRIPTION_ID=test-subscription bash "$script_dir/run.sh"
grep -Fx 'az login --identity --output none' "$log"
grep -Fx 'az account set --subscription test-subscription' "$log"
grep -Fx 'apply -input=false -auto-approve|["test-1", "test-2", "test-3"]' "$log"

: > "$log"
if USE_AZURE_CLI_MANAGED_IDENTITY=true ARM_SUBSCRIPTION_ID=test-subscription AZ_FAILURE=login bash "$script_dir/run.sh"; then
  echo "Managed identity login failure was ignored" >&2
  exit 1
fi
if grep -qE '^(init|apply) ' "$log"; then
  echo "Terraform ran after managed identity login failed" >&2
  exit 1
fi

: > "$log"
if USE_AZURE_CLI_MANAGED_IDENTITY=true ARM_SUBSCRIPTION_ID=test-subscription AZ_FAILURE=account bash "$script_dir/run.sh"; then
  echo "Subscription selection failure was ignored" >&2
  exit 1
fi
if grep -qE '^(init|apply) ' "$log"; then
  echo "Terraform ran after subscription selection failed" >&2
  exit 1
fi

: > "$log"
JOB_LOG_STORAGE_ACCOUNT=testaccount JOB_LOG_CONTAINER=job-logs \
  CONTAINER_APP_JOB_EXECUTION_NAME=test-execution \
  USE_AZURE_CLI_MANAGED_IDENTITY=true ARM_SUBSCRIPTION_ID=test-subscription \
  bash "$script_dir/run.sh"
grep -Fx 'terraform init output' "$test_dir/uploaded"
grep -Fx 'terraform apply output' "$test_dir/uploaded"
grep -F -- '--name test-execution.log' "$log"
grep -F -- '--auth-mode login --overwrite false' "$log"

: > "$log"
if JOB_LOG_STORAGE_ACCOUNT=testaccount JOB_LOG_CONTAINER=job-logs \
  CONTAINER_APP_JOB_EXECUTION_NAME=failed-execution INIT_FAILURE=1 \
  USE_AZURE_CLI_MANAGED_IDENTITY=true ARM_SUBSCRIPTION_ID=test-subscription \
  bash "$script_dir/run.sh"; then
  echo "Terraform failure was ignored while capturing logs" >&2
  exit 1
fi
grep -Fx 'terraform init failed' "$test_dir/uploaded"
if grep -q '^apply ' "$log"; then
  echo "Terraform apply ran after init failed while capturing logs" >&2
  exit 1
fi

: > "$log"
if JOB_LOG_STORAGE_ACCOUNT=testaccount JOB_LOG_CONTAINER=job-logs \
  CONTAINER_APP_JOB_EXECUTION_NAME=test-execution AZ_FAILURE=storage \
  USE_AZURE_CLI_MANAGED_IDENTITY=true ARM_SUBSCRIPTION_ID=test-subscription \
  bash "$script_dir/run.sh"; then
  echo "Log upload failure was ignored" >&2
  exit 1
fi

: > "$log"
printf 'container_names = ["one", "two"]\n' > "$test_dir/inputs.auto.tfvars"
JOB_TFVARS_FILE="$test_dir/inputs.auto.tfvars" PYTHON_FAILURE=1 \
  TF_VAR_container_names='["stale"]' bash "$script_dir/run.sh"
grep -Fx "init -input=false|<unset>" "$log"
grep -Fx "apply -input=false -auto-approve -var-file=$test_dir/inputs.auto.tfvars|<unset>" "$log"

: > "$log"
if JOB_TFVARS_FILE="$test_dir/missing.auto.tfvars" bash "$script_dir/run.sh"; then
  echo "Missing Terraform input file was ignored" >&2
  exit 1
fi
if grep -qE '^(init|apply) ' "$log"; then
  echo "Terraform ran without the required input file" >&2
  exit 1
fi
