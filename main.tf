# Saviynt configuration managed as code.
#
# Each application onboarded in Saviynt lives in its own *.tf file at the root of
# this repository. Onboarding an application = adding one file in a pull request.
# Ready-made example: catalog/hr_portal.tf.example (used in the lab demo).
#
# WARNING: the Saviynt provider does not support destroy for security systems,
# endpoints, connections or entitlement types. Never delete a resource block:
# the plan would show "to destroy" and the apply would fail half-way.
# See README, section "Removing objects".

locals {
  # Prefix that keeps DEV and PRD objects apart on a single sandbox tenant.
  prefix = var.env_prefix
}
