# Saviynt CI/CD lab

An end-to-end lab that manages Saviynt configuration as code. A change goes from a pull request in GitHub, through a GitHub Actions pipeline, to a Saviynt tenant, with approvals, secrets in Azure Key Vault, Terraform state in Azure Storage and a nightly drift check.

The lab onboards a small disconnected application, **HR Portal**, first in DEV, then in PRD, and shows a change, a production approval and drift detection.

```mermaid
flowchart LR
    E[Engineer] -->|pull request| GH[GitHub repository<br/>branches dev / prod]
    GH --> GA[GitHub Actions]
    GA -->|OIDC, no secret| AZ[Microsoft Entra ID]
    GA -->|read credentials| KV[Azure Key Vault]
    GA -->|state + lock| ST[Azure Storage<br/>one state per env]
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

Single sandbox tenant: DEV and PRD objects live side by side on the same tenant, separated by a prefix (`LAB_DEV_` and `LAB_PRD_`). On a real project, each environment is its own tenant with its own API account.

---

## Repository layout

```
.
├── versions.tf                 Terraform and provider versions, azurerm backend
├── provider.tf                 Saviynt provider (credentials from Key Vault)
├── variables.tf
├── main.tf                     shared locals; one *.tf file per onboarded application
├── envs/
│   ├── dev.tfvars              env_prefix = "LAB_DEV"
│   └── prod.tfvars             env_prefix = "LAB_PRD"
├── catalog/
│   └── hr_portal.tf.example    the application used in the demo
├── .github/
│   ├── workflows/saviynt.yml   plan / apply / drift
│   └── actions/prepare/        Azure login, Key Vault secrets, terraform init
└── scripts/
    ├── azure-setup.sh          one-time Azure setup
    └── github-setup.sh         branches, environments, protection
