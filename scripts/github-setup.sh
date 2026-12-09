#!/usr/bin/env bash
# GitHub setup for the lab. Order matters: the environments (with the approval gate
# on prod) are created BEFORE the dev and prod branches, because pushing a branch
# triggers the apply job.
#
# Run it LAST, after hcp-setup.sh and saviynt-secrets.sh: creating the branches
# starts the pipeline, which needs the secrets.
#
# Usage (from the repository root, after the first push to main):
#   GH_OWNER=my-org GH_REPO=saviynt-cicd-lab PROD_REVIEWER=my-github-login ./scripts/github-setup.sh

set -euo pipefail
: "${GH_OWNER:?Set GH_OWNER}"
: "${GH_REPO:?Set GH_REPO}"
: "${PROD_REVIEWER:?Set PROD_REVIEWER (GitHub login who approves prod deployments)}"
R="${GH_OWNER}/${GH_REPO}"

echo "==> Environments"
gh api -X PUT "repos/${R}/environments/dev" >/dev/null
REVIEWER_ID="$(gh api "users/${PROD_REVIEWER}" --jq .id)"
gh api -X PUT "repos/${R}/environments/prod" --input - >/dev/null <<JSON
{
  "reviewers": [{ "type": "User", "id": ${REVIEWER_ID} }],
  "deployment_branch_policy": { "protected_branches": false, "custom_branch_policies": true }
}
JSON
gh api -X POST "repos/${R}/environments/prod/deployment-branch-policies" \
  -f name=prod -f type=branch >/dev/null

echo "==> Branches dev and prod"
git push origin HEAD:refs/heads/dev
git push origin HEAD:refs/heads/prod
gh api -X PATCH "repos/${R}" -f default_branch=dev >/dev/null

echo "==> Branch protection: changes to dev and prod only through pull requests"
for b in dev prod; do
  gh api -X PUT "repos/${R}/branches/${b}/protection" --input - >/dev/null <<JSON
{
  "required_status_checks": { "strict": false, "contexts": ["plan"] },
  "enforce_admins": false,
  "required_pull_request_reviews": { "required_approving_review_count": 0 },
  "restrictions": null
}
JSON
done

echo "Done. Required reviewers and branch protection on private repositories need"
echo "GitHub Team or Enterprise; on a free personal plan, use a public repository or skip them."
