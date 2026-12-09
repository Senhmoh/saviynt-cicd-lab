# Saviynt CI/CD lab

An end-to-end lab that manages Saviynt configuration as code. A change goes from a pull request in GitHub, through a GitHub Actions pipeline, to a Saviynt tenant, with reviews, a production approval, encrypted secrets and a daily drift check.

The lab onboards a small disconnected application, **HR Portal**, first in DEV, then in PRD, and shows a change, a production approval and drift detection.

```mermaid
flowchart LR
    E[Engineer] -->|pull request| GH[GitHub repository<br/>branches dev / prod]
    GH --> GA[GitHub Actions]
    S[GitHub secrets<br/>Saviynt credentials] --> GA
    GA -->|state + lock| HCP[HCP Terraform<br/>workspaces saviynt-dev / saviynt-prod]
    GA -->|terraform plan / apply| TF[Terraform +<br/>Saviynt provider]
    TF -->|REST API| SAV[Saviynt sandbox tenant<br/>LAB_DEV_* / LAB_PRD_*]
    R[Approver] -->|approve prod| GA
```

**What happens on each event**

| Event | Job | Result |
|---|---|---|
| Pull request into `dev` or `prod` | `plan` | Shows exactly what would change in Saviynt. Nothing is applied. |
| Merge into `dev` | `apply` | Applies the change to DEV. |
| Merge into `prod` | `apply` | Waits for a named approver in the GitHub environment `prod`, then applies to PRD. |
| Weekdays 05:00 UTC, or manual run | `drift` | Compares each environment with its branch and fails if someone changed Saviynt by hand. |

**Where things live**

| What | Where | Why |
|---|---|---|
| Saviynt configuration | Terraform files in this repository | Versioned, reviewed, identical across environments |
| Saviynt URL, username, password | GitHub repository secrets | Encrypted, never in the code or the logs |
| Terraform state (what Terraform created) and lock | HCP Terraform, free tier, one workspace per environment | Shared memory between runs, no two runs at the same time |
| Plans and applies | GitHub Actions runners | The workspaces use the "local" execution mode |

Single sandbox tenant: DEV and PRD objects live side by side on the same tenant, separated by a prefix (`LAB_DEV_` and `LAB_PRD_`). On a real project, each environment is its own tenant with its own API account, and the secrets would typically sit in a vault (Azure Key Vault, HashiCorp Vault) reached through OIDC.

---

## Repository layout

```
.
├── versions.tf                  Terraform and provider versions, HCP Terraform state
├── provider.tf                  Saviynt provider (credentials from GitHub secrets)
├── variables.tf
├── main.tf                      shared locals; one *.tf file per onboarded application
├── envs/
│   ├── dev.tfvars               env_prefix = "LAB_DEV"
│   └── prod.tfvars              env_prefix = "LAB_PRD"
├── catalog/
│   └── hr_portal.tf.example     the application used in the demo
├── .github/
│   ├── workflows/saviynt.yml    plan / apply / drift
│   └── actions/prepare/         checks, Terraform install, terraform init
└── scripts/
    ├── hcp-setup.sh             HCP Terraform workspaces + GitHub token secret
    ├── saviynt-secrets.sh       Saviynt credentials as GitHub secrets
    └── github-setup.sh          branches, environments, protection
```

---

## Prerequisites

| Area | What you need |
|---|---|
| Saviynt | A **sandbox** tenant on EIC 25.A, 25.B or 25.C, and an admin account to create an API service account |
| GitHub | An organisation or personal account. Required reviewers and branch protection on a **private** repository need GitHub Team or Enterprise |
| HCP Terraform | A free account and organisation on app.terraform.io |
| A terminal | Azure Cloud Shell (Bash) works with no installation: it already has `git`, `gh` and `terraform`. Any Linux or macOS shell with `git`, `gh` and `curl` also works |

Use a sandbox only. Never point this lab at a client tenant.

---

## Step 1. Saviynt: API service account

1. Create a user for the pipeline, for example `svc_terraform_lab`, with a long password made of letters, digits, `-` and `_`.
2. Give it a SAV role that grants API access. On a sandbox, `ROLE_ADMIN` is the simplest. On a client tenant, use a dedicated least-privilege SAV role.
3. Go to **Settings > API** and make sure **Restrict API access based on SAV Role** is **disabled**. Otherwise endpoint creation fails with `412 Precondition Failed`.
4. If the tenant only accepts API calls from allowed IP addresses, GitHub-hosted runners will be blocked. Lift the restriction on the sandbox, or use a self-hosted runner with a fixed IP.

## Step 2. GitHub: create the repository

```bash
git init -b main && git add . && git commit -m "Saviynt CI/CD lab"
gh repo create <owner>/saviynt-cicd-lab --private --source . --push
```

## Step 3. HCP Terraform: workspaces and token

1. Sign up at app.terraform.io and create an organisation.
2. Create a user API token: **User settings > Tokens > Create an API token**.
3. Run:

   ```bash
   HCP_ORG=<hcp-org> GH_OWNER=<owner> GH_REPO=saviynt-cicd-lab ./scripts/hcp-setup.sh
   ```

   The script creates the workspaces `saviynt-dev` and `saviynt-prod` in local execution mode, stores the token as the GitHub secret `TF_API_TOKEN` and the organisation as the variable `TF_CLOUD_ORGANIZATION`.

