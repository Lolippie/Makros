# Front : à faire

Écrans et flux à brancher sur le back déjà prêt (services de `packages/application`). Écrans faits (31 décembre 2026) : ouverture, accueil, menu, Plats, Aliments. Le back est prêt ; pour la suite, l'écran de séance est conseillé en premier. Charte visuelle retenue : B4 « Bandes » (`docs/front/propositions-charte-2.html`). Détails et décisions dans `AUDIT.md` (section indiquée).

## Cibles et planning

- [ ] **Planning sportif (F7)** : saisie des séances par jour, copie d'une semaine (`PlanningService.copyWeek`). En cas de `WeekNotEmptyException`, demander « Remplacer les jours à venir ? » puis relancer avec `replace: true`. (§ 22)
- [ ] **Recalcul des cibles** : après la copie, afficher le résultat de `WeekCopy.targets`. Sans profil, objectif ou pesée (`skipped`), dire ce qui manque. (§ 23)
- [ ] **Recalcul proposé** : après un changement de profil (`ProfileUpdate.shouldSuggestRecalculation`) ou quand `TargetService.shouldSuggestRecalculation` est vrai, proposer « Recalculer mes cibles ? » ; si oui, `TargetService.recalculate`. (§ 20, 23)
- [ ] **Transition** : proposer la transition (`TargetService.proposeTransition`) après un recalcul, un changement d'objectif ou sur demande ; montrer le départ (apport réel ou ancienne cible), la cible et le rythme (100 kcal par semaine) ; si l'utilisateur confirme, `startTransition`. Pour baisser les calories (`lowering`), la présenter comme facultative ; signaler un départ relevé au plancher (`raisedToMinimum`). (§ 24, 26)
- [ ] **Jours invalides (A2)** : afficher et expliquer les jours dont la cible est insuffisante.
- [ ] **Garde-fous** : politique de confidentialité avant l'inscription (lien `privacyPolicyUrl`, `ConsentService.needsPrivacyPolicy`, `acceptPrivacyPolicy` avec l'identifiant local, puis `SyncEngine.adoptLocalData` ; gérer `PrivacyPolicyNotAcceptedException` à la synchronisation) ; avertissement médical dès l'accueil, avant toute cible (`ConsentService.needsMedicalDisclaimer`, `acceptMedicalDisclaimer`, texte `medicalDisclaimerText` ; message si `skipped == disclaimerNotAccepted`) ; information avant le premier appel à chaque IA (`needsAiNotice`, `acceptAiNotice`, `aiDataNoticeText`, `AiConsentStore` dans le coffre sécurisé ; gérer `AiConsentRequiredException`) ; question grossesse ou allaitement dans le profil (`pregnantOrBreastfeeding`, conseil de voir un professionnel) ; message si `skipped == underage` (18 ans et plus) ; expliquer quand la cible est relevée au plancher (`floorApplied`) ou le déficit bloqué (`deficitBlocked`). (§ 26)
- [ ] **Dépense mesurée** : afficher la dépense mesurée et la correction appliquée (`TargetRecalculation.measured`, `maintenanceCorrectionKcal`), et ce qui manque sinon (14 jours saisis complets, 8 pesées sur 14 jours). (§ 26)
- [ ] **Diet break** : en sèche, afficher le constat (`TargetService.proposeDietBreak` : période, évolution du poids en kg/semaine, pesées) puis proposer 10 jours au maintien (`startDietBreak`), en expliquant que la sèche reprend ensuite. Signaler les semaines concernées (`usesDietBreak`). Pas de transition proposée pendant un diet break (`skipped == dietBreak`). (§ 26, § 28)
- [ ] **Suivi des charges** : saisie rapide d'une séance (exercices, séries : répétitions, charge, RPE facultatif), en proposant la dernière performance de l'exercice ; rattachement facultatif à la séance prévue du jour. Courbe de la meilleure charge par exercice (`StrengthService.progress`). Constat de stagnation (`stalls`) formulé sans jugement, avec les pistes (`hints`) ; en sèche, dire que garder ses charges est déjà une réussite. (§ 27)
- [ ] **Import Garmin** : choisir un fichier `.fit` (ou le `.zip` de Garmin, à décompresser), montrer l'aperçu (`FitImportService.preview`), faire corriger les séries signalées (`warnings`), prévenir si la séance existe déjà (`existing`) : la réimporter efface ses corrections, puis `StrengthService.logWorkout`. (§ 34)
- [ ] **Séance en direct** : saisie série par série (`StrengthService.logSet`, `removeSet`). Pour chaque exercice, montrer seulement la dernière séance (charge, séries, répétitions) et le plus lourd du mois avec ses répétitions (`overview`), sans objectif. Chrono de repos (`RestTimer`) avec pause, ±15 s et notification à `endsAt`. (§ 35)
- [ ] **Courbe par exercice** (`StrengthService.curve`) : répétitions affichées à côté de la charge, choix de la courbe et de la période. Réglages généraux et par exercice (`ExerciseSettingsRepository`) : repos, période du plus lourd, courbe. (§ 35)
- [ ] **Renommer ou fusionner un exercice** (`StrengthService.renameExercise`) : si le nouveau nom existe déjà, demander confirmation, car la fusion est définitive. Les imports Garmin suivants reprennent le nouveau nom ; `ExerciseSettingsRepository.forgetRename` annule ce remplacement. (§ 36)

