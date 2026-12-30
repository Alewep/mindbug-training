import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../../../lib/data/game_data.dart';
import '../../../lib/engine/game_engine.dart';
import '../../../lib/ai/neural_model.dart';
import '../../../lib/ai/search.dart';

/// Same source runs against the original V0.10.7 and the optimized implementation.
void main(List<String> args){
  final data=GameData.fromParts(File('data/cards/catalog.json').readAsStringSync(),
    [File('data/rotations/online_capture.json').readAsStringSync()],revision:4);
  final rng=Random(8824),positions=<Game>[];
  for(int seed=0;seed<12;seed++){
    var g=Game.start(data,data.rotations['online_capture']!,seed:700+seed,trainingSubset:true);
    int picked=0;
    for(int step=0;step<150&&g.winner<0;step++){
      final moves=g.legal();
      if(moves.length>1&&g.phase=='turn'&&g.turn>=picked*5+1&&picked<3){
        positions.add(g.clone());picked++;
      }
      g=g.after(moves[rng.nextInt(moves.length)]);
    }
  }
  final report=<String,dynamic>{'positions':positions.length,'models':{}};
  for(final id in ['small','deep']){
    final model=NeuralModel(jsonDecode(File('assets/models/eval_$id.json').readAsStringSync()) as Map<String,dynamic>);
    for(int i=0;i<1000;i++){final g=positions[i%positions.length];model.score(g,i%2);}
    final timer=Stopwatch()..start();double sum=0;
    for(int i=0;i<50000;i++){final g=positions[i%positions.length];sum+=model.score(g,i%2);}
    final us=timer.elapsedMicroseconds/50000;
    final runs=<Map<String,dynamic>>[];
    for(final depth in [4,5]){
      for(int i=0;i<positions.length;i++){
        final g=positions[i],p=g.actor;
        timer.reset();
        final result=sampledDecision(GameObservation.fromGame(g,p),p,depth,Random(18000+i),model.score,
          millis:2000,iterative:true);
        runs.add({'position':i,'requested':depth,'completed':result.depth,'nodes':result.nodes,
          'ms':timer.elapsedMicroseconds/1000,'score':result.score,'move':result.move.key});
      }
    }
    (report['models'] as Map)[id]={'eval_us':us,'checksum':sum,'runs':runs};
  }
  File(args.single).writeAsStringSync(jsonEncode(report));
  stdout.writeln(jsonEncode(report));
}
