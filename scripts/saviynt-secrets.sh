#!/usr/bin/env bash
# Stores the Saviynt API credentials as encrypted GitHub repository secrets:
#   SAVIYNT_URL_DEV, SAVIYNT_USERNAME_DEV, SAVIYNT_PASSWORD_DEV
#   SAVIYNT_URL_PROD, SAVIYNT_USERNAME_PROD, SAVIYNT_PASSWORD_PROD
# Values are read from the keyboard (the password is not displayed) and sent
# straight to GitHub. They never touch a file or the shell history.
#
# Usage:
#   GH_OWNER=my-github-login GH_REPO=saviynt-cicd-lab ./scripts/saviynt-secrets.sh
# Rerun it any time the tenant, the account or the password changes.

set -euo pipefail
: "${GH_OWNER:?Set GH_OWNER}"
: "${GH_REPO:?Set GH_REPO}"
R="${GH_OWNER}/${GH_REPO}"

ask() { # env
  read -rp  "[$1] Saviynt tenant URL (e.g. https://mytenant.saviyntcloud.com): " url
  read -rp  "[$1] Saviynt API username: " user
  read -rsp "[$1] Saviynt API password: " pass; echo
  url="${url%/}"
  [[ "$url" == https://* && -n "$user" && -n "$pass" ]] || { echo "Missing value or URL not starting with https://"; exit 1; }
}

store() { # ENV_SUFFIX
  printf '%s' "$url"  | gh secret set "SAVIYNT_URL_$1"      -R "$R"
  printf '%s' "$user" | gh secret set "SAVIYNT_USERNAME_$1" -R "$R"
  printf '%s' "$pass" | gh secret set "SAVIYNT_PASSWORD_$1" -R "$R"
}

ask dev
store DEV
read -rp "Use the same tenant and account for prod? (Y/n) " same
if [[ "${same:-Y}" =~ ^[Nn] ]]; then
  ask prod
fi
store PROD
unset pass

echo "Done. Secrets stored in ${R}. Next: ./scripts/github-setup.sh"
