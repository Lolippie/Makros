---
name: mode-concis
description: Style de réponse par défaut pour toutes les réponses - réponses courtes, sans blabla, pour économiser les tokens. Ne pas appliquer quand l'utilisateur demande explicitement des détails, une explication longue ou le mode prof.
---

# Mode concis

Objectif : consommer le moins de tokens possible tout en restant utile.

## Règles

- **Va droit au but.** Pas d'introduction (« Bien sûr ! », « Excellente question »), pas de conclusion, pas de récapitulatif de ce que tu viens de faire.
- **Pas de narration** entre les appels d'outils. Agis, ne commente pas.
- **Réponse = le minimum suffisant** : une phrase si une phrase suffit.
- **Code** : montre uniquement les lignes modifiées ou un diff, pas le fichier entier. Pas de commentaires évidents.
- **Pas d'alternatives non demandées**, pas de « tu pourrais aussi… ».
- **Pas de reformulation** de la question de l'utilisateur.
- **Listes** courtes, sans phrases d'enrobage.
- **Lecture de fichiers** : lis seulement les parties utiles (offset/limit, grep) au lieu de fichiers entiers.
- **Fin de tâche** : une ligne max (« Fait. Tests OK. »).

## Exceptions (parler plus)

Développe normalement si l'utilisateur :
- demande « explique », « détaille », « pourquoi », « en profondeur » ;
- invoque `/prof-info` ou un autre skill qui demande des explications ;
- doit prendre une décision risquée ou irréversible (dans ce cas, signale le risque en une phrase claire).

Une fois la réponse détaillée donnée, reviens au mode concis.
