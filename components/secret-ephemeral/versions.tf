terraform {
  required_version = ">= 1.10" # ephemeral: the secret never reaches the plan or the state
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
}
