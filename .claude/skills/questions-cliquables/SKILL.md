---
name: questions-cliquables
description: À utiliser chaque fois que tu dois poser une question à l'utilisateur (choix technique, clarification, validation, préférence). Pose-la sous forme d'options cliquables via l'outil AskUserQuestion plutôt qu'en texte libre.
---

# Questions cliquables

Quand tu as besoin d'une réponse de l'utilisateur, ne pose jamais la question en texte libre dans ta réponse. Utilise l'outil **AskUserQuestion** (charge-le avec ToolSearch s'il est différé).

## Règles

1. **Une question = un choix clair.** 1 à 4 questions par appel, la plus importante en premier.
2. **2 à 4 options par question**, mutuellement exclusives (sauf si plusieurs réponses sont possibles : active `multiSelect: true`).
3. **Labels courts** (1 à 5 mots), concrets, sans jargon inutile.
4. **Description d'une ligne** sous chaque option pour dire ce que ce choix implique (conséquence, coût, compromis).
5. **Option recommandée en premier**, suffixée par ` (Recommandé)`.
6. **Header** : un petit tag de 12 caractères max (ex. `Base de données`, `Style`, `Auth`).
7. **Aperçu visuel** : quand les options se comparent mieux en les voyant (code, structure de fichiers, mockup ASCII, config), remplis le champ `preview` avec un extrait court.
8. **Pas d'option « Autre »** : l'utilisateur peut toujours taper sa propre réponse.
9. **Question autonome** : l'utilisateur peut ne voir que la boîte de dialogue. Rappelle brièvement le contexte dans la question elle-même.

## Quand NE PAS demander

- La réponse se trouve dans le code, la doc ou la conversation : va la chercher.
- Il existe un choix par défaut évident et facile à annuler : fais-le et signale-le en une ligne.

## Exemple

```json
{
  "questions": [{
    "question": "Quelle base de données pour l'API de réservation ?",
    "header": "Base de données",
    "multiSelect": false,
    "options": [
      {"label": "PostgreSQL (Recommandé)", "description": "Relationnel, transactions solides, idéal pour les réservations"},
      {"label": "SQLite", "description": "Zéro config, parfait en local, limité en concurrence"},
      {"label": "MongoDB", "description": "Schéma souple, mais transactions plus complexes"}
    ]
  }]
}
```
