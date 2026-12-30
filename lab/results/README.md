# Résultats IA

## Générations

| Génération | Parties | Positions | Test Value | Score vs parent | Run |
|---|---:|---:|---|---|---|
| MM-G1 | 100 000 | 1 597 553 | S 72.69 % / L 72.63 % | — | [51897300812](https://github.com/Alewep/mindbug-training/actions/runs/51897300812) |
| MM-G2 | 100 000 | 1 599 822 | Voir rapport | S 74 % sans Q / 77.25 % Q | [52015818540](https://github.com/Alewep/mindbug-training/actions/runs/52015818540) |
| IS-G1 | 100 000 | 1 595 080 | Voir artefact | — | [52142932004](https://github.com/Alewep/mindbug-training/actions/runs/52142932004) |
| IS-G2 ERPV-Net | — | — | — | — | Non entraîné |

MM-G2 : P5 / 2 s, 400 parties par confrontation ; ne pas comparer directement avec lab-v1.

## Études de recherche

| Étude | Parties | Run | État |
|---|---:|---|---|
| PUCT Extra2 | 2 400 | [52185258958](https://github.com/Alewep/mindbug-training/actions/runs/52185258958) | Terminé |
| PUCT reuse-world | 4 000 | [52188067286](https://github.com/Alewep/mindbug-training/actions/runs/52188067286) | Terminé |
| ERPV-Net ancien lancement | 0 | [52773435057](https://github.com/Alewep/mindbug-training/actions/runs/52773435057) | Annulé avant génération |

## IS-G2 — tournoi lab-v1

| A | B | P2 / 600 | P25 / 50 ms |
|---|---|---:|---:|
| ERPV PUCT | G1 UCT | — | — |
| ERPV UCT | G1 UCT | — | — |
| ERPV PUCT | ERPV UCT | — | — |
| ERPV PUCT | ERPV PUCT uniforme | — | — |
| ERPV PUCT uniforme | G1 UCT | — | — |

400 parties par case. Score apparié, IC 95 %, ΔElo descriptif, simulations et durée. Aucun résultat anticipé.

## Trace des runs

Chaque nouveau run produit `lab-report.md`, `lab-report.csv`, `lab-report.json` dans les artefacts et le résumé GitHub Actions (ID, commit, configuration et protocole). Conserver le rapport JSON/CSV sous `results/<génération>/<run-id>/` après validation ; mettre à jour ce tableau sans écraser un run ancien. Les poids restent dans les artefacts.

[Résultats historiques détaillés](archive/historical-results.md) · [MM-G1](archive/minimax-g1.md) · [MM-G2](archive/minimax-g2.md) · [IS-G1](archive/ismcts-g1.md)
