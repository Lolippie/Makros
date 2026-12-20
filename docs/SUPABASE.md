# Makros — Mise en place de Supabase

Supabase sert à la synchronisation du téléphone (hors ligne d'abord) et à la lecture de la version Web (consultation seule). Le compte reste **facultatif** : sans connexion, l'app fonctionne en local.

## 1. Créer le projet

1. Sur https://supabase.com, créer un projet (offre gratuite) dans une région européenne (données de santé : RGPD).
2. Noter dans **Project Settings → API** :
   - l'**URL** du projet (`https://xxxx.supabase.co`) ;
   - la clé **anon / publishable**. Elle est publique par conception : la sécurité repose sur la RLS.
   - **Ne jamais** utiliser ni copier la clé `service_role` dans l'app ou le dépôt.

## 2. Appliquer le schéma

Le schéma est dans `supabase/migrations/`. Il est vérifié par la CI sur un Postgres 16, y compris l'isolation entre utilisateurs.

Deux options :

- **Éditeur SQL** (le plus simple) : *SQL Editor → New query*, coller le contenu de `supabase/migrations/20261202000000_init.sql`, puis exécuter.
- **CLI Supabase** :
  ```bash
  npx supabase login
  npx supabase link --project-ref <ref-du-projet>
  npx supabase db push
  ```

Ne pas exécuter `supabase/tests/auth_stub.sql` sur Supabase : ce fichier sert uniquement à la CI.

Vérification : dans *Table Editor*, chaque table affiche « RLS enabled ».

## 3. Authentification

*Authentication → Providers* :

- **Email** : activé par défaut. Garder « Confirm email » activé.
- **Google** :
  1. Dans Google Cloud Console, créer des identifiants OAuth : un client **Web**, et un client **Android** (empreinte SHA-1 de la clé de signature, voir `DEPLOIEMENT.md`).
  2. Dans Supabase, activer Google et coller le *Client ID* et le *Client secret* du client Web.
  3. Ajouter dans *Authentication → URL Configuration* l'URL du site Web (Cloudflare Pages) et le schéma de redirection Android `io.github.lolippie.makros://login-callback`.

## 4. Configurer l'app

L'app lit sa configuration au build. Aucune clé n'est écrite dans le code. En local, copier `apps/makros_app/config/supabase.example.json` en `config/supabase.json` (ignoré par Git), le remplir, puis lancer `flutter run --dart-define-from-file=config/supabase.json`. Équivalent explicite :

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=<clé anon>
```

Pour les releases, ajouter dans GitHub (*Settings → Secrets and variables → Actions*) :

| Secret | Valeur |
|---|---|
| `SUPABASE_URL` | URL du projet |
| `SUPABASE_ANON_KEY` | Clé anon / publishable |

Variables (onglet *Variables*, non secrètes) : `GOOGLE_WEB_CLIENT_ID` ; `PRIVACY_POLICY_URL`, l'adresse de la page de la politique de confidentialité, montrée avant l'inscription ; `EMAIL_SIGN_IN` (`true` ou `false`, absente = `false`), qui affiche la connexion par e-mail. Ne la passer à `true` qu'une fois le SMTP personnalisé branché, et activer en même temps le fournisseur *Email* dans *Authentication → Providers* (le serveur reste la vraie barrière).

Le workflow `release.yml` les transmet aux builds Android et Web.

## Fonctionnement de la synchronisation

- Le téléphone écrit toujours dans sa base locale (Drift), puis `SyncEngine` tire les changements du serveur et pousse les siens.
- En cas de conflit, la dernière écriture gagne (`updated_at`). Les marqueurs « objectif atteint » ne sont jamais perdus.
- Rien n'est envoyé tant que la politique de confidentialité (version actuelle) n'est pas acceptée : `SyncEngine` reçoit, puis refuse d'envoyer (`PrivacyPolicyNotAcceptedException`). Sur un nouvel appareil, la réception ramène l'accord donné ailleurs.
- Les suppressions sont logiques (`deleted_at`) pour se propager à tous les appareils.
- Le cache Open Food Facts reste local ; seuls les aliments personnels sont synchronisés.
- Supprimer un utilisateur supprime toutes ses données (cascade). Depuis l'app, l'utilisateur appelle la fonction `delete_my_account()` (security definer, limitée à son propre compte, refusée à `anon`) : aucune clé `service_role` n'est nécessaire. La base locale est ensuite entièrement effacée (lot F12).