## Suivi

- [ ] **Tableau de bord (BODY-07)** : périodes 7, 30, 90 jours (`DashboardService.build`). Mettre en avant les moyennes de la période plutôt que le jour ; présenter la série sans culpabiliser (pas de « série perdue » rouge) ; afficher les fibres face au repère de 30 g (`fiberGoalReached`, inconnu si des étiquettes manquent). (§ 21, 26)
- [ ] **Repères secondaires du tableau de bord** (`Dashboard.secondary`) : sel, sucres, graisses saturées et fibres en moyenne par jour, face au repère, sans couleur d'alerte ni jugement (un constat). Afficher la part des calories couverte ; sans moyenne sous 80 %, dire que les étiquettes manquent. Sucres sans repère (sucres totaux). (§ 31)
- [ ] **Projection du poids (NUT-07)** : date estimée et fourchette (`ProgressService.weightProjection`), présentée comme une estimation (la perte ralentit avec le temps), avertissement si le rythme de perte est trop rapide. **Rappel obligatoire à côté** : valeur supposée et indicative, ce n’est en aucun cas un objectif de perte à tenir ; ne jamais la présenter comme un retard ou un échec (pas de rouge, pas de « en retard »), le poids varie naturellement d’un jour à l’autre. (§ 22)
- [ ] **Corps** : masse musculaire (% ou kg), mensurations, profil. (§ 20)

## Repas

- [ ] **Semaine de repas par l'IA** : écrans de génération, coffre sécurisé pour la clé, information RGPD avant le premier appel (voir `docs/taches-importantes`). (§ 16)
- [ ] **Courses** : génération de la liste, cases cochées, rangement dans le garde-manger ; article indisponible → alternatives (`ShoppingAlternativesService`), recherche en ligne à la demande, et afficher les repas prévus modifiés ou laissés tels quels (recettes, portions inconnues), avec l'écart de calories (`caloriesDeltaKcal`). (§ 17, 25, 26)
- [ ] **Favoris et saisie rapide** : suggestions, recherche, réutilisation d'un repas. (§ 18)
- [ ] **Repas prévus, garde-manger, recettes faisables.** (§ 13 à 15)

## Compte

