# Lab CI/CD Saviynt : mes étapes (PC Deloitte)

**Principe :** je ne lance rien depuis le terminal du PC Deloitte. Je fais tout dans **Azure Cloud Shell**, un terminal Linux dans le navigateur. Avantages :
- git, GitHub CLI, Azure CLI et Terraform y sont déjà installés ;
- je suis déjà connecté à Azure ;
- le proxy Deloitte ne bloque pas les commandes, puisqu'elles tournent dans Azure et pas sur mon PC.

Durée : environ 2 heures. Je coche au fur et à mesure.

---

## Étape 1. Changer le mot de passe du compte API (10 min)

L'ancien mot de passe a été exposé sur une photo et dans l'historique du terminal : il est grillé.

- [ ] Dans Saviynt : **Admin > Users**, ouvrir `svc_terraform_lab` et définir un nouveau mot de passe.
- [ ] Choisir un mot de passe long (20 caractères ou plus), avec **seulement des lettres, des chiffres et `-` ou `_`**. Les caractères comme `^ | " ' & % ! < >` posent des problèmes dans les terminaux.
- [ ] Le noter **uniquement** dans un gestionnaire de mots de passe. Pas dans une commande, pas sur une photo, pas dans un chat.
- [ ] Toujours dans Saviynt, vérifier que **Settings > API > « Restrict API access based on SAV Role »** est **désactivé**. Sinon, erreur 412 plus tard.
- [ ] Si d'autres personnes utilisent le tenant `deloittemsp-partner`, les prévenir que des objets `LAB_DEV_*` et `LAB_PRD_*` vont y être créés.

---

## Étape 2. Ouvrir Azure Cloud Shell (5 min)

- [ ] Aller sur **portal.azure.com** et cliquer sur l'icône **`>_`** en haut de la page.
- [ ] Choisir **Bash**, pas PowerShell.
- [ ] S'il demande un stockage, choisir **« No storage account required »**.
  - Attention : la session se ferme après 20 minutes sans activité, et les fichiers non poussés sur GitHub sont alors perdus.
- [ ] Vérifier l'abonnement :
  ```bash
  az account show --query "{abonnement:name, id:id}" -o table
  ```
  Si ce n'est pas le bon : `az account set --subscription "<nom ou id>"`.
- [ ] Vérifier mes droits (il faut **Owner** ou **User Access Administrator**) :
  ```bash
  az role assignment list --assignee "$(az ad signed-in-user show --query id -o tsv)" --all --query "[].roleDefinitionName" -o tsv
  ```
- [ ] Tester si j'ai le droit de créer une app registration :
  ```bash
  az ad app create --display-name test-droits-lab --query appId -o tsv
  ```
  - Si un identifiant s'affiche, c'est bon. Je supprime l'app de test : `az ad app delete --id <identifiant affiché>`.
  - Si c'est refusé, **je m'arrête** et je demande à l'IT, soit le droit, soit qu'ils créent l'app pour moi.

---

## Étape 3. Tester la connexion API Saviynt (5 min)

Le mot de passe est demandé sans s'afficher et n'apparaît pas dans l'historique.

```bash
read -rp "Login Saviynt : " SAV_USER
read -rsp "Mot de passe Saviynt : " SAV_PASS; echo
curl -s -X POST "https://deloittemsp-partner.saviyntcloud.com/ECM/api/login" \
  -H "Content-Type: application/json" \
  -d "{\"username\":\"${SAV_USER}\",\"password\":\"${SAV_PASS}\"}" \
  | grep -q access_token && echo "OK : connexion API Saviynt reussie" || echo "ECHEC"
unset SAV_PASS
```

- [ ] ✅ J'obtiens **OK**.
- [ ] Si j'obtiens **ECHEC** :
  - vérifier le login et le mot de passe ;
  - vérifier que le compte n'est pas verrouillé ;
  - vérifier si le tenant limite l'API à certaines adresses IP. Si oui, demander à lever la restriction sur le sandbox, sinon GitHub sera bloqué aussi.

---

## Étape 4. Mettre le kit dans Cloud Shell (5 min)

