# Mindbug Training

Application Android non officielle d'entraînement à Mindbug, jouable hors ligne.

| Version | Catalogue | IA |
|---|---|---|
| **0.11.3** | 32 créatures / 46 exemplaires | G1 + G2 |

[APK de test](https://github.com/Alewep/mindbug-training/actions/runs/51977531093/artifacts/17922958513) · [Releases](https://github.com/Alewep/mindbug-training/releases) · [Mises à jour](UPDATES.md)

## Fonctionnalités

| Disponible | Description |
|---|---|
| Catalogue et rotations | Recherche, import/export JSON, FR/EN |
| Combat | Local ou contre l'IA, plateau compact, animations et sons |
| IA configurable | Réseau, profondeur, temps maximal |
| Mode analyse | Conseils activables avant la partie |
| Revue | Coup par coup, cinq catégories, alternatives |

## IA embarquée

| Paramètre | Valeur |
|---|---|
| Évaluations | H, MLP-G1-S/L, MLP-G2-S/L (après promotion des poids) |
| Entraînement | 100 000 parties terminées |
| Modes | Aléatoire, Minimax, Minimax échantillonné, ISMCTS |
| Profondeur | 1–25 décisions (ISMCTS : 2–25) |
| Budget | 1–60 s |
| Défaut | MLP-G2-S si disponible, P5, 2 s |
| Quiescence | Interrupteur avant partie ; désactivée par défaut |

```mermaid
flowchart TD
    A["Position observable"] --> B["Échantillonnage des cartes cachées"]
    B --> C["Recherche des actions légales"]
    C --> D{"Action en cours à P0 ?"}
    D -->|Oui| E["Quiescence"]
    D -->|Non| F["Évaluation"]
    E --> F
    F --> G["Meilleur coup / conseils"]
```

Schéma de la recherche échantillonnée ; le Minimax complet dispose de toute la position.

## Documentation

| Document | Contenu |
|---|---|
| [Architecture](ARCHITECTURE.md) | Moteur, données, recherche et revue |
| [Design](DESIGN.md) | Cartes, pictogrammes et plateau |
| [Roadmap](ROADMAP.md) | Versions et prochaines étapes |
| [Mises à jour](UPDATES.md) | Signature, installation et publication |
| [Laboratoire IA](tool/lab/README.md) | Entraînement et métriques |
| [Résultats expérimentaux](RESULTS.md) | Benchmarks et tournois |
| [Étude quiescence](tool/QUIESCENCE_STUDY.md) | Protocole contrôlé de 4 000 parties |

## Limites

- Rotation observée révision 4 : composition officielle non confirmée.
- 32 mécaniques implémentées ; interactions à confronter à Mindbug Online.
- Traductions anglaises provisoires.
- Estimations de victoire non calibrées ; revue conservée en mémoire uniquement.
- Signature permanente nécessaire pour les mises à jour successives. Les APK de test ne la garantissent pas.
