mock_provider "azurerm" {}

variables {
  storage_account_name = "exampletfaccount123"
}

run "single_container" {
  command = plan

  variables {
    container_names = ["first"]
  }

  assert {
    condition     = length(azurerm_storage_container.job) == 1
    error_message = "One requested container should produce one resource."
  }
}

run "multiple_containers" {
  command = plan

  variables {
    container_names = ["first", "second", "third", "fourth"]
  }

  assert {
    condition     = length(azurerm_storage_container.job) == 4
    error_message = "All requested containers should produce resources."
  }
}

run "empty_containers" {
  command = plan

  variables {
    container_names = []
  }

  expect_failures = [var.container_names]
}

run "invalid_container_name" {
  command = plan

  variables {
    container_names = ["bad--name"]
  }

  expect_failures = [var.container_names]
}
