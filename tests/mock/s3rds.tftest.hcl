# Mock tests for modules/s3rds: plan only, every provider mocked — no AWS account, no pip build.
# Run from the repo root: make test

mock_provider "aws" {
  override_during = plan

  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }

  mock_data "aws_ssm_parameter" {
    defaults = { value = "the-value-kept-in-ssm" }
  }
}

mock_provider "external" {
  override_during = plan

  mock_data "external" {
    defaults = { result = { dir = "/mock/build" } }
  }
}

mock_provider "archive" {
  override_during = plan

  mock_data "archive_file" {
    defaults = { output_path = "/mock/server.zip", output_base64sha256 = "bW9jaw==" }
  }
}

variables {
  project_name = "test"
  http_auth    = { enabled = true, username = "admin", password = "fake-password-of-16+chars" }
}

# Defaults: a read/write and a read-only endpoint, bucket named <project>-db-<account>.
run "defaults" {
  command = plan

  module {
    source = "./modules/s3rds"
  }

  assert {
    condition     = length(module.endpoint) == 2
    error_message = "defaults should deploy the rw and ro endpoints"
  }

  assert {
    condition     = module.bucket.name == "test-db-123456789012"
    error_message = "bucket name should be <project_name>-db-<account id>"
  }
}

# db_ro = false: the read/write endpoint only, db_ro_url is null.
run "no_read_only_endpoint" {
  command = plan

  module {
    source = "./modules/s3rds"
  }

  variables {
    db_ro = false
  }

  assert {
    condition     = keys(module.endpoint) == ["rw"]
    error_message = "db_ro = false should deploy the rw endpoint only"
  }

  assert {
    condition     = output.db_ro_url == null
    error_message = "db_ro_url should be null with db_ro = false"
  }
}

# A password under 16 characters is refused at plan time.
run "short_password_rejected" {
  command = plan

  module {
    source = "./modules/s3rds"
  }

  variables {
    http_auth = { enabled = true, username = "admin", password = "short" }
  }

  expect_failures = [var.http_auth]
}

# s3_backup off (the default): no backup bucket, no copier, no schedule.
run "backup_off" {
  command = plan

  module {
    source = "./modules/s3rds"
  }

  assert {
    condition     = length(module.backup) == 0 && output.backup_bucket == null
    error_message = "s3_backup should be off by default"
  }
}

# s3_backup on: <bucket>-backup, the copier, a schedule at the chosen frequency.
run "backup_on" {
  command = plan

  module {
    source = "./modules/s3rds"
  }

  variables {
    s3_backup = { enabled = true, every = "6h", keep_days = 7 }
  }

  assert {
    condition     = output.backup_bucket == "test-db-123456789012-backup"
    error_message = "the backup bucket should be <bucket>-backup"
  }

  assert {
    condition     = module.backup[0].function_name == "test-db-backup-lambda"
    error_message = "the copier should be named after the project"
  }

  assert {
    condition     = module.backup[0].schedule_expression == "rate(6 hours)"
    error_message = "every = 6h should schedule rate(6 hours)"
  }
}

# A frequency that is not <n>h or <n>d is refused at plan time.
run "backup_every_rejected" {
  command = plan

  module {
    source = "./modules/s3rds"
  }

  variables {
    s3_backup = { enabled = true, every = "daily" }
  }

  expect_failures = [var.s3_backup]
}

# Checked less often than half of keep_days (7 → 3d): the newest snapshot could expire before the next one.
run "backup_every_too_long_rejected" {
  command = plan

  module {
    source = "./modules/s3rds"
  }

  variables {
    s3_backup = { enabled = true, every = "4d", keep_days = 7 }
  }

  expect_failures = [var.s3_backup]
}

# The password given as its value (the default above): used as it is, nothing is read from SSM.
run "password_as_a_value" {
  command = plan

  module {
    source = "./modules/s3rds"
  }

  assert {
    condition     = module.http_auth_password.parameter == null && nonsensitive(module.http_auth_password.value) == "fake-password-of-16+chars"
    error_message = "a password given as a value should be used unchanged"
  }
}

# The password given as ssm:/<parameter>: read from that parameter when Terraform runs.
run "password_from_ssm" {
  command = plan

  module {
    source = "./modules/s3rds"
  }

  variables {
    http_auth = { enabled = true, username = "admin", password = "ssm:/test/db/password" }
  }

  assert {
    condition     = module.http_auth_password.parameter == "/test/db/password"
    error_message = "ssm:/test/db/password should read the parameter /test/db/password"
  }

  assert {
    condition     = nonsensitive(module.http_auth_password.value) == "the-value-kept-in-ssm"
    error_message = "the value should be the parameter's"
  }
}
