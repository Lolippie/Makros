# Makros — Déploiement

## Vue d'ensemble

| Cible | Contenu | Distribution | Déclencheur |
|---|---|---|---|
| Android | Application complète | APK signé, publié sur GitHub Releases | Tag `vX.Y.Z` |
| Web | Consultation seule (bilans, planning, progression) | Cloudflare Pages | Tag `vX.Y.Z` |

Deux workflows GitHub Actions :

- `.github/workflows/ci.yml` : à chaque push sur `main` et à chaque pull request, vérifie le format, l'analyse statique (`--fatal-infos`) et les tests des packages et de l'app.
- `.github/workflows/release.yml` : sur un tag de version, relance d'abord la CI, puis publie l'APK et la version Web. **Rien n'est publié si un contrôle échoue.**

> La version Web en consultation seule n'a de données à afficher qu'une fois la synchronisation Supabase en place (lot F11) : les saisies se font sur le téléphone. Avant F11, le Web déployé n'affiche que l'écran par défaut.

## Configuration initiale (une seule fois)

### 1. Clé de signature Android

Cette clé signe toutes les versions. **Si elle est perdue, les utilisateurs devront désinstaller l'app pour installer une nouvelle version.** Il faut la sauvegarder hors du dépôt (gestionnaire de mots de passe).

```bash
keytool -genkey -v -keystore makros-release.jks -keyalg RSA -keysize 2048 \
  -validity 10000 -alias makros
```

Encodage pour GitHub (PowerShell) :

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("makros-release.jks")) | Set-Clipboard
```

Pour signer en local, crée `apps/makros_app/android/key.properties`. Ce fichier est ignoré par Git :

```properties
storeFile=C:/chemin/vers/makros-release.jks
storePassword=...
keyAlias=makros
keyPassword=...
```

Sans ce fichier, `flutter build apk --release` signe avec la clé de debug : c'est utile en local, mais le workflow de release refuse de publier dans ce cas.

### 2. Cloudflare Pages

1. Créer un compte Cloudflare (offre gratuite : bande passante illimitée, CDN mondial).
2. Dans **Workers & Pages**, créer un projet Pages nommé `makros`, en mode « Direct Upload ».
3. Créer un jeton d'API avec la permission **Cloudflare Pages : Edit**.
4. Noter l'**Account ID** (tableau de bord, colonne de droite).

### 3. Secrets GitHub

Dépôt → Settings → Secrets and variables → Actions :

| Secret | Valeur |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | Contenu du `.jks` encodé en base64 |
| `ANDROID_KEYSTORE_PASSWORD` | Mot de passe du keystore |
| `ANDROID_KEY_ALIAS` | `makros` (ou l'alias choisi) |
| `ANDROID_KEY_PASSWORD` | Mot de passe de la clé |
| `CLOUDFLARE_API_TOKEN` | Jeton d'API Cloudflare |
| `CLOUDFLARE_ACCOUNT_ID` | Account ID Cloudflare |
| `SUPABASE_URL` | URL du projet Supabase (voir `docs/SUPABASE.md`) |
| `SUPABASE_ANON_KEY` | Clé publique anon du projet Supabase |

Le job Web utilise l'environnement GitHub `production-web`. Dans Settings → Environments, on peut y ajouter une approbation manuelle avant chaque mise en ligne.

## Publier une version

```bash
git checkout main && git pull
git tag v0.1.0
git push origin v0.1.0
```

Le numéro de version de l'app vient du tag (`0.1.0`), et le numéro de build vient du compteur d'exécutions GitHub, ce qui garantit des mises à jour Android croissantes.

## Avant de partager largement

- **Politique de confidentialité** : l'app traite des données de santé (poids, masse grasse). Elle est obligatoire pour le Play Store et nécessaire au RGPD (lot F12 : export et suppression des données).
- **Open Food Facts** : afficher l'attribution (licence ODbL) et envoyer un User-Agent identifiant l'app (lot F10).
- **Identifiant Android** `io.github.lolippie.makros` : définitif après la première distribution.
- **Avertissement** : les calculs sont des estimations, pas un avis médical.
