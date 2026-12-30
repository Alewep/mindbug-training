import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../../../lib/data/game_data.dart';
import '../../../lib/engine/game_engine.dart';
import '../../../lib/ai/neural_model.dart';
import '../../../lib/ai/search.dart';

void main(){
  final data=GameData.fromParts(File('data/cards/catalog.json').readAsStringSync(),
    [File('data/rotations/online_capture.json').readAsStringSync()],revision:4);
  final model=NeuralModel(jsonDecode(File('assets/models/eval_small.json').readAsStringSync()) as Map<String,dynamic>);
  final rotation=data.rotations['online_capture']!,positions=<Game>[],rng=Random(8824);
  for(int seed=0;seed<12;seed++){
    var g=Game.start(data,rotation,seed:seed+700,trainingSubset:true);
    int picked=0;
    for(int step=0;step<150&&g.winner<0;step++){
      final moves=g.legal();
      if(moves.length>1&&g.phase=='turn'&&g.turn>=picked*5+1&&picked<3){positions.add(g.clone());picked++;}
      g=g.after(moves[rng.nextInt(moves.length)]);
    }
  }
  final rows=<Map<String,dynamic>>[];
  for(final depth in [1,3,5]){
    for(int i=0;i<positions.length;i++){
      final g=positions[i],p=g.actor,obs=GameObservation.fromGame(g,p);
      for(final q in [false,true]){
        final watch=Stopwatch()..start();
        final r=sampledDecision(obs,p,depth,Random(18000+i),model.score,
          millis:1000,iterative:true,quiescence:q);
        rows.add({'position':i,'requested':depth,'quiescence':q,'completed':r.depth,
          'nodes':r.nodes,'q_nodes':r.quiescenceNodes,'ms':watch.elapsedMicroseconds/1000,
          'score':r.score,'move':r.move.key});
      }
    }
  }
  final games=<Map<String,dynamic>>[];
  // Same initial deals, reverse camps. Q and legacy receive identical
  // nominal depth and per-decision time, with independent deterministic RNGs.
  for(int seed=0;seed<40;seed++){
    for(final qPlayer in [0,1]){
      var g=Game.start(data,rotation,seed:99000+seed,trainingSubset:true);
      final randoms=[Random(seed*2+71),Random(seed*2+72)];
      int n=0;
      while(g.winner<0&&n<500){
        final p=g.actor,obs=GameObservation.fromGame(g,p);
        final r=sampledDecision(obs,p,3,randoms[p],model.score,
          millis:150,iterative:true,quiescence:p==qPlayer);
        g=g.afterLegal(r.move);n++;
      }
      games.add({'seed':seed,'q_player':qPlayer,'winner':g.winner,'decisions':n});
    }
  }
  final summary={'positions':positions.length,'runs':rows,'games':games,
    'q_wins':games.where((g)=>g['winner']==g['q_player']).length,
    'legacy_wins':games.where((g)=>g['winner']==1-(g['q_player'] as int)).length,
    'draws':games.where((g)=>g['winner']==2).length,
    'unfinished':games.where((g)=>g['winner']==-1).length};
  File('quiescence_benchmark.json').writeAsStringSync(jsonEncode(summary));
  stdout.writeln('QUIESCENCE_RESULT ${jsonEncode(summary)}');
}
