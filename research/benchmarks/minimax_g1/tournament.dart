import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../../../lib/data/game_data.dart';
import '../../../lib/engine/game_engine.dart';
import '../../../lib/ai/search.dart';
import '../../../lib/ai/neural_model.dart';

void main(List<String> args){
  final pairs=args.isEmpty?100:int.parse(args[0]);
  final data=GameData.fromParts(File('data/cards/catalog.json').readAsStringSync(),[File('data/rotations/online_capture.json').readAsStringSync()],revision:4);
  final rotation=data.rotations.values.first;
  final small=NeuralModel(jsonDecode(File('lab_out/eval_small.json').readAsStringSync()) as Map<String,dynamic>);
  final deep=NeuralModel(jsonDecode(File('lab_out/eval_deep.json').readAsStringSync()) as Map<String,dynamic>);
  final probe=Game.start(data,rotation,trainingSubset:true,seed:1);
  if(!small.compatibleGame(probe)||!deep.compatibleGame(probe))throw StateError('Incompatible tournament models');
  final agents=<String,(PositionScore,int)>{'heuristic':(heuristicScore,2),
    'small_greedy':(small.score,1),'deep_greedy':(deep.score,1),
    'small_depth2':(small.score,2),'deep_depth2':(deep.score,2)};
  Move choose(Game g,Random rng,String name){
    final legal=g.legal();
    if(name=='random')return legal[rng.nextInt(legal.length)];
    final (score,depth)=agents[name]!;
    return sampledDecision(GameObservation.fromGame(g,g.actor),g.actor,depth,rng,score).move;
  }
  final results=<Map<String,dynamic>>[];
  final random=Random(8820031);
  // Seeds disjoint from the self-play seed sequence.
  final seeds=List.generate(pairs,(_)=> (1<<30)+random.nextInt(1<<29));
  for(final names in [
    ['heuristic','random'],
    ['small_greedy','heuristic'],['deep_greedy','heuristic'],
    ['small_depth2','heuristic'],['deep_depth2','heuristic'],
    ['deep_depth2','small_depth2'],
    ['small_depth2','small_greedy'],['deep_depth2','deep_greedy']]){
    int win=0,loss=0,draw=0,capped=0;
    final pairScores=<double>[];
    final watch=Stopwatch()..start();
    for(int i=0;i<pairs;i++){
      double points=0;bool complete=true;
      for(int side=0;side<2;side++){
        var g=Game.start(data,rotation,trainingSubset:true,seed:seeds[i]);
        final rng=Random(seeds[i]+17);
        for(int step=0;step<500&&g.winner<0;step++){
          final name=g.actor==side?names[0]:names[1];
          g=g.after(choose(g,rng,name));
        }
        if(g.winner<0){capped++;complete=false;}
        else if(g.winner==2){draw++;points+=.5;}
        else if(g.winner==side){win++;points++;}
        else{loss++;}
      }
      if(complete)pairScores.add(points/2);
      if((i+1)%25==0)stdout.writeln('Tournament ${names.join(" vs ")} ${i+1}/$pairs');
    }
    final n=pairScores.length;
    final mean=n==0?0.0:pairScores.reduce((a,b)=>a+b)/n;
    final variance=n<2?0.0:pairScores.map((x)=>pow(x-mean,2).toDouble()).reduce((a,b)=>a+b)/(n-1);
    final margin=n<2?1.0:1.96*sqrt(variance/n);
    final report={'a':names[0],'b':names[1],'wins':win,'losses':loss,'draws':draw,'capped':capped,
      'complete_pairs':n,'paired_score':mean,'approx_95_ci':[max(0.0,mean-margin),min(1.0,mean+margin)],
      'seconds':watch.elapsedMilliseconds/1000};
    results.add(report);stdout.writeln('MATCH_RESULT ${jsonEncode(report)}');
  }
  final report={'pairs_per_match':pairs,'search':'two sampled worlds, greedy=one successor, depth2=two decisions, random=uniform legal actions; same runtime as app',
    'matches':results,'inference':{for(final (name,m) in [('small',small),('deep',deep)])name:{
      'calls':m.calls,'mean_microseconds':m.calls==0?0:m.micros/m.calls}},
    'note':'Experimental V4 rotation; not a full ISMCTS or official online Elo. Timing includes feature encoding.'};
  File('lab_out/tournament.json').writeAsStringSync(jsonEncode(report));
  stdout.writeln('TOURNAMENT_RESULT ${jsonEncode(report)}');
}