- [ ] Dans la barre de Cloud Shell : **Manage files > Upload**, puis choisir `saviynt-cicd-lab.zip`.
- [ ] Puis :
  ```bash
  cd ~ && unzip -o saviynt-cicd-lab.zip && cd saviynt-cicd-lab
  chmod +x scripts/*.sh
  ls
  ```
  ✅ Je vois `README.md`, `main.tf`, `scripts`, etc.

---

## Étape 5. Se connecter à GitHub et créer le repo (15 min)

- [ ] Connexion GitHub :
  ```bash
  gh auth login
  ```
  Répondre **GitHub.com**, puis **HTTPS**, puis **Yes**, puis **Login with a web browser**. Copier le code affiché et l'entrer sur la page github.com/login/device dans mon navigateur.
- [ ] Si j'utilise l'org GitHub Deloitte avec SSO : sur la page de validation, cliquer sur **Authorize** à côté de l'org.
- [ ] Mon identité Git :
  ```bash
  git config --global user.name "Mohammed Senhaji"
  git config --global user.email "<mon email GitHub>"
  ```
- [ ] Créer le repo. Remplacer `<owner>` par l'org Deloitte ou mon login GitHub. L'org Deloitte est préférable : l'approbation sur prod n'existe pas sur un repo privé gratuit.
  ```bash
  git init -b main
  git add .
  git commit -m "Saviynt CI/CD lab"
  gh repo create <owner>/saviynt-cicd-lab --private --source . --push
  ```
  ✅ Le repo apparaît sur GitHub avec tous les fichiers.

Si l'org Deloitte bloque les actions externes, il faudra qu'un admin autorise `azure/login` et `hashicorp/setup-terraform`.

---

## Étape 6. Préparer Azure (15 min)

```bash
GH_OWNER=<owner> GH_REPO=saviynt-cicd-lab ./scripts/azure-setup.sh
```

- [ ] Le script fait une pause de 60 secondes, c'est normal.
- [ ] Il demande ensuite l'URL (`https://deloittemsp-partner.saviyntcloud.com`), le login et le **nouveau** mot de passe. Le mot de passe ne s'affiche pas quand je le tape.
- [ ] À la fin, je **copie le résumé** (noms du Key Vault, du stockage, App ID) dans mes notes : il me servira pour le nettoyage.

✅ C'est bon si :
- sur GitHub, **Settings > Secrets and variables > Actions > Variables** montre 6 variables ;
- dans le portail Azure, le groupe `rg-saviynt-cicd-lab` contient un storage account et un Key Vault.

---

## Étape 7. Préparer GitHub (10 min)

```bash
GH_OWNER=<owner> GH_REPO=saviynt-cicd-lab PROD_REVIEWER=<mon-login-github> ./scripts/github-setup.sh
```

- [ ] Dans l'onglet **Actions** du repo, deux exécutions démarrent :
  - celle de `dev` doit finir en vert avec **« No changes »** ;
  - celle de `prod` affiche **« Waiting for review »** : je clique sur **Review deployments**, je coche `prod`, puis **Approve**. Elle doit finir en vert.

✅ Si les deux sont vertes, toute la chaîne marche : connexion Azure sans mot de passe, Key Vault, state et login Saviynt.

---

## Étape 8. Répéter la démo seul (30 min)

Je reste dans Cloud Shell, dans le dossier `~/saviynt-cicd-lab`. Si la session s'est fermée, je fais `gh repo clone <owner>/saviynt-cicd-lab && cd saviynt-cicd-lab`.

### Démo 1. Créer HR Portal en DEV
```bash
git fetch origin && git switch dev && git pull
git switch -c feature/hr-portal
cp catalog/hr_portal.tf.example hr_portal.tf
git add hr_portal.tf && git commit -m "Onboard HR Portal"
git push -u origin feature/hr-portal
gh pr create --base dev --title "Onboard HR Portal" --body "Lab demo"
```
- [ ] Sur GitHub, j'ouvre la PR, puis l'exécution **plan**. Le **Summary** affiche **« Plan: 3 to add »**.
- [ ] Je clique sur **Merge pull request**. L'exécution **apply** se lance sur dev.
- [ ] Dans Saviynt, **Admin > Security Systems** : `LAB_DEV_HR_PORTAL` est là.

