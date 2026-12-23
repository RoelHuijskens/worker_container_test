import unittest
from unittest.mock import patch

import start_job


class StartJobTests(unittest.TestCase):
    @patch("start_job.ContainerAppsAPIClient")
    @patch("start_job.DefaultAzureCredential")
    def test_starts_job_and_returns_execution_name(self, credential_type, client_type):
        credential = credential_type.return_value.__enter__.return_value
        client = client_type.return_value.__enter__.return_value
        client.jobs.begin_start.return_value.result.return_value.name = "job-execution"

        self.assertEqual(start_job.start_job("subscription", "group", "job"), "job-execution")

        client_type.assert_called_once_with(credential, "subscription")
        client.jobs.begin_start.assert_called_once_with("group", "job")

    @patch("start_job.ContainerAppsAPIClient")
    @patch("start_job.DefaultAzureCredential")
    def test_rejects_missing_execution_name(self, credential_type, client_type):
        client = client_type.return_value.__enter__.return_value
        client.jobs.begin_start.return_value.result.return_value.name = None

        with self.assertRaisesRegex(RuntimeError, "did not return an execution name"):
            start_job.start_job("subscription", "group", "job")


if __name__ == "__main__":
    unittest.main()
