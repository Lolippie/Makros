# Front : à faire

Écrans et flux à brancher sur le back déjà prêt (services de `packages/application`). Aucun écran n'est commencé. Le back est prêt (30 décembre 2026) ; l'écran de séance est conseillé en premier. Charte visuelle retenue : B4 « Bandes » (`docs/front/propositions-charte-2.html`). Détails et décisions dans `AUDIT.md` (section indiquée).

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
- [ ] **Connexion** : Google toujours proposé ; la connexion par e-mail (inscription, mot de passe oublié) seulement si `emailSignInEnabled`. (§ 33)
- [ ] **Sécurité de l'app** (§ 32) : identifiants créés en UUID v4 aléatoires ; clés IA dans le coffre sécurisé (`flutter_secure_storage`), jamais dans la base ni les journaux ; Android `android:allowBackup="false"` (ou règles d'exclusion) pour que la base locale (données de santé) ne parte pas dans la sauvegarde Google.