- [ ] **RGPD (F12)** : export (enregistrer ou partager le fichier, synchroniser avant) et suppression du compte avec double confirmation. (§ 12)
- [x] **Connexion** (31 décembre 2026) : maquette `docs/front/maquette-connexion.html`, premier écran Forêt, code dans `lib/src/account`. Google toujours proposé, e-mail seulement si `emailSignInEnabled`, codes à 6 chiffres. Données locales rattachées au compte ; synchronisation à la connexion, 5 s après une saisie, à l'ouverture et à la fermeture. Déconnexion depuis le menu : envoi, puis téléphone vidé, avec avertissement si l'envoi échoue. Un téléphone ne garde qu'un compte à la fois. (§ 33)
- [ ] **Connexion sur le Web** : parcours à part, à maquetter. Le Web est en consultation seule : compte obligatoire, pas de « Continuer sans compte », pas de rattachement de données locales, bouton Google propre au Web. Vérifier la page `web/confidentialite.html` (session du navigateur) quand il sera codé.
- [ ] **Feuille « Tes données »** : nouveau texte plus rassurant dans la maquette, à valider puis à reprendre dans `policy_sheet.dart`. Quand l'export et la suppression existeront dans l'app, le dire à la place de l'adresse de support.
- [ ] **Accord IA** : `consentServiceProvider` utilise un stockage en mémoire ; le passer dans le coffre sécurisé avec les écrans IA.
- [ ] **Sécurité de l'app** (§ 32) : identifiants créés en UUID v4 aléatoires ; clés IA dans le coffre sécurisé (`flutter_secure_storage`), jamais dans la base ni les journaux ; fait : UUID v4 et Android `android:allowBackup="false"`, pour que la base locale (données de santé) ne parte pas dans la sauvegarde Google.

## Navigation et accueil

Maquette : `docs/front/maquette-accueil.html` (validée le 31 décembre 2026).

- [x] **Menu burger** à quatre catégories, sans barre en bas : Nourriture (aujourd'hui, plats, aliments, semaine de repas, garde-manger, courses), Sport (planning, séances, progression), Suivi (tableau de bord, poids et mensurations), Compte (profil et objectifs, réglages et confidentialité). Tout nouvel écran se range dans une catégorie.
- [x] **Ajout rapide** : bouton rond en bas à droite de l'accueil, trois raccourcis en arc de cercle autour du + (scanner un produit, ajouter un aliment, ajouter un plat) ; ouvert, il bloque les touches sur le contenu derrière.
- [x] **Cartes retournables** (`flutter_flip_card`) : la carte des calories, et chaque entrée d'un repas du jour, aliment seul ou plat (la carte du repas, elle, reste fixe). Au dos : les macros, le contenu si c'est un plat, un crayon et une poubelle en haut à droite, avec annulation. Un repas vide propose « Ajouter ».
- [x] **Crayon** : sur un aliment seul, il change la quantité ; sur un plat, il ouvre la modification complète de la copie du jour (quantités, ajout, retrait d'aliments). Le plat enregistré ne change jamais ; la copie est marquée « modifié ». L'ajout ouvre une liste à cocher (plusieurs aliments à la fois, recherche, onglets Tous et Favoris), puis revient aux quantités.
- [x] **Plats et Aliments** : deux écrans séparés, avec une recherche dans chacun. Plats : une carte par plat, non retournable, avec macros, ingrédients et quantités, sans favoris. Aliments a deux listes, Tous et Favoris. Retirer un favori ne supprime pas l'aliment.
- [x] **Glissement** (`flutter_slidable`) : seulement sur les listes de plats et d'aliments, jamais sur l'accueil.
- [ ] **Scanner** : le raccourci affiche « bientôt » ; il faut un package caméra (`mobile_scanner`, à confirmer), puis `OpenFoodFactsService`.
- [ ] **Modifier un plat ou un aliment enregistré** : on peut seulement les créer et les supprimer.
- [ ] **Autres entrées du menu** : elles affichent « Cet écran arrive bientôt ». Sans profil, l'accueil dit « sans objectif » et n'invente aucune cible.
