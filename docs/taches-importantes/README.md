# Tâches importantes à faire

Actions hors code, à faire dans les consoles (Supabase, Google, GitHub, Cloudflare) ou par décision. Cocher au fur et à mesure.

Légende : **🔴 avant tout partage**, **🟠 avant la première release**, **🟢 confort / plus tard**.

## Authentification et e-mails

- [ ] 🔴 **SMTP personnalisé dans Supabase.** L'envoi intégré est limité à quelques e-mails par heure (confirmation d'inscription, mot de passe oublié). Créer un compte gratuit Brevo ou Resend, puis le brancher dans *Supabase → Authentication → Emails → SMTP Settings*. Ensuite, remonter la limite dans *Authentication → Rate Limits*.
- [ ] 🔴 **Google en production.** *Google Auth Platform → Audience → Publier l'application*. Jusque-là, seuls les « utilisateurs de test » peuvent se connecter avec Google. Google demandera l'URL de la politique de confidentialité.
- [ ] 🟠 **Client OAuth Android « release ».** Après la création de la clé de signature release (voir plus bas), créer un second client Android (package `io.github.lolippie.makros`, SHA-1 de la clé release) et ajouter son ID au champ *Client IDs* de Supabase. Sans lui, la connexion Google échoue sur l'APK publié.
- [ ] 🟢 Supabase *Authentication → Policies* : longueur minimale de mot de passe à 10, exiger lettres et chiffres.

## Mise en production

- [ ] 🟠 **Clé de signature Android** : la générer, la **sauvegarder hors du dépôt** (sa perte empêche toute mise à jour), puis ajouter les 4 secrets `ANDROID_*` (voir `docs/DEPLOIEMENT.md`).
- [ ] 🟠 **Secrets GitHub** (*Settings → Secrets and variables → Actions → Repository secrets*) : `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`.
- [ ] 🟠 **Variable GitHub** (même page, onglet *Variables*) : `GOOGLE_WEB_CLIENT_ID` = ID du client OAuth Web. Ce n'est pas un secret.
- [ ] 🟠 **Cloudflare Pages** : créer le projet `makros`. Ajouter son URL dans les *Origines JavaScript autorisées* du client Google Web, et dans Supabase *URL Configuration* (Site URL + Redirect URLs).
- [ ] 🟢 **Protection de la branche `main`** : *Settings → Branches → Add rule* → exiger une PR et la réussite de la CI avant fusion.

## Confidentialité et RGPD (données de santé)

- [ ] 🔴 **Politique de confidentialité** publiée (page Web) : données collectées, finalité, hébergement (Supabase UE), durée, droits (accès, export, suppression).
- [ ] 🔴 **Export et suppression du compte depuis l'app** (lot F12). La suppression d'un utilisateur Supabase efface déjà toutes ses données (cascade).
- [ ] 🔴 **Avertissement** dans l'app : les calculs sont des estimations, pas un avis médical.

## Sécurité du dépôt

- [ ] 🟠 **E-mail personnel dans les commits.** 66 commits publics portent ton adresse Gmail. Pour les prochains : activer *GitHub → Settings → Emails → Keep my email addresses private* et *Block command line pushes that expose my email*, puis configurer Git avec l'adresse `165092098+Lolippie@users.noreply.github.com`. Les commits passés restent visibles, sauf réécriture de l'historique (déconseillée).
- [ ] 🟢 **Effacer l'adresse Gmail des anciens commits** (décision du 3 décembre 2026 : seulement quand c'est sans risque). Conditions : aucune PR ouverte et aucune branche en cours. Étapes : `git filter-repo --mailmap` sur un clone frais, force-push de toutes les branches, demande au support GitHub (« Removing sensitive data ») pour purger les références des PR fermées, qui gardent sinon les anciens commits, puis nouveau clone sur chaque poste.
- [ ] 🟢 Activer *Settings → Code security → Secret scanning* et *Push protection* (gratuits sur un dépôt public), en complément du scan gitleaks de la CI.
