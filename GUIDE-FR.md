# Lab CI/CD Saviynt : mes étapes (sans Azure)

**Ce qui change :** plus d'Azure.
- Les identifiants Saviynt vont dans les **secrets GitHub**.
- La mémoire de Terraform (le state) va dans **HCP Terraform**, gratuit.
- Le pipeline et les démos restent exactement les mêmes.

**Où je travaille :** dans **Azure Cloud Shell** (portail Azure, icône `>_`, mode **Bash**). Je n'ai besoin d'aucun droit Azure : je m'en sers seulement comme terminal, parce que git, gh et terraform y sont déjà installés. Je ne lance rien dans PowerShell sur le PC Deloitte.

⚠️ La session Cloud Shell est éphémère : après 20 minutes sans activité, tout est effacé. Dans ce cas, je reprends à l'étape 2 (reconnexion GitHub), puis je fais `gh repo clone senhmoh/saviynt-cicd-lab && cd saviynt-cicd-lab`.

Durée : environ 1 h 30.

---

## Étape 1. Nouveau tenant Saviynt : le compte API (15 min)

- [ ] Sur le nouveau tenant, créer l'utilisateur `svc_terraform_lab`, avec un mot de passe long composé **seulement de lettres, de chiffres, `-` et `_`**. Je le garde dans un gestionnaire de mots de passe, jamais dans une commande, une photo ou un chat.
- [ ] Lui donner un rôle SAV avec accès API. Sur un sandbox : `ROLE_ADMIN`.
- [ ] Dans **Settings > API**, vérifier que **« Restrict API access based on SAV Role »** est **désactivé**. Sinon, j'aurai l'erreur 412.
- [ ] Vérifier que le tenant n'accepte pas l'API uniquement depuis certaines adresses IP. Sinon, GitHub sera bloqué.
- [ ] Noter l'URL du tenant, par exemple `https://xxxx.saviyntcloud.com`.

---

## Étape 2. Cloud Shell et GitHub (5 min)

- [ ] Ouvrir Cloud Shell en **Bash**.
- [ ] Se connecter à GitHub :
  ```bash
  gh auth login
  ```
  Répondre **GitHub.com**, **HTTPS**, **Yes**, puis **Login with a web browser**. Entrer le code affiché sur github.com/login/device.
