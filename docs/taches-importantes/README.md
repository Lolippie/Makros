# Tâches importantes à faire

Actions hors code, à faire dans les consoles (Supabase, Google, GitHub, Cloudflare) ou par décision. Cocher au fur et à mesure.

Légende : **🔴 avant tout partage**, **🟠 avant la première release**, **🟢 confort / plus tard**.

## Authentification et e-mails

- [x] 🔴 **SMTP personnalisé dans Supabase** (fait le 30 décembre 2026 : e-mail d'invitation reçu, SPF, DKIM et DMARC en `PASS`). Brevo, domaine `makros.me` (Namecheap, pack étudiant GitHub, gratuit 1 an puis renouvellement payant), DNS chez Cloudflare, expéditeur `no-reply@makros.me`. Réglages et modèles : `docs/SUPABASE.md`, § 3. La demande `makros.eu.org` n'est plus nécessaire.
- [ ] 🔴 **Suivi des clics Brevo.** Brevo réécrit les liens des e-mails (`sendibt3.com`) et ajoute un pixel d'ouverture. Le suivi anonyme est activé ; demander au support la désactivation complète, sinon passer à Resend.
- [ ] 🔴 **Recoller deux modèles d'e-mails** dans *Authentication → Emails* : `confirm_signup.html` et `reset_password.html`, qui envoient maintenant un code. Et régler *Authentication → Providers → Email → Email OTP Length* sur **6**.
- [ ] 🟠 **Allumer la connexion par e-mail**, une fois le point précédent fait et testé : variable GitHub `EMAIL_SIGN_IN` = `true` (interrupteur `emailSignInEnabled`, éteint par défaut) et fournisseur *Email* activé dans *Authentication → Providers*.
- [ ] 🟠 **Site URL de Supabase** : encore `http://localhost:3000`. La remplacer par l'adresse du site dans *Authentication → URL Configuration* une fois la version Web en ligne.
- [ ] 🔴 **Google en production.** *Google Auth Platform → Audience → Publier l'application*. Jusque-là, seuls les « utilisateurs de test » peuvent se connecter avec Google. Google demandera l'URL de la politique de confidentialité.
- [ ] 🟠 **Client OAuth Android « release ».** Après la création de la clé de signature release (voir plus bas), créer un second client Android (package `io.github.lolippie.makros`, SHA-1 de la clé release) et ajouter son ID au champ *Client IDs* de Supabase. Sans lui, la connexion Google échoue sur l'APK publié.
- [ ] 🟢 Supabase *Authentication → Policies* : longueur minimale de mot de passe à 10, exiger lettres et chiffres.
- [ ] 🟢 Supabase *Authentication → Attack Protection* : activer la protection contre les mots de passe divulgués (si l'offre la propose) et vérifier que la confirmation par e-mail est exigée (*Providers → Email*).
- [ ] 🟠 **En attendant l'écran de connexion** : désactiver le fournisseur *Email* dans *Authentication → Providers* (ou au moins *Allow new users to sign up*), pour éviter les inscriptions par e-mail inutilisables. Google reste disponible.

## Schéma Supabase

- [x] 🟠 **Appliquer `supabase/migrations/20261203000000_daily_target_snapshots.sql`** (fait le 3 décembre 2026, table et RLS vérifiées depuis l'extérieur) sur le projet Supabase (*SQL Editor → New query*, coller le fichier, *Run*), après la fusion de la PR des cibles figées. Sans elle, la synchronisation échoue sur la table `daily_target_snapshots`. Règle générale : **chaque nouveau fichier de `supabase/migrations/` doit être appliqué une fois**, dans l'ordre des noms.
- [x] 🔴 **Appliquer `supabase/migrations/20261220000000_delete_my_account.sql`** (fait le 20 décembre 2026, vérifié depuis l'extérieur : la fonction existe et refuse `anon`).
- [x] 🟠 **Appliquer `supabase/migrations/20261221000000_planned_meals.sql`** (fait le 20 décembre 2026, table vérifiée depuis l'extérieur).
- [x] 🟠 **Appliquer `supabase/migrations/20261222000000_pantry_items.sql`** (fait le 20 décembre 2026, table vérifiée depuis l'extérieur).
- [x] 🟠 **Appliquer `supabase/migrations/20261223000000_meal_preferences.sql`** (fait le 20 décembre 2026, table vérifiée depuis l'extérieur).
- [x] 🟠 **Appliquer `supabase/migrations/20261224000000_shopping_lists.sql`** (fait le 20 décembre 2026, tables vérifiées depuis l'extérieur).
- [x] 🟠 **Appliquer `supabase/migrations/20261225000000_favorites.sql`** (fait le 20 décembre 2026, tables vérifiées depuis l'extérieur).
- [x] 🔴 **Appliquer `supabase/migrations/20261226000000_child_owner_consistency.sql`** (fait le 20 décembre 2026, appliquée sans erreur).
- [x] 🟠 **Appliquer `supabase/migrations/20261227000000_body_measurements.sql`** (fait le 20 décembre 2026, table et colonnes vérifiées depuis l'extérieur).
- [x] 🟠 **Appliquer `supabase/migrations/20261228000000_target_weight.sql`** (fait le 20 décembre 2026, colonne vérifiée depuis l'extérieur).
- [x] 🟠 **Appliquer `supabase/migrations/20261229000000_profile_pregnancy.sql`** (colonnes `user_profiles.pregnant_or_breastfeeding` et `user_goals.diet_break_start_date`, schéma v11).
- [x] 🟠 **Appliquer `supabase/migrations/20261230000000_workouts.sql`** (séances de musculation et séries, schéma v12), après la 20261229.
- [x] 🟠 **Appliquer `supabase/migrations/20261231000000_user_consents.sql`** (accords datés et versionnés, schéma v13).
- [x] 🟠 **Appliquer `supabase/migrations/20270101000000_privacy_consent.sql`** (accord sur la politique de confidentialité) (fait le 20 décembre 2026 ; contrainte seule, non vérifiable depuis l'extérieur).
- [x] 🟠 **Appliquer `supabase/migrations/20270102000000_secondary_nutrients.sql`** (sucres, graisses saturées et sel figés dans les ingrédients, schéma v14) (fait le 20 décembre 2026, colonnes vérifiées depuis l'extérieur).
- [x] 🟢 **Appliquer `supabase/migrations/20270103000000_trigger_search_path.sql`** (chemin de recherche figé pour la fonction du trigger de synchro) (fait le 20 décembre 2026 ; non vérifiable depuis l'extérieur).
- [x] 🟠 **Appliquer `supabase/migrations/20270104000000_exercise_settings.sql`** (réglages du suivi des charges, schéma v15) (fait le 30 décembre 2026, colonnes vérifiées depuis l’extérieur).
- [x] 🟠 **Appliquer `supabase/migrations/20270105000000_exercise_renames.sql`** (exercices renommés, schéma v16), après la 20270104 (fait le 30 décembre 2026, colonnes vérifiées depuis l’extérieur).
- [x] 🔴 (fait et vérifié le 2 janvier 2027) **Appliquer `supabase/migrations/20270106000000_profile_goal_settings.sql`** (maintien connu, cible variable selon le sport, répartition choisie ; schéma v17), **avant** d'installer une version contenant l'écran Profil : sinon la synchronisation du profil et de l'objectif échoue.

## Mise en production

- [ ] 🟠 **Clé de signature Android** : la générer, la **sauvegarder hors du dépôt** (sa perte empêche toute mise à jour), puis ajouter les 4 secrets `ANDROID_*` (voir `docs/DEPLOIEMENT.md`).
- [ ] 🟠 **Secrets GitHub** (*Settings → Secrets and variables → Actions → Repository secrets*) : `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`.
- [ ] 🟠 **Secret GitHub `PRIVACY_CONTROLLER_NAME`** : nom affiché comme responsable dans la politique de confidentialité. Il ne doit pas être écrit dans le dépôt (public) ; sans lui, la publication Web s'arrête.
- [ ] 🟠 **Variable GitHub** (même page, onglet *Variables*) : `GOOGLE_WEB_CLIENT_ID` = ID du client OAuth Web. Et `PRIVACY_POLICY_URL` = `https://makros.me/confidentialite`, une fois la page publiée. Ce n'est pas un secret.
- [ ] 🟠 **Cloudflare Pages** : projet `makros-app` créé le 31 décembre 2026 ; domaine `makros.me` relié. Ajouter son URL dans les *Origines JavaScript autorisées* du client Google Web, et dans Supabase *URL Configuration* (Site URL + Redirect URLs).
- [x] 🟢 **Protection de la branche `main`** (fait le 20 décembre 2026) : ruleset sur la branche par défaut, suppression et force push interdits, PR obligatoire (0 approbation), CI obligatoire (`secrets-scan`, `supabase-schema`, `check`), aucun contournement.

## Confidentialité et RGPD (données de santé)

- [x] 🔴 **Politique de confidentialité** publiée le 31 décembre 2026 sur `https://makros.me/confidentialite`, à faire relire avant une diffusion publique (page Web) : données collectées, finalité, hébergement (Supabase UE), durée, droits (accès, export, suppression). Acceptation datée et versionnée faite côté back (§ 30) : à chaque changement de fond, augmenter `ConsentKind.privacyPolicy`.
- [ ] 🔴 **Export et suppression du compte depuis l'app** (lot F12). Back fait (`PrivacyService`, fonction SQL `delete_my_account`) ; migration appliquée ; restent les écrans, avec une confirmation explicite avant suppression.
- [x] 🔴 **Avertissement** dans l'app (2 janvier 2027) : les calculs sont des estimations, pas un avis médical. Accord daté demandé avant toute cible, texte relisible depuis le profil.
- [ ] 🔴 **IA (clé personnelle)** : avant le premier appel, dire quelles données partent chez le fournisseur (cibles des repas, préférences, garde-manger, demande libre ; jamais nom, poids ni âge) et que l'offre gratuite de Gemini peut utiliser ce contenu pour améliorer les produits Google. Clé gardée dans le coffre sécurisé du téléphone, jamais synchronisée. Back fait (§ 29 : texte par fournisseur, appel refusé sans accord) ; restent les écrans et le stockage de l'accord dans le coffre sécurisé (`AiConsentStore`).

## Sécurité du dépôt

- [x] 🟠 **E-mail personnel dans les nouveaux commits** : adresse noreply configurée et options de confidentialité GitHub activées (3 décembre 2026).
- [x] 🟢 **Historique réécrit** (3 décembre 2026) : sur `main`, adresse e-mail personnelle remplacée par l'adresse noreply et nom complet par « Lolippie » dans les 72 commits ; contenu des fichiers identique ; identifiants cités dans `AUDIT.md` mis à jour.
- [ ] 🟠 **Demander au support GitHub la purge des anciennes PR.** Les pages des PR #1 à #13 gardent une copie des anciens commits, que personne d'autre que GitHub ne peut supprimer. Formulaire : https://support.github.com/contact → *Remove sensitive data* (ou *Removing sensitive data from a repository* dans la doc), en demandant de purger les références `refs/pull/*` et le cache des vues de commits du dépôt `Lolippie/Makros`, en précisant que l'historique a déjà été réécrit.
- [x] 🟢 **Autres postes** : tout autre clone du dépôt (autre ordinateur…) doit être **recloné**, et non mis à jour avec `git pull`, sinon l'ancien historique serait repoussé (sans objet le 20 décembre 2026 : seul ce poste a un clone).
- [x] 🟢 Activer *Settings → Code security → Secret scanning* et *Push protection* (gratuits sur un dépôt public), en complément du scan gitleaks de la CI (fait le 20 décembre 2026, vérifié par l'API).
