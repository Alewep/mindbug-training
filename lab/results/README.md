# Résultats IA

## Nouveaux runs — lab-v2 (sans temps)

| Famille | Teacher | Génération | Tournoi | État |
|---|---|---|---|---|
| Minimax | MINIMAX-MLP-L-G1-P2 | G2/P5 | P5 · 1 200 parties | [Terminé](https://github.com/Alewep/mindbug-training/actions/runs/52971216466) |
| ISMCTS | UCT-MLP-L-G1-P2 | G2/P5 | P5/600 · 2 000 parties | [Terminé](https://github.com/Alewep/mindbug-training/actions/runs/52971216364) |

## G2 lab-v2 : résultats

| Agent | Value test | Score vs teacher | Duel G2 |
|---|---:|---:|---:|
| MINIMAX-MLP-S-G2-P5 | 70,12 % | 63,00 % | 49,75 % vs L |
| MINIMAX-MLP-L-G2-P5 | 70,32 % | 62,75 % | 50,25 % vs S |
| UCT-ERPV-G2-P5 | 71,59 % | 56,75 % | 39,50 % vs PUCT |
| PUCT-ERPV-G2-P5 | 71,59 % | 77,25 % | 60,50 % vs UCT |

Champions nominaux : MINIMAX-MLP-L-G2-P5 et PUCT-ERPV-G2-P5.

## Tournoi croisé G2 P5

[Configuration](../evaluation/cross-g2-p5.json) : six agents (quatre G2, deux teachers G1), 15 confrontations × 200 paires = 6 000 parties. Profondeur commune P5, sans temps, 600 simulations ISMCTS, deux mondes Minimax, sans Q. Même seed et sièges inversés. Le rapport donne un classement Elo commun centré sur 1000, la matrice des scores et les IC appariés. Aucun changement de teacher ni réentraînement.

## Sélection G1 (P2 fixe)

| Famille | Champion nominal | Score moyen | Elo du tournoi |
|---|---|---:|---:|
| Minimax | MINIMAX-MLP-L-G1-P2 | 56,93 % | 1042,63 |
| ISMCTS | UCT-MLP-L-G1-P2 | 47,54 % | 984,90 |

[Tournoi croisé G1](https://github.com/Alewep/mindbug-training/actions/runs/52161816464) · 11 200 parties P2, 600 simulations ISMCTS, sans temps. Classements nominaux des modèles natifs de chaque famille, pas de champion global imposé.

## Modèles historiques

| Modèle | Positions | Value test | Score vs G1 | Run |
|---|---:|---:|---|---|
| MINIMAX-MLP-S-G1-P2 | 1 597 553 | 72,69 % | — | [51897300812](https://github.com/Alewep/mindbug-training/actions/runs/51897300812) |
| MINIMAX-MLP-L-G1-P2 | idem | 72,63 % | — | idem |
| MINIMAX-MLP-S-G2-P5 | 1 599 822 | 70,98 % | 74 % sans Q / 77,25 % Q | [52015818540](https://github.com/Alewep/mindbug-training/actions/runs/52015818540) |
| MINIMAX-MLP-L-G2-P5 | idem | 71,10 % | 72,5 % sans Q / 75,75 % Q | idem |
| UCT-MLP-S/L-G1-P2 | 1 595 080 | Artefact | — | [52142932004](https://github.com/Alewep/mindbug-training/actions/runs/52142932004) |
| PUCT-ERPV-G2-P2 | 1 598 845 | 71,27 % | 72,5 % P2/600 | [52802187825](https://github.com/Alewep/mindbug-training/actions/runs/52802187825) |

ERPV G2 P2 : 26 970 paramètres, Policy top-1 67,31 %, log-loss 0,5300, Brier 0,1807. Teacher historique UCT-MLP-S-G1-P2. Minimax G2 historique : teacher MLP-S, P5+Q, budget 2 s. Les données historiques ne satisfont pas lab-v2.

| ERPV G2 P2 : confrontation historique | P2/600 | 50 ms (archive) |
|---|---:|---:|
| PUCT vs G1 UCT-S | 72,50 % | 72,75 % |
| PUCT uniforme vs G1 UCT-S | 64,75 % | 60,25 % |
| UCT vs G1 UCT-S | 63,75 % | 53,50 % |
| PUCT vs UCT | 61,50 % | 57,75 % |
| PUCT vs PUCT uniforme | 62,25 % | 55,50 % |

400 parties par confrontation. Aucun Elo commun avec Minimax G2.

## Trace

`lab-report.md`, `lab-report.csv`, `lab-report.json`, `champion.json` : run, commit, scores et teacher de sa famille. Archiver dans `results/<famille>/gN/<run-id>/` après validation. Les anciens workflows chronométrés sont dans [archive/workflows](archive/workflows).

[Archives](archive/historical-results.md) · [MM-G1](archive/minimax-g1.md) · [MM-G2](archive/minimax-g2.md) · [IS-G1](archive/ismcts-g1.md) · [lab-v1](archive/protocol-lab-v1.json)
