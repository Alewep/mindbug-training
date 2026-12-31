# Mindbug Training

Application Android non officielle d'entraînement à Mindbug, hors ligne.

| Version | Catalogue | IA embarquée |
|---|---|---|
| 0.11.4 | 32 créatures / 46 exemplaires | MINIMAX-MLP-S/L-G1/G2 |

[Releases](https://github.com/Alewep/mindbug-training/releases) · [APK de test](https://github.com/Alewep/mindbug-training/actions/runs/51977531093/artifacts/17922958513)

## Application

Catalogue FR/EN, rotations, combat local/IA, paramètres de profondeur, analyse et revue des coups. Limite de temps optionnelle en jeu et en analyse (désactivée par défaut) ; jamais de limite de temps dans les entraînements et tournois du Lab. Nom des agents : `ALGO-ARCHI-Gn-Pn`.

| Document | Contenu |
|---|---|
| [Architecture](ARCHITECTURE.md) | Moteur, données, recherche, revue |
| [Design](DESIGN.md) | Interface |
| [Roadmap](ROADMAP.md) · [Changelog](CHANGELOG.md) | Versions |
| [Mises à jour](UPDATES.md) | Installation, signature, publication |

## Laboratoire IA

| Document | Contenu |
|---|---|
| [Lab](lab/README.md) | Générations, protocole, pipeline |
| [ERPV-Net](lab/networks/ERPV-Net.md) | Architecture expérimentale |
| [Résultats](lab/results/README.md) | Métriques, comparaisons, liens des runs |

`lib/` : application et runtime · `lab/` : recherche · `scripts/android/` : publication.

Rotation V4 observée, composition officielle non confirmée. Traductions provisoires ; interactions à vérifier. Les estimations IA ne sont pas des preuves tactiques. Aucun modèle expérimental promu automatiquement.
