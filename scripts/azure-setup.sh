#!/usr/bin/env bash
# One-time Azure setup for the Saviynt CI/CD lab.
# Creates: resource group, storage account for Terraform state, Key Vault with the
# Saviynt credentials, an app registration trusted by GitHub through OIDC
# (no client secret), and the role assignments the pipeline needs.
#
# Prerequisites: az CLI logged in (az login) with Owner or User Access Administrator
# on the subscription, gh CLI logged in (gh auth login), and the GitHub repo created.
#
# Usage:
#   GH_OWNER=my-org GH_REPO=saviynt-cicd-lab ./scripts/azure-setup.sh

set -euo pipefail

: "${GH_OWNER:?Set GH_OWNER (GitHub user or organisation)}"
: "${GH_REPO:?Set GH_REPO (GitHub repository name)}"
LOCATION="${LOCATION:-westeurope}"
RG="${RG:-rg-saviynt-cicd-lab}"
SUFFIX="${SUFFIX:-$(od -An -N3 -tx1 /dev/urandom | tr -d ' \n')}"
SA="${SA:-stsavlab${SUFFIX}}"          # 3-24 lowercase letters and digits, globally unique
KV="${KV:-kv-savlab-${SUFFIX}}"        # 3-24 characters, globally unique
APP_NAME="${APP_NAME:-gh-${GH_REPO}-pipeline}"
ENVS=(dev prod)

echo "==> Subscription: $(az account show --query name -o tsv)"
SUB_ID="$(az account show --query id -o tsv)"
TENANT_ID="$(az account show --query tenantId -o tsv)"

echo "==> Resource group ${RG}"
az group create -n "$RG" -l "$LOCATION" -o none

echo "==> Storage account ${SA} for Terraform state"
az storage account create -n "$SA" -g "$RG" -l "$LOCATION" \
  --sku Standard_LRS --kind StorageV2 --min-tls-version TLS1_2 \
  --allow-blob-public-access false -o none
SA_ID="$(az storage account show -n "$SA" -g "$RG" --query id -o tsv)"

echo "==> Key Vault ${KV} (RBAC permission model)"
az keyvault create -n "$KV" -g "$RG" -l "$LOCATION" --enable-rbac-authorization true -o none
KV_ID="$(az keyvault show -n "$KV" --query id -o tsv)"

echo "==> Granting you the rights to create the state container and the secrets"
ME="$(az ad signed-in-user show --query id -o tsv)"
az role assignment create --assignee-object-id "$ME" --assignee-principal-type User \
  --role "Storage Blob Data Contributor" --scope "$SA_ID" -o none
az role assignment create --assignee-object-id "$ME" --assignee-principal-type User \
  --role "Key Vault Secrets Officer" --scope "$KV_ID" -o none
echo "    Waiting 60 s for the role assignments to propagate..."
sleep 60

az storage container create --name tfstate --account-name "$SA" --auth-mode login -o none

echo "==> Saviynt credentials (stored in Key Vault, never in GitHub)"
read -rp "Saviynt tenant URL (e.g. https://mytenant.saviyntcloud.com): " SAV_URL
read -rp "Saviynt API service account username: " SAV_USER
read -rsp "Saviynt API service account password: " SAV_PASS; echo
for env in "${ENVS[@]}"; do
  # In this lab both environments point to the same sandbox tenant.
  # On a real project each environment has its own tenant and account.
  az keyvault secret set --vault-name "$KV" -n "saviynt-url-${env}"      --value "$SAV_URL"  -o none
  az keyvault secret set --vault-name "$KV" -n "saviynt-username-${env}" --value "$SAV_USER" -o none
  az keyvault secret set --vault-name "$KV" -n "saviynt-password-${env}" --value "$SAV_PASS" -o none
done
unset SAV_PASS

echo "==> App registration ${APP_NAME} for the pipeline"
APP_ID="$(az ad app create --display-name "$APP_NAME" --query appId -o tsv)"
az ad sp create --id "$APP_ID" -o none 2>/dev/null || true
SP_OID="$(az ad sp show --id "$APP_ID" --query id -o tsv)"

# GitHub repositories created after 15 July 2026 use an "immutable" OIDC subject:
#   repo:OWNER@OWNER_ID/REPO@REPO_ID:...
# Older repositories use repo:OWNER/REPO:... (set OIDC_SUBJECT_PREFIX to override).
if [[ -z "${OIDC_SUBJECT_PREFIX:-}" ]]; then
  OIDC_SUBJECT_PREFIX="$(gh api "repos/${GH_OWNER}/${GH_REPO}" \
    --jq '"repo:\(.owner.login)@\(.owner.id)/\(.name)@\(.id)"')"
fi
echo "    OIDC subject prefix: ${OIDC_SUBJECT_PREFIX}"

add_fic() { # name subject
  az ad app federated-credential create --id "$APP_ID" --parameters "{
    \"name\": \"$1\",
    \"issuer\": \"https://token.actions.githubusercontent.com\",
    \"subject\": \"$2\",
    \"audiences\": [\"api://AzureADTokenExchange\"]
  }" -o none
}
add_fic "pull-requests"  "${OIDC_SUBJECT_PREFIX}:pull_request"          # plan job
add_fic "env-dev"        "${OIDC_SUBJECT_PREFIX}:environment:dev"       # apply job, dev
add_fic "env-prod"       "${OIDC_SUBJECT_PREFIX}:environment:prod"      # apply job, prod
add_fic "branch-dev"     "${OIDC_SUBJECT_PREFIX}:ref:refs/heads/dev"    # drift job (default branch)

echo "==> Least-privilege roles for the pipeline identity"
az role assignment create --assignee-object-id "$SP_OID" --assignee-principal-type ServicePrincipal \
  --role "Storage Blob Data Contributor" --scope "$SA_ID" -o none
az role assignment create --assignee-object-id "$SP_OID" --assignee-principal-type ServicePrincipal \
  --role "Key Vault Secrets User" --scope "$KV_ID" -o none
# azure/login checks the subscription: give the pipeline read access to the lab resource group only.
az role assignment create --assignee-object-id "$SP_OID" --assignee-principal-type ServicePrincipal \
  --role "Reader" --scope "$(az group show -n "$RG" --query id -o tsv)" -o none

echo "==> GitHub repository variables (identifiers, not secrets)"
gh variable set AZURE_CLIENT_ID          -R "${GH_OWNER}/${GH_REPO}" -b "$APP_ID"
gh variable set AZURE_TENANT_ID          -R "${GH_OWNER}/${GH_REPO}" -b "$TENANT_ID"
gh variable set AZURE_SUBSCRIPTION_ID    -R "${GH_OWNER}/${GH_REPO}" -b "$SUB_ID"
gh variable set KEY_VAULT_NAME           -R "${GH_OWNER}/${GH_REPO}" -b "$KV"
gh variable set TFSTATE_RESOURCE_GROUP   -R "${GH_OWNER}/${GH_REPO}" -b "$RG"
gh variable set TFSTATE_STORAGE_ACCOUNT  -R "${GH_OWNER}/${GH_REPO}" -b "$SA"

cat <<SUMMARY

Done.
  Resource group      ${RG}
  State storage       ${SA}/tfstate
  Key Vault           ${KV}
  Pipeline app ID     ${APP_ID}
  OIDC subject prefix ${OIDC_SUBJECT_PREFIX}

Next: run ./scripts/github-setup.sh (branches, environments, protection).
SUMMARY
