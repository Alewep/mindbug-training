# ISMCTS-G1 — independent lineage

The historical Minimax G1 used H, P2, no Q, 15% random moves, 100000 completed games, 16 sampled positions/game, 500 decision game cap, and game-disjoint train/validation/test splits. This study preserves those parameters, the observed rotation and feature schema, and reuses lab/training/legacy/train_mlp.py unchanged (fresh initialization, S/L architectures, Adam).

Differences: leaf ISMCTS with UCT 1.35, 600 iterations/choice and P2 nominal maximum, no clock, normalized/clipped H from heuristicScore rather than the historical unscaled H, separate deterministic per-game seeds derived from 20261227 for sharding (not identical deals to the historical G1), and independent policy/sample RNG streams. Each iteration samples one hidden world. Actual time and coverage differ; this is a matched generation recipe, not equal-compute training. A completed iteration is not proof of optimal P2. Incomplete games are replaced and counted, never labelled as losses. No pretrained weights are used to generate or train G1. Only completed artifacts, no automatic promotion to main.

Output models: MLP-ISMCTS-G1-S and MLP-ISMCTS-G1-L. Internal trainer filenames eval_small.json and eval_deep.json are renamed after training. Test metrics do not establish playing strength; a crossed tournament is required before promotion.
