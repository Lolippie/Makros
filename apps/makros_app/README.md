# makros_app

Application Flutter de Makros : suivi nutritionnel et sportif. Version complète sur Android, consultation seule sur le Web.

**État (31 décembre 2026) :** ouverture, connexion facultative et synchronisation, accueil, menu, Plats et Aliments (Android). Le Web affiche un message d'attente. Le back est prêt dans `packages/` ; les écrans restants sont listés dans [`docs/front/a-faire.md`](../../docs/front/a-faire.md).

## Lancer

1. À la racine du dépôt : `flutter pub get`.
2. Copier `config/supabase.example.json` en `config/supabase.json` (ignoré par Git) et le remplir. Voir [`docs/SUPABASE.md`](../../docs/SUPABASE.md).
3. Ici : `flutter run --dart-define-from-file=config/supabase.json`.

## Vérifier

```bash
flutter analyze
flutter test
```

Publication : [`docs/DEPLOIEMENT.md`](../../docs/DEPLOIEMENT.md).
