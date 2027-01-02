# Lab — Mindbug AI

[Résultats](results/README.md) · [ERPV-Net](networks/ERPV-Net.md) · [Protocole](protocol.json) · [Registre](registry.json)

## Nomenclature

`ALGO-ARCHI-Gn-Pn` : algorithme, architecture, génération, profondeur. P désigne la profondeur de génération des données pour un modèle entraîné ; la profondeur effective de recherche est indiquée séparément dans les rapports. Dans l'application, le nom de l'agent actif utilise sa profondeur de jeu choisie. La limite de temps optionnelle dans l'App est un paramètre de session, jamais un élément du nom ou du protocole d'entraînement. Les variantes historiques de même nom sont distinguées par le protocole et le run.

| Famille | Génération | Agents | Teacher |
|---|---|---|---|
| Minimax | G1/P2 | MINIMAX-MLP-S/L-G1-P2 | H |
| Minimax | [G2/P5](generations/minimax/g2.json) | MINIMAX-MLP-S/L-G2-P5 | [MINIMAX-MLP-L-G1-P2](generations/champions/minimax/g1.json) |
| ISMCTS | G1/P2 | UCT-MLP-S/L-G1-P2 | H |
| ISMCTS | [G2/P5](generations/ismcts/g2.json) | UCT/PUCT-ERPV-G2-P5 | [UCT-MLP-L-G1-P2](generations/champions/ismcts/g1.json) |

## G3 — P7

[Protocole lab-v3](protocol-v3.json) · 100 000 parties par famille (200 × 500), recherche P7 sans temps, 600 simulations ISMCTS, deux mondes Minimax, pas de Q. Teachers : [MINIMAX-MLP-L-G2-P5](generations/champions/minimax/g2.json) et [PUCT-ERPV-G2-P5](generations/champions/ismcts/g2.json). Les cibles Policy G3 sont les visites racine PUCT normalisées, avec partage des visites entre actions équivalentes. Les candidats G3 sont comparés à leur teacher à P7. Les protocoles G2 restent inchangés.

## Protocole lab-v2

| Données | Génération | Évaluation |
|---|---|---|
| 100 000 parties / famille | G1 P2, G2 P5 | P5 commun pour G2 |
| 16 positions / partie max | Exploration 15 % | 200 paires / confrontation |
| Split par partie, seeds fixes | 600 simulations ISMCTS | 600 simulations ISMCTS |
| Catalogue + rotation V4 figés | 2 mondes Minimax | 2 mondes Minimax |
| Acteur de décision | Sans Q | Sans Q |

**Aucune limite de temps de recherche.** Durée mesurée uniquement à titre de benchmark ; les limites de nœuds, simulations, décisions et sécurité du moteur restent distinctes. Les anciens protocoles, y compris les expériences chronométrées, sont archivés et leurs workflows ne se déclenchent plus.

## Passage de génération

Tournoi intra-famille à profondeur égale, avec sièges inversés et parties complètes. Le meilleur score moyen parmi les candidats de la génération devient le teacher candidat de **sa propre famille** ; les comparaisons au champion précédent restent séparées. Pas de transfert Minimax ↔ ISMCTS ni de promotion automatique dans l'App. En cas d'égalité, classement nominal déterministe et égalité explicite. Le rapport `champion.json` lie le poids exact, son SHA-256, le run et le protocole. Pour G suivante, enregistrer le champion sous `generations/champions/<famille>/gN.json` et le référencer dans la configuration suivante. Une différence statistiquement non concluante est un classement nominal, pas une preuve de supériorité.

## Pipeline

Config → smoke 60 parties → dataset 100k → entraînement → tournoi → rapport + champion. Pour ERPV : parité PyTorch/Dart avant tournoi.

Les workflows G2 sont déclenchables volontairement via `lab/launch/minimax.json` ou `lab/launch/ismcts.json` sur la branche expérimentale. G3 utilise lab/launch/minimax-g3.json et lab/launch/ismcts-g3.json ; les runs historiques restent distincts.

`generations/` configurations et champions · `encoding/`, `networks/`, `search/` modules · `dataset/`, `training/`, `evaluation/` pipeline · `results/` rapports et archives.
