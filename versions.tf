terraform {
  required_version = ">= 1.11"

  required_providers {
    saviynt = {
      source  = "saviynt/saviynt"
      version = "~> 0.3.11"
    }
  }

  # Remote state in HCP Terraform, one workspace per environment
  # (saviynt-dev, saviynt-prod). Plans and applies still run in GitHub Actions:
  # the workspaces use the "local" execution mode and only hold the state and the lock.
  # The organization and workspace come from TF_CLOUD_ORGANIZATION and TF_WORKSPACE.
  cloud {}
}
