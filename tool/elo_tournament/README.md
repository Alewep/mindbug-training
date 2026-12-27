# Tournoi des évaluations — protocole fixé avant lancement

- 6 agents : Random, H, MLP-G1-S, MLP-G1-L, MLP-G2-S, MLP-G2-L.
- 4 configurations indépendantes : P1, P1+Q, P5, P5+Q.
- 15 confrontations par configuration, 200 paires de sièges inversés par confrontation.
- 24 000 parties au total, 200 distributions communes, graines 1960000000 + i*7919.
- Recherche sampled minimax, 2 mondes, iterative deepening, aucune limite de temps par décision non forcée, sans exploration.
- Random choisit uniformément parmi les actions légales, sans recherche. H utilise heuristicScore.
- Réseaux figés au commit 7eeee413acaea4588dfde3a372648d8e5c3f18f7 ; rotation observée V4.
- Les streams de hasard sont appariés par siège ; les mondes effectivement échantillonnés peuvent diverger selon les trajectoires.
- Garde-fous existants : 1 million de nœuds, extension Q limitée, 500 décisions par partie. Toute profondeur non atteinte invalide le classement strict à profondeur fixe (résultats descriptifs conservés). Toute partie incomplète empêche la publication de l'Elo de sa configuration.
- Elo Bradley–Terry ajusté conjointement sur les 15 confrontations, Random=0 ; faible régularisation gaussienne (précision .01 en log-odds) pour éviter les estimations infinies en cas de score parfait.
- IC 95% par bootstrap de 2 000 rééchantillonnages des distributions communes. Écart G2-S − G2-L également rapporté.
- Les quatre échelles sont ancrées à Random mais ajustées séparément. Pas de comparaison directe de force P1 vs P5 entre agents sans matchs croisés.
- La limite de durée des jobs GitHub reste un garde-fou d'infrastructure, pas une limite de décision ; un job interrompu ne produit pas de classement complet.
- Les temps serveur ne sont pas des temps Android. Le tournoi ne mesure pas la force à temps égal.
- Aucun changement des poids ou de l'application ; résultats en artefacts.

