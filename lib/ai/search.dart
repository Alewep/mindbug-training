import 'dart:async';
import 'dart:isolate';
import 'dart:math';
import '../engine/game_engine.dart';
import '../shared/cards/card_view_data.dart';
import 'neural_model.dart';


// Stable public entry point; parts share private helpers and preserve behavior.
part 'search/search_types.dart';
part 'evaluation/heuristic.dart';
part 'search/quiescence.dart';
part 'search/minimax.dart';
part 'search/ismcts_rollout.dart';
part 'search/ismcts.dart';
part 'search/sampled_minimax.dart';
part 'search/analysis.dart';
part 'search/dispatch.dart';
