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

- **Éditeur SQL** (le plus simple) : *SQL Editor → New query*, coller le contenu de chaque fichier de `supabase/migrations/`, **dans l'ordre des noms**, et l'exécuter une seule fois. Les migrations déjà appliquées au projet en ligne sont cochées dans `docs/taches-importantes/README.md`.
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

- **Email** : activé par défaut. Garder « Confirm email » activé, et régler **Email OTP Length sur 6** : l'app attend un code à 6 chiffres.
- **Google** :
  1. Dans Google Cloud Console, créer des identifiants OAuth : un client **Web**, et un client **Android** (empreinte SHA-1 de la clé de signature, voir `DEPLOIEMENT.md`).
  2. Dans Supabase, activer Google et coller le *Client ID* et le *Client secret* du client Web.
  3. Ajouter dans *Authentication → URL Configuration* l'URL du site Web (Cloudflare Pages). L'app Android n'a besoin d'aucune redirection : Google passe par le sélecteur du téléphone, l'e-mail par un code.

### E-mails

*Authentication → Emails → SMTP Settings* : hôte `smtp-relay.brevo.com`, port `587`, expéditeur `no-reply@makros.me` (nom `Makros`), identifiant et clé SMTP pris dans Brevo (*SMTP & API → SMTP*). La clé ne va jamais dans le dépôt.

Dans Cloudflare, les enregistrements DNS de Brevo doivent rester en **DNS only** : avec le proxy, le domaine n'est plus authentifié. `support@makros.me` est redirigée par Cloudflare Email Routing.

Les modèles sont dans `supabase/templates/`. Ils ne sont pas déployés automatiquement : après une modification, recoller le fichier dans *Authentication → Emails*.

| Modèle Supabase | Fichier | Objet |
|---|---|---|
| Confirm signup | `confirm_signup.html` | Confirme ton adresse e-mail |
| Invite user | `invite.html` | Ton invitation à rejoindre Makros |
| Magic link | `magic_link.html` | Ton lien de connexion à Makros |
| Change email address | `email_change.html` | Confirme ta nouvelle adresse e-mail |
| Reset password | `reset_password.html` | Réinitialise ton mot de passe Makros |
| Reauthentication | `reauthentication.html` | Ton code de vérification Makros |
| Password changed | `password_changed.html` | Ton mot de passe Makros a été modifié |
| Email address changed | `email_changed.html` | Ton adresse e-mail Makros a été modifiée |
| Sign-in method linked | `identity_linked.html` | Nouvelle méthode de connexion à ton compte Makros |
| Sign-in method removed | `identity_unlinked.html` | Méthode de connexion retirée de ton compte Makros |

- `email_change.html` demande la confirmation aux deux adresses : garder *Secure email change* activé.
- `confirm_signup.html` et `reset_password.html` contiennent un code (`{{ .Token }}`) à saisir dans l'app, pas de lien.
- Dans les autres modèles, le lien en clair sous le bouton n'est volontairement pas cliquable, pour que Brevo ne le réécrive pas.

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
- Si la même semaine ou le même jour a été planifié sur deux appareils, la version déjà sur le serveur est gardée et l'autre est abandonnée.
- Données saisies sans compte : `adoptLocalData` les rattache au compte à la connexion. Si le compte a déjà la même donnée en local, la plus récente est gardée.
- Rien n'est envoyé tant que la politique de confidentialité (version actuelle) n'est pas acceptée : `SyncEngine` reçoit, puis refuse d'envoyer (`PrivacyPolicyNotAcceptedException`). Sur un nouvel appareil, la réception ramène l'accord donné ailleurs.
- Les suppressions sont logiques (`deleted_at`) pour se propager à tous les appareils.
- Le cache Open Food Facts reste local ; seuls les aliments personnels sont synchronisés.
- Supprimer un utilisateur supprime toutes ses données (cascade). Depuis l'app, l'utilisateur appelle la fonction `delete_my_account()` (security definer, limitée à son propre compte, refusée à `anon`) : aucune clé `service_role` n'est nécessaire. La base locale est ensuite entièrement effacée (lot F12).

## Tester la synchronisation sur un Supabase local

`packages/data/test/supabase_local_test.dart` envoie puis relit toutes les tables sur un vrai Supabase, avec la RLS. Il est ignoré sans configuration et refuse toute adresse non locale. Il faut Docker et Node.

Dans un dossier temporaire, hors du dépôt :

1. `npx supabase init`, puis copier `supabase/migrations` du projet dans le dossier `supabase` créé.
2. `npx supabase start` : applique les migrations, puis affiche `API_URL` et `PUBLISHABLE_KEY`.
3. Depuis `packages/data`, avec `SUPABASE_LOCAL_URL` et `SUPABASE_LOCAL_KEY` définies : `dart test test/supabase_local_test.dart`.
4. `npx supabase stop --no-backup` pour tout effacer.
