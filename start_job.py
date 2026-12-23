import argparse
import sys

from azure.core.exceptions import AzureError
from azure.identity import DefaultAzureCredential
from azure.mgmt.appcontainers import ContainerAppsAPIClient


def start_job(subscription_id: str, resource_group: str, job_name: str) -> str:
    with DefaultAzureCredential() as credential:
        with ContainerAppsAPIClient(credential, subscription_id) as client:
            execution = client.jobs.begin_start(resource_group, job_name).result()

    if not execution.name:
        raise RuntimeError("Azure did not return an execution name.")
    return execution.name


def main() -> int:
    parser = argparse.ArgumentParser(description="Start an Azure Container Apps Job.")
    parser.add_argument("--subscription-id", required=True)
    parser.add_argument("--resource-group", default="test_app_job")
    parser.add_argument("--job-name", default="worker-container-job")
    args = parser.parse_args()

    try:
        execution_name = start_job(args.subscription_id, args.resource_group, args.job_name)
    except (AzureError, RuntimeError) as error:
        print(f"Failed to start job: {error}", file=sys.stderr)
        return 1

    print(execution_name)
    return 0


if __name__ == "__main__":
    sys.exit(main())
