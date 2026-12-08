# Lab application: a disconnected "HR Portal" onboarded in Saviynt as code.
# Copy this file to the repository root as hr_portal.tf in a pull request.

locals {
  hr_portal = "${local.prefix}_HR_PORTAL"
}

resource "saviynt_security_system_resource" "hr_portal" {
  systemname   = local.hr_portal
  display_name = "${local.hr_portal} (Terraform lab)"
  hostname     = "EntitlementsOnly"
}

resource "saviynt_endpoint_resource" "hr_portal" {
  endpoint_name   = local.hr_portal
  display_name    = "${local.hr_portal} (Terraform lab)"
  security_system = saviynt_security_system_resource.hr_portal.systemname
  description     = "Managed by Terraform. Do not edit in the Saviynt UI."
}

resource "saviynt_entitlement_type_resource" "hr_role" {
  entitlement_name        = "HRRole"
  endpoint_name           = saviynt_endpoint_resource.hr_portal.endpoint_name
  display_name            = "HR Role"
  entitlement_description = "Business roles of the HR Portal."
}

# DEMO CHANGE: uncomment in a second pull request to show a change flowing
# from DEV to PRD.
#
# resource "saviynt_entitlement_type_resource" "hr_group" {
#   entitlement_name        = "HRGroup"
#   endpoint_name           = saviynt_endpoint_resource.hr_portal.endpoint_name
#   display_name            = "HR Group"
#   entitlement_description = "Groups of the HR Portal."
# }

output "hr_portal_endpoint" {
  value = saviynt_endpoint_resource.hr_portal.endpoint_name
}
