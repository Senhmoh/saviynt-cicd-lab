variable "env_prefix" {
  description = "Prefix that makes object names unique per environment, e.g. LAB_DEV or LAB_PRD."
  type        = string
}

variable "saviynt_url" {
  description = "Saviynt tenant URL, e.g. https://mytenant.saviyntcloud.com. Read from a GitHub secret."
  type        = string
}

variable "saviynt_username" {
  description = "Saviynt API service account. Read from a GitHub secret."
  type        = string
}

variable "saviynt_password" {
  description = "Password of the Saviynt API service account. Read from a GitHub secret."
  type        = string
  sensitive   = true
}
