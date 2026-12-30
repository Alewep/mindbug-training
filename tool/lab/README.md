# Laboratoire IA

**Nouvelles générations : [registre, protocole commun et tournoi](generations/README.md).** Les sections ci-dessous décrivent la chaîne historique Neural Eval V4, conservée pour la reproductibilité.

## Historique — Neural Eval V4

## Données

| Paramètre | Valeur |
|---|---:|
| Parties terminées | 100 000 |
| Positions | 1 597 553 |
| Cartes / exemplaires | 32 / 46 |
| Positions par partie | 16 maximum |
| Politique | Heuristique P2 |
| Mondes échantillonnés | 2 |
| Exploration aléatoire | 15 % |
| Limite par partie | 500 décisions |

- Partie interrompue : remplacée et comptabilisée.
- Séparation train/validation/test par partie entière.
- Identités cachées exclues ; nombres de cartes cachées inclus.

## Entrées du réseau

| Composante | Dimension |
|---|---:|
| Statistiques | 18 |
| Phases | 20 |
| Catégories et états des cartes | 544 |
| **Total** | **582** |

## Modèles embarqués

| | Petit | Profond |
|---|---:|---:|
| Architecture | 582 → 32 → 1 | 582 → 128 → 64 → 32 → 1 |
| Paramètres | 18 689 | 84 993 |
| Exactitude test | 72,69 % | 72,63 % |
| Log-loss test | 0,5231 | 0,5246 |

Optimisation : Adam, dropout, L2, arrêt anticipé.

## Chaîne de production

```mermaid
flowchart TD
    A["Smoke test : 50 parties"] --> B["100 000 parties"]
    B --> C["Encodage Dart commun"]
    C --> D["Entraîner les deux réseaux"]
    D --> E["Validation sur test"]
    E --> F["Tournoi : 8 × 200 parties"]
    F --> G["Artefact poids + rapports"]
    G --> H{"Compatibilité, log-loss et main inchangée ?"}
    H -->|Oui| I["Intégrer assets/models"]
    I --> J["flutter analyze + test"]
    J --> K["Commit puis workflow Android"]
    H -->|Non| L["Conserver seulement les artefacts"]
```

- Poids réels uniquement, intégration conditionnelle.
- Anciens modèles dans l'historique GitHub Actions.
- Tournoi de référence : 1 600 parties ; pas d'Elo officiel.
- Les appels directs historiques à `sampledDecision` conservent l'horizon sans Q.
- Prochain entraînement : à décider après l'étude quiescence.

[Résultats détaillés](../../RESULTS.md) · [Étude quiescence](../QUIESCENCE_STUDY.md)