- [ ] Définir mon identité Git (je remplace par mon nom et l'email de mon compte GitHub) :
  ```bash
  git config --global user.name "<mon nom>"
  git config --global user.email "<mon email GitHub>"
  ```

---

## Étape 3. Mettre le nouveau kit dans le repo (10 min)

Le repo `senhmoh/saviynt-cicd-lab` existe déjà, mais avec l'ancienne version (Azure). Je la remplace.

- [ ] Uploader le nouveau `saviynt-cicd-lab.zip` : barre de Cloud Shell > **Manage files > Upload**.
- [ ] Puis lancer :
  ```bash
  cd ~ && rm -rf nouveau saviynt-cicd-lab
  unzip -q saviynt-cicd-lab.zip -d nouveau
  gh repo clone senhmoh/saviynt-cicd-lab && cd saviynt-cicd-lab
  git rm -rq .
  cp -r ../nouveau/saviynt-cicd-lab/. .
  chmod +x scripts/*.sh
  git add -A && git commit -m "Remove Azure: GitHub secrets and HCP Terraform" && git push
  ls scripts
  ```
  ✅ Je vois `github-setup.sh`, `hcp-setup.sh` et `saviynt-secrets.sh`. Il n'y a plus de `azure-setup.sh`.

---

## Étape 4. Tester la connexion API au nouveau tenant (5 min)

Remplacer `<url-du-tenant>` par l'URL notée à l'étape 1, sans `/` à la fin.

```bash
SAV_URL="<url-du-tenant>"
read -rp "Login Saviynt : " SAV_USER
read -rsp "Mot de passe Saviynt : " SAV_PASS; echo
curl -s -X POST "${SAV_URL}/ECM/api/login" -H "Content-Type: application/json" \
  -d "{\"username\":\"${SAV_USER}\",\"password\":\"${SAV_PASS}\"}" \
  | grep -q access_token && echo "OK : connexion API Saviynt reussie" || echo "ECHEC"
```

- [ ] ✅ J'obtiens **OK**. Si j'obtiens **ECHEC**, je vérifie le login et le mot de passe, que le compte n'est pas verrouillé, et la restriction par IP.

---

## Étape 5. Tester Terraform directement contre Saviynt (10 min)

Ce test vérifie que le code et le provider marchent sur le nouveau tenant, avant de toucher au pipeline. Je reste dans la même session que l'étape 4.

```bash
cd ~/saviynt-cicd-lab
printf 'terraform {\n  backend "local" {}\n}\n' > backend_override.tf
cp catalog/hr_portal.tf.example hr_portal.tf
export TF_VAR_saviynt_url="$SAV_URL" TF_VAR_saviynt_username="$SAV_USER" TF_VAR_saviynt_password="$SAV_PASS"
terraform init
terraform plan -var env_prefix=LAB_TEST
```

- [ ] ✅ J'obtiens **« Plan: 3 to add »**.
- [ ] Optionnel, pour valider aussi la création réelle (et donc l'erreur 412) :
  ```bash
  terraform apply -var env_prefix=LAB_TEST
  ```
  Je tape `yes`. `LAB_TEST_HR_PORTAL` apparaît dans Saviynt. Il faudra le supprimer à la main à la fin du lab.
- [ ] **Nettoyage obligatoire** avant de continuer :
  ```bash
  rm -rf .terraform .terraform.lock.hcl terraform.tfstate* backend_override.tf hr_portal.tf
  unset SAV_PASS TF_VAR_saviynt_password
  git status
  ```
  ✅ La dernière commande affiche « working tree clean ».

---

## Étape 6. HCP Terraform : compte, workspaces, token (15 min)

- [ ] Créer un compte gratuit sur **app.terraform.io**, puis une **organisation** (par exemple `senhmoh-lab`). S'il propose de créer un workspace, je refuse : le script s'en charge.
- [ ] Créer un token : avatar en haut à droite > **Account settings > Tokens > Create an API token**, durée 30 jours. Je le copie : il ne s'affiche qu'une fois.
- [ ] Dans Cloud Shell, lancer le script (en remplaçant le nom de l'organisation) :
  ```bash
  cd ~/saviynt-cicd-lab
  HCP_ORG=<nom-de-mon-org-hcp> GH_OWNER=senhmoh GH_REPO=saviynt-cicd-lab ./scripts/hcp-setup.sh
  ```
  Je colle le token quand il le demande. Il ne s'affiche pas.

✅ Le script affiche « Workspace saviynt-dev created » et « Workspace saviynt-prod created ». Dans HCP Terraform, les deux workspaces sont en **Execution mode: Local**.

---

## Étape 7. Mettre les identifiants Saviynt dans GitHub (5 min)

```bash
GH_OWNER=senhmoh GH_REPO=saviynt-cicd-lab ./scripts/saviynt-secrets.sh
```

- [ ] Le script demande l'URL, le login et le mot de passe pour dev. Le mot de passe ne s'affiche pas.
- [ ] À la question « Use the same tenant and account for prod? », j'appuie sur **Entrée**, ce qui veut dire oui.

✅ Sur GitHub, dans **Settings > Secrets and variables > Actions** :
- 7 secrets : `TF_API_TOKEN`, puis `SAVIYNT_URL`, `SAVIYNT_USERNAME` et `SAVIYNT_PASSWORD`, chacun en version `_DEV` et `_PROD` ;
- 1 variable : `TF_CLOUD_ORGANIZATION`.

Si le mot de passe Saviynt change un jour, je relance simplement ce script.

---

## Étape 8. Branches, approbation prod, protections (10 min)

À faire **en dernier** : ce script démarre le pipeline.

```bash
GH_OWNER=senhmoh GH_REPO=saviynt-cicd-lab PROD_REVIEWER=senhmoh ./scripts/github-setup.sh
```

- [ ] Dans l'onglet **Actions** du repo, deux exécutions démarrent :
  - celle de `dev` doit finir en vert avec **« No changes »** ;
  - celle de `prod` affiche **« Waiting for review »** : je clique sur **Review deployments**, je coche `prod`, puis **Approve**. Elle doit finir en vert.

✅ Si les deux sont vertes, toute la chaîne marche : secrets GitHub, HCP Terraform et login Saviynt.

Si le script affiche une erreur sur les environnements ou la protection des branches, c'est que le repo est privé sur un compte gratuit. Je le passe en public (**Settings > General > Change visibility > Public**), puis je relance le script. Le repo ne contient aucun secret.

---

## Étape 9. Répéter la démo seul (30 min)

### Démo 1. Créer HR Portal en DEV
```bash
cd ~/saviynt-cicd-lab && git fetch origin && git switch dev && git pull
git switch -c feature/hr-portal
cp catalog/hr_portal.tf.example hr_portal.tf
git add hr_portal.tf && git commit -m "Onboard HR Portal"
git push -u origin feature/hr-portal
gh pr create --base dev --title "Onboard HR Portal" --body "Lab demo"
```
- [ ] Dans la PR, j'ouvre l'exécution **plan** : le **Summary** affiche **« Plan: 3 to add »**.
- [ ] Je clique sur **Merge pull request** : l'apply se lance sur dev.
- [ ] Dans Saviynt, `LAB_DEV_HR_PORTAL` est là.

### Démo 2. Passer en PRD avec approbation
```bash
gh pr create --base prod --head dev --title "Promote HR Portal to PRD" --body "Lab demo"
```
- [ ] Le plan montre 3 objets nommés `LAB_PRD_HR_PORTAL`.
- [ ] Je merge, puis **Review deployments > Approve**.
- [ ] Dans Saviynt, `LAB_PRD_HR_PORTAL` est là.

### Démo 3. Une modification
```bash
git switch dev && git pull && git switch -c feature/hr-group
nano hr_portal.tf     # enlever les # du bloc hr_group, puis Ctrl+O, Entrée, Ctrl+X
git commit -am "Add HR Group" && git push -u origin feature/hr-group
gh pr create --base dev --title "Add HR Group" --body "Lab demo"
```
- [ ] Le plan affiche **« 1 to add »**. Je merge, puis je refais la démo 2.

### Démo 4. Le drift
- [ ] Dans Saviynt, je modifie la **description** de l'endpoint `LAB_DEV_HR_PORTAL`.
- [ ] Sur GitHub : **Actions > Saviynt configuration > Run workflow**, sur la branche `dev`.
- [ ] Le job **drift (dev)** échoue avec **« Drift detected »** et montre la modification.

⚠️ Je ne supprime jamais un bloc `resource`. Le provider ne sait pas supprimer : l'apply planterait.

---

## Étape 10. La démo devant mon manager

1. **Le schéma du README :** GitHub, puis Actions, puis Terraform, puis Saviynt, avec les secrets dans GitHub et le state dans HCP.
2. **Démo 1 :** le plan dans la PR (on approuve une liste exacte de changements), puis l'objet dans Saviynt.
3. **Démo 2 :** l'approbation obligatoire avant la prod.
4. **Démo 4 :** l'alerte quand quelqu'un modifie Saviynt à la main.
5. **Pour conclure :**
   - aucun mot de passe dans le code ni dans les logs ;
   - tout est tracé ;
   - chez un client, les secrets GitHub seraient remplacés par un coffre (Key Vault, HashiCorp Vault) avec OIDC.

---

## En cas d'erreur

| Message | Quoi faire |
|---|---|
| `... is empty. Check the repository secrets and variables.` | Un secret manque : relancer l'étape 6 ou l'étape 7. |
| `Invalid workspace selection` ou `failed to find workspace` | Workspace absent ou mauvais nom d'organisation : relancer l'étape 6. |
| `401` depuis app.terraform.io | Token HCP expiré ou faux : en créer un nouveau, puis relancer l'étape 6. |
| Le plan tourne dans HCP et réclame des variables | Le workspace n'est pas en mode Local : relancer l'étape 6. |
| `412 Precondition Failed` | Désactiver « Restrict API access based on SAV Role » dans Saviynt. |
| `401` côté Saviynt | Mauvais identifiants : relancer l'étape 7. |
| `Error acquiring the state lock` | Une autre exécution tourne : attendre qu'elle finisse. |
| L'apply prod n'attend pas d'approbation | Repo privé sur un compte gratuit : passer le repo en public (voir étape 8). |

Si l'erreur n'est pas dans la liste, j'envoie le log de l'étape qui a échoué, **après avoir vérifié qu'il ne contient ni mot de passe ni token**.

---

## Étape 11. Nettoyer après le lab

- [ ] **Saviynt :** supprimer à la main `LAB_DEV_HR_PORTAL`, `LAB_PRD_HR_PORTAL` et `LAB_TEST_HR_PORTAL` (si je l'ai créé), dans cet ordre : entitlement types, puis endpoints, puis security systems. Ensuite, désactiver `svc_terraform_lab`.
- [ ] **HCP Terraform :** supprimer les workspaces `saviynt-dev` et `saviynt-prod`, puis révoquer le token.
- [ ] **GitHub :** `gh repo delete senhmoh/saviynt-cicd-lab`.