```

---

## Prerequisites

| Area | What you need |
|---|---|
| Saviynt | A **sandbox** tenant on EIC 25.A, 25.B or 25.C, and an admin account to create an API service account |
| Azure | A subscription where you are Owner or User Access Administrator, and the right to create an app registration in Entra ID (some companies restrict this: ask IT if `az ad app create` fails) |
| GitHub | An organisation or personal account. Required reviewers and branch protection on a **private** repository need GitHub Team or Enterprise |
| Your machine | `git`, `az` CLI, `gh` CLI, logged in (`az login`, `gh auth login`) |

Use a sandbox only. Never point this lab at a client tenant.

Allow about two to three hours for the first setup.

---

## Step 1. Saviynt: API service account

1. Create a user for the pipeline, for example `svc_terraform_lab`, with a strong password.
2. Give it a SAV role that grants API access. On a sandbox, `ROLE_ADMIN` is the simplest. On a client tenant, use a dedicated least-privilege SAV role.
3. Go to **Settings > API** and make sure **Restrict API access based on SAV Role** is **disabled**. If it is enabled, endpoint creation fails with `412 Precondition Failed`.
4. If the tenant only accepts API calls from allowed IP addresses, GitHub-hosted runners will be blocked, because their IPs change. Use a self-hosted runner with a fixed IP, or ask for the restriction to be lifted on the sandbox.
5. Check that the account can log in to the API:

   ```bash
   curl -s -X POST "https://<tenant>.saviyntcloud.com/ECM/api/login" \
     -H "Content-Type: application/json" \
     -d '{"username":"svc_terraform_lab","password":"<password>"}'
   ```

   The answer must contain an `access_token`.

---

## Step 2. GitHub: create the repository

From this folder:

```bash
git init -b main
git add .
git commit -m "Saviynt CI/CD lab"
gh repo create <owner>/saviynt-cicd-lab --private --source . --push
```

If your organisation restricts third-party actions, ask an admin to allow `azure/login` and `hashicorp/setup-terraform`.

---

## Step 3. Azure: state, Key Vault and pipeline identity

```bash
GH_OWNER=<owner> GH_REPO=saviynt-cicd-lab ./scripts/azure-setup.sh
```

The script asks for the Saviynt URL, username and password, then:

- creates a resource group, a storage account with a `tfstate` container, and a Key Vault;
- stores the Saviynt credentials in Key Vault as `saviynt-url-<env>`, `saviynt-username-<env>`, `saviynt-password-<env>`;
- creates an app registration with **federated credentials** for GitHub (OIDC), so the pipeline never holds an Azure secret;
- gives the pipeline only `Key Vault Secrets User` on the vault, `Storage Blob Data Contributor` on the storage account and `Reader` on the resource group;
- sets the GitHub repository variables the workflow reads (`AZURE_CLIENT_ID`, `KEY_VAULT_NAME`, and so on). These are identifiers, not secrets.

Repositories created after 15 July 2026 send an OIDC subject with numeric IDs (`repo:owner@123/repo@456:...`). The script reads these IDs with `gh`. For an older repository, run it with `OIDC_SUBJECT_PREFIX=repo:<owner>/<repo>`.

---

## Step 4. GitHub: branches, environments, protection

```bash
GH_OWNER=<owner> GH_REPO=saviynt-cicd-lab PROD_REVIEWER=<your-github-login> ./scripts/github-setup.sh
```

The script:

1. creates the environments `dev` and `prod`, with you as required reviewer on `prod`;
2. creates the branches `dev` and `prod` and makes `dev` the default branch;
3. protects both branches: changes only through pull requests, and the `plan` check must pass.

Creating the branches triggers a first `apply` on each. Both find **no changes**, which proves that Azure login, Key Vault, state and Saviynt login work. The `prod` run waits for your approval: approve it under **Actions** to test the gate.

---

## Step 5. The end-to-end demo

### Demo 1. Onboard HR Portal in DEV

```bash
git fetch origin && git switch dev && git pull
git switch -c feature/hr-portal
cp catalog/hr_portal.tf.example hr_portal.tf
git add hr_portal.tf && git commit -m "Onboard HR Portal"
git push -u origin feature/hr-portal
gh pr create --base dev --title "Onboard HR Portal" --body "Lab demo"
```

- Open the pull request, then the `plan` run. The run summary shows **Plan: 3 to add**: the security system, the endpoint and the entitlement type, all named `LAB_DEV_HR_PORTAL`.
- Merge the pull request. The `apply` job runs on DEV.
- In Saviynt, open **Admin > Security Systems** and **Endpoints**: `LAB_DEV_HR_PORTAL` is there.

### Demo 2. Promote to PRD with an approval

```bash
gh pr create --base prod --head dev --title "Promote HR Portal to PRD" --body "Lab demo"
```

- The `plan` run shows the same 3 objects, this time named `LAB_PRD_HR_PORTAL`.
- Merge. The `apply` job stops at **Waiting for review**. Approve it.
- `LAB_PRD_HR_PORTAL` appears in Saviynt. Same code, different environment.

### Demo 3. A change flows through

In a new branch from `dev`, uncomment the `hr_group` block in `hr_portal.tf`, open a pull request into `dev`, check **Plan: 1 to add**, merge, then promote to `prod` as in demo 2.

### Demo 4. Drift detection

1. In Saviynt, edit the endpoint `LAB_DEV_HR_PORTAL` and change its description.
2. In GitHub, open **Actions > Saviynt configuration > Run workflow**, on branch `dev`.
3. The `drift (dev)` job fails with **Drift detected**. Its log shows the description change. `drift (prod)` passes.
4. To fix it, either put the new value in the code through a pull request, or let the next apply on DEV restore the value from the code.

If no drift shows up, the field you changed is one the provider does not track (for example endpoint owners). Try the description or the display name.

### Talking points for the audience

| What they see | Why it matters |
|---|---|
| The plan in the pull request | Reviewers approve an exact list of changes, not a description |
| No password anywhere in GitHub | OIDC to Azure, Saviynt credentials only in Key Vault |
| The same file deployed to DEV then PRD | Environments stay identical |
| The approval on `prod` | Nothing reaches production without a named approver |
| The drift alert | Manual changes in Saviynt are caught the next morning |
| Git history and Actions logs | Who changed what, when, and who approved it |

---

## Removing objects

The Saviynt provider does **not** support destroy for security systems, endpoints, connections, entitlement types and other core objects. If you delete a resource block, the plan shows "to destroy" and the apply fails half-way.

To stop managing an object without deleting it, replace its resource block with a `removed` block:

```hcl
removed {
  from = saviynt_entitlement_type_resource.hr_group

  lifecycle {
    destroy = false
  }
}
```

Then delete the object by hand in Saviynt if needed, following your decommissioning procedure.

---

## Cleaning up the lab

1. In Saviynt, delete the `LAB_DEV_HR_PORTAL` and `LAB_PRD_HR_PORTAL` objects by hand (entitlement types, endpoints, then security systems).
2. In Azure:

   ```bash
   az group delete -n rg-saviynt-cicd-lab --yes
   az keyvault purge -n <key-vault-name>          # the vault is soft-deleted first
   az ad app delete --id <AZURE_CLIENT_ID>
   ```

3. In GitHub: `gh repo delete <owner>/saviynt-cicd-lab`.

---

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `AADSTS700213` or `AADSTS70021: No matching federated identity record` | The OIDC subject sent by GitHub does not match a federated credential. The error message shows the subject GitHub sent: add a federated credential with exactly that value, or rerun the Azure script with the right `OIDC_SUBJECT_PREFIX`. |
| `403 Forbidden` from Key Vault or Storage | Role assignments can take a few minutes to apply. Wait, then rerun the job. |
| `412 Precondition Failed` when creating the endpoint | **Restrict API access based on SAV Role** is enabled in Saviynt (Settings > API). Disable it. |
| `401` from Saviynt | Wrong URL, username or password in Key Vault, or the service account is locked. |
| `Error acquiring the state lock` | Another run is using the same environment. Wait for it to finish. |
| `Delete not Supported` during apply | A resource block was removed from the code. Restore it, or use a `removed` block (see above). |
| The `prod` job never waits for approval | Required reviewers are not available on your plan for private repositories, or the environment was created after the first run. |

---

## Versions used

- Terraform 1.17.3 in the pipeline (the provider needs 1.11 or later)
- Saviynt provider `saviynt/saviynt` `~> 0.3.11`
- `azure/login@v3`, `hashicorp/setup-terraform@v4`, `actions/checkout@v7`

Check the provider release notes before each new use: the provider changes often.

Sources: [Saviynt Terraform provider](https://github.com/Saviynt/terraform-provider-saviynt), [GitHub OIDC with Azure](https://docs.github.com/en/actions/how-tos/secure-your-work/security-harden-deployments/oidc-in-azure), [azurerm backend](https://developer.hashicorp.com/terraform/language/backend/azurerm).
