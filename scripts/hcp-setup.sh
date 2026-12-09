#!/usr/bin/env bash
# One-time HCP Terraform setup for the Saviynt CI/CD lab.
# Creates (or updates) the workspaces saviynt-dev and saviynt-prod in "local"
# execution mode: HCP Terraform only stores the Terraform state and the lock,
# plans and applies run in GitHub Actions.
# Then stores the HCP Terraform token and organization name in the GitHub repository.
#
# Prerequisites: a free HCP Terraform account and organization (app.terraform.io),
# a user API token (User settings > Tokens), and gh CLI logged in (gh auth login).
#
# Usage:
#   HCP_ORG=my-org GH_OWNER=my-github-login GH_REPO=saviynt-cicd-lab ./scripts/hcp-setup.sh

set -euo pipefail
: "${HCP_ORG:?Set HCP_ORG (HCP Terraform organization name)}"
: "${GH_OWNER:?Set GH_OWNER (GitHub user or organisation)}"
: "${GH_REPO:?Set GH_REPO (GitHub repository name)}"
API="https://app.terraform.io/api/v2"
R="${GH_OWNER}/${GH_REPO}"

read -rsp "HCP Terraform API token: " HCP_TOKEN; echo
[[ -n "$HCP_TOKEN" ]] || { echo "No token entered."; exit 1; }

hcp() { # method url [json-body]; prints HTTP code, body in /tmp/hcp.json
  local args=(-s -o /tmp/hcp.json -w '%{http_code}' -X "$1"
    -H @- -H 'Content-Type: application/vnd.api+json' "$2")
  [[ $# -ge 3 ]] && args+=(--data "$3")
  # The token goes through stdin, so it never appears in the process list.
  printf 'Authorization: Bearer %s\n' "$HCP_TOKEN" | curl "${args[@]}"
}

echo "==> Checking organization ${HCP_ORG}"
code="$(hcp GET "${API}/organizations/${HCP_ORG}")"
[[ "$code" == 200 ]] || { echo "Cannot read organization ${HCP_ORG} (HTTP ${code}). Check the name and the token."; cat /tmp/hcp.json; exit 1; }

for ws in saviynt-dev saviynt-prod; do
  body="{\"data\":{\"type\":\"workspaces\",\"attributes\":{\"name\":\"${ws}\",\"execution-mode\":\"local\",\"setting-overwrites\":{\"execution-mode\":true},\"description\":\"Saviynt CI/CD lab: state only, runs in GitHub Actions\"}}}"
  code="$(hcp GET "${API}/organizations/${HCP_ORG}/workspaces/${ws}")"
  if [[ "$code" == 200 ]]; then
    code="$(hcp PATCH "${API}/organizations/${HCP_ORG}/workspaces/${ws}" "$body")"
    action="updated"
  else
    code="$(hcp POST "${API}/organizations/${HCP_ORG}/workspaces" "$body")"
    action="created"
  fi
  if [[ "$code" == 200 || "$code" == 201 ]]; then
    echo "==> Workspace ${ws} ${action} (execution mode: local)"
  else
    echo "Failed on workspace ${ws} (HTTP ${code}):"; cat /tmp/hcp.json; echo; exit 1
  fi
done
rm -f /tmp/hcp.json

echo "==> GitHub: secret TF_API_TOKEN and variable TF_CLOUD_ORGANIZATION"
printf '%s' "$HCP_TOKEN" | gh secret set TF_API_TOKEN -R "$R"
gh variable set TF_CLOUD_ORGANIZATION -R "$R" -b "$HCP_ORG"
unset HCP_TOKEN

echo "Done. Next: ./scripts/saviynt-secrets.sh"