### Démo 2. Passer en PRD avec approbation
```bash
gh pr create --base prod --head dev --title "Promote HR Portal to PRD" --body "Lab demo"
```
- [ ] Le plan montre les 3 mêmes objets, nommés `LAB_PRD_HR_PORTAL`.
- [ ] Je merge, puis **Review deployments > Approve**.
- [ ] Dans Saviynt, `LAB_PRD_HR_PORTAL` est là.

### Démo 3. Une modification
```bash
git switch dev && git pull && git switch -c feature/hr-group
nano hr_portal.tf     # enlever les # devant le bloc hr_group, puis Ctrl+O, Entrée, Ctrl+X
git commit -am "Add HR Group" && git push -u origin feature/hr-group
gh pr create --base dev --title "Add HR Group" --body "Lab demo"
```
- [ ] Le plan affiche **« 1 to add »**. Je merge, puis je refais la démo 2 pour passer en prod.

### Démo 4. Le drift
- [ ] Dans Saviynt, je modifie la **description** de l'endpoint `LAB_DEV_HR_PORTAL`.
- [ ] Sur GitHub : **Actions > Saviynt configuration > Run workflow**, sur la branche `dev`.
- [ ] Le job **drift (dev)** échoue avec **« Drift detected »**, et le log montre la description modifiée.

⚠️ Je ne supprime jamais un bloc `resource` d'un fichier `.tf` : le provider ne sait pas supprimer, et l'apply planterait.

---

## Étape 9. La démo devant mon manager (10 à 15 min)

1. **Le schéma du README :** qui parle à qui.
2. **Démo 1 :** le plan dans la PR (on approuve une liste exacte de changements), puis l'objet dans Saviynt.
3. **Démo 2 :** l'approbation obligatoire avant la prod.
4. **Démo 4 :** l'alerte quand quelqu'un modifie Saviynt à la main.
5. **Pour conclure :**
   - aucun mot de passe dans GitHub ;
   - tout est tracé ;
   - le même fichier a été déployé en DEV puis en PRD.

Je prépare les démos 1 et 2 avant la réunion, avec les onglets ouverts : chaque exécution prend 1 à 2 minutes.

---

## En cas d'erreur

| Message | Quoi faire |
|---|---|
| `AADSTS70021` ou `AADSTS700213` | Le message montre le « subject » envoyé par GitHub. Relancer l'étape 6 avec `OIDC_SUBJECT_PREFIX=<début du subject, avant :pull_request ou :environment>` devant la commande. |
| `403 Forbidden` (Key Vault ou stockage) | Les droits Azure mettent quelques minutes à s'appliquer. Attendre 5 min, puis **Re-run jobs**. |
| `412 Precondition Failed` | Désactiver « Restrict API access based on SAV Role » dans Saviynt. |
| `401` côté Saviynt | Mauvais login ou mot de passe dans le Key Vault. Les corriger dans le portail : Key Vault > Secrets > `saviynt-password-dev` et `saviynt-password-prod` > New version. |
| `Error acquiring the state lock` | Une autre exécution tourne. Attendre qu'elle finisse. |
| L'apply prod n'attend pas d'approbation | Repo privé sur un compte gratuit : utiliser l'org Deloitte. |
| Une action « not allowed » | L'org GitHub bloque les actions externes : demander à un admin. |
| Cloud Shell s'est fermé | Rouvrir, puis `gh repo clone <owner>/saviynt-cicd-lab && cd saviynt-cicd-lab`. |

Si une erreur n'est pas dans la liste, j'envoie le log complet de l'étape qui a échoué. **Je vérifie qu'il ne contient aucun mot de passe** avant de l'envoyer.

---

## Étape 10. Nettoyer après le lab

- [ ] **Saviynt :** supprimer à la main les objets `LAB_DEV_HR_PORTAL` et `LAB_PRD_HR_PORTAL`, dans cet ordre : entitlement types, puis endpoints, puis security systems. Ensuite, désactiver le compte `svc_terraform_lab`.
- [ ] **Azure,** dans Cloud Shell, avec les noms du résumé de l'étape 6 :
  ```bash
  az group delete -n rg-saviynt-cicd-lab --yes
  az keyvault purge -n <nom-du-key-vault>
  az ad app delete --id <AZURE_CLIENT_ID>
  ```
- [ ] **GitHub :** `gh repo delete <owner>/saviynt-cicd-lab`.
