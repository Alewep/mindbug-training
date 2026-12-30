# Lab — Mindbug AI

[Résultats](results/README.md) · [ERPV-Net](networks/ERPV-Net.md) · [Protocole](protocol.json) · [Registre](registry.json)

## Générations

| ID | Encodage | Réseau | Recherche | Parent | État |
|---|---|---|---|---|---|
| [MM-G1](generations/minimax/g1.json) | Agrégé 582 | MLP S/L | Minimax | H | Historique |
| [MM-G2](generations/minimax/g2.json) | Agrégé 582 | MLP S/L | Minimax | MM-G1 | Historique |
| [IS-G1](generations/ismcts/g1.json) | Agrégé 582 | MLP S/L | UCT | H | Entraîné |
| [IS-G2](generations/ismcts/g2.json) | Entités-relations | ERPV-Net | PUCT | IS-G1-S | À valider |

## Protocole lab-v1

| Données | Génération | Tournoi |
|---|---|---|
| V4 : 32 types / 46 cartes | 100 000 parties | 200 paires / confrontation |
| 16 positions / partie max | P2, 600 itérations | P2 / 600 itérations |
| Seeds et split par partie fixes | 15 % exploration | P25 max / 50 ms |
| Catalogue + rotation figés | Sans Q | Sans Q |

Même recette et mêmes distributions initiales, pas nécessairement les mêmes trajectoires si le professeur change. Les anciens runs conservent leurs protocoles historiques ; aucune comparaison Elo entre budgets différents.

## Pipeline

```mermaid
flowchart LR
 A["Config + parent"] --> B["Smoke 60 parties"]
 B --> C["Dataset 100k"]
 C --> D["Train"]
 D --> E["Parité Dart"]
 E --> F["Tournoi parent"]
 F --> G["Rapport"]
```

Démarrage volontaire : fichier `lab/launch.json` modifié sur la branche expérimentale ou déclenchement manuel si le workflow est disponible. Ne jamais promouvoir automatiquement.

| Dossier | Rôle |
|---|---|
| generations | Configurations par lignée |
| encoding / search | Interfaces vers le runtime unique dans lib/ai |
| networks | ERPV-Net et MLP |
| dataset / training | Génération et entraînement |
| evaluation | Tournois, benchmarks, rapports |
| experiments | Études hors générations |
| results | Index et archives |

Les points d'entrée paramétrés par génération prennent actuellement en charge ERPV-Net ; les recettes historiques restent dans legacy. Un nouvel encodeur ou algorithme nécessite un adaptateur, pas une copie de pipeline. Les paramètres communs sont versionnés dans protocol.json.