## Step 4. Saviynt credentials as GitHub secrets

```bash
GH_OWNER=<owner> GH_REPO=saviynt-cicd-lab ./scripts/saviynt-secrets.sh
```

It asks for the tenant URL, username and password (hidden) and stores them as `SAVIYNT_URL_DEV`, `SAVIYNT_USERNAME_DEV`, `SAVIYNT_PASSWORD_DEV` and the same for `PROD`. Rerun it whenever the tenant, the account or the password changes.

## Step 5. GitHub: environments, branches, protection

```bash
GH_OWNER=<owner> GH_REPO=saviynt-cicd-lab PROD_REVIEWER=<your-github-login> ./scripts/github-setup.sh
```

It creates the environments `dev` and `prod` (you as required reviewer on `prod`), then the branches `dev` and `prod` (with `dev` as default branch), and protects both branches.

Creating the branches triggers a first `apply` on each. Both must end with **No changes**: that proves the secrets, HCP Terraform and the Saviynt login work. The `prod` run waits for your approval first.

---

## Step 6. The end-to-end demo

### Demo 1. Onboard HR Portal in DEV

```bash
git fetch origin && git switch dev && git pull
git switch -c feature/hr-portal
cp catalog/hr_portal.tf.example hr_portal.tf
git add hr_portal.tf && git commit -m "Onboard HR Portal"
git push -u origin feature/hr-portal
gh pr create --base dev --title "Onboard HR Portal" --body "Lab demo"
```

The `plan` run summary shows **Plan: 3 to add**. Merge: the `apply` job creates `LAB_DEV_HR_PORTAL` in Saviynt.

### Demo 2. Promote to PRD with an approval

```bash
gh pr create --base prod --head dev --title "Promote HR Portal to PRD" --body "Lab demo"
```

The plan shows the same 3 objects named `LAB_PRD_HR_PORTAL`. Merge, approve the waiting deployment, and the objects appear in Saviynt.

### Demo 3. A change flows through

In a new branch from `dev`, uncomment the `hr_group` block in `hr_portal.tf`, open a pull request into `dev` (**Plan: 1 to add**), merge, then promote to `prod`.

### Demo 4. Drift detection

Change the description of the endpoint `LAB_DEV_HR_PORTAL` in Saviynt, then run **Actions > Saviynt configuration > Run workflow** on `dev`. The `drift (dev)` job fails with **Drift detected** and shows the change.

### Talking points

| What they see | Why it matters |
|---|---|
| The plan in the pull request | Reviewers approve an exact list of changes |
| No password in the code or the logs | Credentials are encrypted GitHub secrets |
| The same file deployed to DEV then PRD | Environments stay identical |
| The approval on `prod` | Nothing reaches production without a named approver |
| The drift alert | Manual changes in Saviynt are caught the next morning |
| Git history, Actions logs, HCP state versions | Who changed what, when, and who approved it |

---

## Removing objects

The Saviynt provider does **not** support destroy for security systems, endpoints, connections, entitlement types and other core objects. If you delete a resource block, the plan shows "to destroy" and the apply fails half-way. To stop managing an object without deleting it, replace its block with:

```hcl
removed {
  from = saviynt_entitlement_type_resource.hr_group

  lifecycle {
    destroy = false
  }
}
```

---

## Cleaning up

1. Saviynt: delete `LAB_DEV_HR_PORTAL` and `LAB_PRD_HR_PORTAL` by hand (entitlement types, then endpoints, then security systems) and disable the API account.
2. HCP Terraform: delete the workspaces `saviynt-dev` and `saviynt-prod`, and revoke the API token.
3. GitHub: `gh repo delete <owner>/saviynt-cicd-lab`.

---

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `... is empty. Check the repository secrets and variables.` | A secret or variable is missing. Rerun `hcp-setup.sh` or `saviynt-secrets.sh`. |
| `Invalid workspace selection` / `failed to find workspace` | The workspace does not exist in HCP Terraform, or `TF_CLOUD_ORGANIZATION` is wrong. Rerun `hcp-setup.sh`. |
| `401 Unauthorized` from app.terraform.io | The HCP token is invalid or expired. Create a new one and rerun `hcp-setup.sh`. |
| Plan runs remotely in HCP Terraform and fails on missing variables | The workspace is not in local execution mode. Rerun `hcp-setup.sh`. |
| `412 Precondition Failed` | **Restrict API access based on SAV Role** is enabled in Saviynt. Disable it. |
| `401` from Saviynt | Wrong URL, username or password. Rerun `saviynt-secrets.sh`. |
| `Delete not Supported` during apply | A resource block was removed. Restore it, or use a `removed` block. |
| The `prod` job never waits for approval | Required reviewers are not available on your plan for private repositories. |

---

## Versions used

- Terraform 1.17.3 in the pipeline (the provider needs 1.11 or later)
- Saviynt provider `saviynt/saviynt` `~> 0.3.11`
- `hashicorp/setup-terraform@v4`, `actions/checkout@v7`
- HCP Terraform free tier (500 managed resources; this lab uses fewer than 10)

Sources: [Saviynt Terraform provider](https://github.com/Saviynt/terraform-provider-saviynt), [HCP Terraform cloud block](https://developer.hashicorp.com/terraform/cli/cloud/settings).
