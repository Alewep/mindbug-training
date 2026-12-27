# Architecture — V0.11.4

Flutter Android · Dart pur · sans serveur requis pour jouer.

## Organisation

```mermaid
flowchart TD
    A["Catalogue + rotations JSON"] --> B["DataStore"]
    B --> C["Moteur Dart"]
    C --> D["Plateau Flutter"]
    C --> E["GameObservation"]
    E --> F["Recherche IA / isolate"]
    G["Modèles embarqués"] --> F
    F --> D
    E --> H["Revue"]
    F --> H
```

| Dossier | Rôle |
|---|---|
| `data/cards/` | Catalogue, alias historiques |
| `data/rotations/` | Rotations indépendantes |
| `lib/data/` | Validation, cache, langue |
| `lib/engine/` | Règles et décisions |
| `lib/ai/search/` | Recherche Minimax, ISMCTS, Q et analyse |
| `lib/ai/evaluation/` | Heuristique, encodage et MLP |
| `lib/ai/registry/` | Sélection des modèles embarqués |
| `lib/features/battle/` | Configuration et combat |
| `lib/features/analysis/` | Revue et classification |
| `assets/models/` | Poids et métriques |
| `research/` | Entraînement, générations, expériences et provenance |
| `tool/lab/` | Entrées historiques compatibles |

## Données

| Élément | Format |
|---|---|
| Catalogue | IDs anglais stables, noms/effets FR et EN |
| Rotation | Quantités par ID, révision, indicateur de complétude |
| Manifeste | Schéma 2, parties compatibles avec APK ≥ 0.10.4 |
| Cache | Dernière version valide hors ligne |
| Compatibilité IA | Révision, rotation et quantités identiques |

- Ne pas supposer la composition officielle.
- Refuser les effets non implémentés.
- Figer les données pour la partie ; import/export des rotations.
- SHA-256, validation avant remplacement ; aucun secret dans Git.

## Moteur

```mermaid
flowchart TD
    A["Action légale"] --> B["File de tâches"]
    B --> C{"Décision nécessaire ?"}
    C -->|Oui| D["Acteur choisit"]
    D --> B
    C -->|Non| E["Résolution automatique"]
    E --> F{"Tour stable ou partie finie ?"}
    F -->|Non| B
    F -->|Oui| G["État suivant"]
```

- `Game` mutable ; `after` et `afterLegal` produisent une copie.
- Carte et instance séparées ; contrôleur, octonite, effets et états.
- Acteur distinct du joueur actif (Mindbug, blocage).
- RNG reproductible et événements publics ; simulation sans journal ni animations.

## Recherche

| Mode | Informations | Méthode |
|---|---|---|
| Aléatoire | Observation | Coup légal uniforme |
| Minimax | Position complète | Alpha-bêta + transpositions |
| Échantillonné | Observation | Deux mondes, alpha-bêta, approfondissement |
| ISMCTS | Observation | Échantillonnage à la racine, 600 simulations max |

- Une profondeur = une décision.
- `GameObservation` masque les identités cachées réelles.
- ISMCTS expérimental : pas de redéterminisation aux nœuds adverses.
- IS-v1 (rollout) reste la version du dispatch ; IS-v2 (feuilles évaluées directement) est disponible dans le laboratoire sans modifier le mode de jeu actuel.
- Évaluation heuristique ou réseau compatible ; calcul dans un isolate annulable.
- Tables de transposition exactes et buffers neuronaux réutilisés.

### Quiescence

```mermaid
flowchart TD
    A["P0"] --> B{"Tour stable ou partie finie ?"}
    B -->|Oui| C["Évaluation"]
    B -->|Non| D["Explorer les choix intermédiaires"]
    D --> E{"Budget dépassé ?"}
    E -->|Non| B
    E -->|Oui| F["Rejeter l'itération"]
```

| Limite | Valeur |
|---|---|
| Extension par branche | 64 décisions |
| Nœuds | 1 million |
| Temps | Budget configuré |

- Mindbug, octonite, effets Jouer/Détruit, Rapide, Chasseur, Furie, blocage et ciblages.
- Pas de nouvel acte de tour à P0.
- Dernière profondeur terminée conservée ; coup légal de secours si P0.
- ISMCTS : prolongation du dernier état avant comptabilisation du rollout.
- Active pour `SearchRequest` et `AnalysisRequest` ; appels historiques du laboratoire inchangés.

## Analyse et revue

| Fonction | Paramètre |
|---|---|
| Activation | Avant la partie uniquement, défaut désactivé |
| Comparaison | Toutes les actions, quatre mondes identiques, horizon commun |
| Conseils | Gain par rapport à l'indice statique de départ |
| Revue | Toutes les décisions non forcées du joueur |
| Calcul manquant | P5 max, 2 s max ; adversaire aléatoire : P4 |
| Conservation | Mémoire de la partie, sans historique persistant |

| Classe | Perte estimée au meilleur |
|---|---|
| Brillant | Critère tactique spécifique ci-dessous |
| Meilleur | ≤ 0,5 pt |
| Bon | > 0,5 et < 5 pts |
| Erreur | 5 à < 20 pts |
| Gaffe | ≥ 20 pts |

**Brillant :** meilleur coup, réseau neuronal, P≥3, ≥4 mondes, indice initial ≤85 %, gain ≥8 pts, avance ≥10 pts sur toutes les alternatives et alternative préférée à P1 d'au moins 5 pts.

- Critères expérimentaux, non propriétaires de Chess.com.
- Le score n'est pas une preuve de victoire ni une probabilité calibrée.
- Pas de classement partiel si aucune profondeur stabilisée n'est terminée.
- Futur solveur : vérifier toutes les réponses avant d'affirmer une victoire forcée.

## Livraison

```mermaid
flowchart LR
    A["Commit"] --> B["Analyse + tests"]
    B --> C["APK AOT"]
    C --> D["Artefact de test"]
    C --> E["Release si signature configurée"]
```

Voir [Mises à jour](../UPDATES.md).
