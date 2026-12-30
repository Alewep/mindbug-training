# ISMCTS G2 — Point Policy-Value

Experimental branch. Not promoted to main or Android. Uses existing ISMCTS G1-S weights as a teacher; trains a new architecture from scratch. No additional sampled worlds are used by the learned Policy.

## Architecture

```mermaid
flowchart TD
  C["Visible cards: N x 30"] --> PE["Shared point encoder: 30 to 32"]
  PE --> E["Individual embeddings: N x 32"]
  E --> POOL["Max + Sum: 64"]
  E --> AE["Shared atomic action encoder: 74 to 32"]
  Q["Ordered pending tasks"] --> AE
  Q --> TE["Task metadata + references"]
  AE --> TE
  TE --> GRU["Pile GRU: 32 to 16"]
  G["Global vector: 11"] --> CTX["Context: 91 to 64"]
  POOL --> CTX
  GRU --> CTX
  CTX --> V["Value: 64 to 32 to 1"]
  L["Motor legal decisions: output indices"] --> AE
  AE --> COMP["Atomic / simultaneous sum / ordered GRU"]
  COMP --> P["Policy: 96 to 32 to 1 per legal decision"]
  CTX --> P
  P --> S["Masked softmax over legal decisions"]
  S --> M["ISMCTS + PUCT"]
  V --> M
```

Position inputs are the card set, queue and global vector. Legal actions are queried by the output head, not pooled into the position. Fixed weights and variable-size inputs/outputs. Python batches are padded and masked, Dart processes only actual cards/actions.

### Card fields

ID is a learned 16-dimensional embedding, not a numeric rank. Remaining 14 fields are: opponent controller, board, hand, discard, pending, base power/10, current power/10, tokens/3, effective Tough, Swift, Frenzy, Sneaky, Hunter, Poison. Card references are local indices (0 = missing), never raw UIDs as features. One row per instance. The pending card is attached to the active player until the Mindbug decision. Hidden hands/decks/unused identities are excluded. Tough is disabled when spent, Swift when the entry action is no longer pending, Frenzy during the second attack; continuous keywords follow suppression. Swift/Frenzy availability is derived from the queue, not persisted as new engine state. Printed identity retains inherent effects. Card embeddings pooled with both max and sum; order invariant apart from floating-point accumulation.

### Global vector (11)

HP own/opponent /3; Mindbugs own/opponent /2; decks own/opponent /10; hidden opponent hand /5; unused /46; active-is-self; actor-is-self; turn /20. No global phase one-hot. Perspective is the current actor for both heads, with sign conversion for search Value.

### Elementary Policy vocabulary

| Primitive | Source | Target |
|---|---|---|
| PLAY | effect or 0 | played card (hand/discard) |
| ATTACK | attacker | hunted creature or 0 |
| BLOCK | blocker | attacker |
| DESTROY | effect | creature |
| DISCARD | effect or 0 | discarded card |
| RECOVER | effect | card returned to hand |
| TOKEN | effect | card, signed quantity |
| CONTROL | effect | creature |
| REVEAL | effect | revealed card |
| MINDBUG | 0 | pending card |
| PASS | effect or 0 | pending/attacker or 0 |
| RESOLVE | effect | 0 |

All legal engine decisions retain an exact mapping to their original Move. revive => PLAY; direct/hunt => ATTACK; skip/accept/pass => PASS; death => RESOLVE. Chlorogriffe and discard_pair are sets of elementary actions, aggregated by sum (no artificial ordering or intermediate state). Paid destruction/control are ordered TOKEN(-1), DESTROY/CONTROL. The Fig effect activates RESOLVE because its random stolen card cannot be specified without cheating. Compound encoder shares atom weights; ordered compounds use a separate GRU32. Actor and quantity added to the 8+32+32 fields (74 total). Absent source/target gets a zero vector. No move named Swift or Frenzy; the card state and game rules determine availability.

### Queue (distinct from Policy vocabulary)

The current engine stores pending tasks, not executed action history. Encode it from bottom to top, resetting GRU16 to zero at every inference. Retain the engine task kind through a separate learned embedding of 8 dimensions: these are continuation/control-flow semantics, not extra Policy actions. Each task also uses the shared atom encoder with an elementary proxy, and sum of additional candidate card embeddings and copied definition embeddings. Task projection 88 to 32. The source is zero when the engine task has no source; no speculative UID reconstruction. The engine is not rewritten: some tasks (discard4, control_target) omit the originating UID, and task kinds distinguish different continuations including automatic/conditional effects. This is a conservative first implementation of the still-unresolved generic queue encoding. No truncation of queue or candidate references.

## Training protocol

The authoritative shared protocol is [lab-v1](../lab/generations/README.md).

- Teacher artifact run 52142932004, G1-S SHA256 verified in every generation job.
- Self-play 100,000 finished games, 40 shards of 2,500; 600 iterations per non-forced decision, depth cap 2, no Q, 15% random move execution. Search still run on random-exploration decisions so targets describe teacher, not sampled noise. The shared generation recipe uses the historical P2/600 budget and seeds. The learned teacher changes trajectories; identical positions are not guaranteed.
- Up to 16 uniformly sampled decision positions per game; both seats via acting-player perspective. Completed games only; capped games replaced and reported.
- Value target win=1, draw=.5, loss=0. Policy target normalized root arm visits. Duplicate equivalent hand moves share a canonical arm; its visits are divided equally among corresponding legal instances, and merged again when used in tree selection.
- Train/validation/test split by disjoint whole game IDs: 66,667 / 16,667 / 16,666 games. Smoke 60 games only. No fixed row/sequence length in model.
- Joint objective binary cross entropy (Value) + masked cross entropy (Policy, nonforced only), equal weights. AdamW .001, weight decay .0001, gradient norm clip 5, batch 256, up to 12 epochs, validation combined loss, patience 3.
- Torch CPU, streamed gzip JSONL, no full dataset in RAM. Weights exported to JSON with PyTorch row-major layout and GRU reset/update/new gate order. Dart inference validated against 32 independently sampled test rows, max absolute error 1e-4; then a complete PUCT smoke game.
- Learned PUCT: one root world per simulation, leaf Value, cached Policy per acting player's information set, cpuct 1.35, root visits select action, no extra determinization for priors. Root sampling still has strategy fusion limitations. Value trained on actor perspective and sign-inverted for root player. No Q. Shared P2/600 and P25/50ms budgets for paired playing-strength tests.
- Metrics are prediction quality, not Elo. No automatic promotion. A mandatory paired tournament against IS-G1 and ablations follows training and Dart parity. The shared lab runner executes 4,000 games at matched P2/600 and P25/50ms budgets; the report is required for validation.

## Files and reproduction

- lib/ai/point_features.dart — canonical observable encoding and primitive mapping
- lib/ai/point_model.dart — exported model inference in Dart
- lib/ai/point_search.dart — learned ISMCTS-PUCT
- lib/ai/search.dart — optional teacher root-visit callback (original search behavior unchanged)
- tool/ismcts_point_g2/generate.dart — data generation
- tool/ismcts_point_g2/train.py — training/export
- tool/ismcts_point_g2/parity.dart — parity and game smoke
- .github/workflows/ismcts-point-g2.yml — automated smoke, generation, train

Output artifact point-g2-model: point-policy-value.json, metrics.json, parity.json. Dataset shard artifacts retained 7 days, model 90 days. All decisions about hyperparameters are experimental defaults; no existing model replaced.
