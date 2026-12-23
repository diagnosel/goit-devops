mock_provider "aws" {}

run "bootstrap_uses_final_bucket_and_account_guard" {
  command = apply
  variables {
    aws_account_id      = "123456789012"
    state_bucket_suffix = "testonly01"
  }
  assert {
    condition = (
      output.state_bucket_url == "s3://diagnosel-final-project-state-123456789012-testonly01" &&
      output.lock_table_name == "final-project-locks" &&
      strcontains(output.backend_config, jsonencode("diagnosel-final-project-state-123456789012-testonly01")) &&
      strcontains(output.backend_config, jsonencode(["123456789012"]))
    )
    error_message = "Use the final-project bucket, lock table and expected account for both remote states."
  }
}
