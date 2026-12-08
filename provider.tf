# Credentials come from Azure Key Vault at run time (TF_VAR_saviynt_*),
# never from this repository.
provider "saviynt" {
  server_url = var.saviynt_url
  username   = var.saviynt_username
  password   = var.saviynt_password
}
