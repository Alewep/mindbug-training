import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../../../lib/data/game_data.dart';
import '../../../lib/engine/game_engine.dart';
import '../../../lib/ai/search.dart';
import '../../../lib/ai/neural_model.dart';

void main(List<String> args){
  final name=args[0],mode=args[1],pairs=args.length>2?int.parse(args[2]):200;
  if(!['small','deep'].contains(name)||!['q','legacy'].contains(mode))throw ArgumentError('Invalid comparison');
  final data=GameData.fromParts(File('data/cards/catalog.json').readAsStringSync(),
    [File('data/rotations/online_capture.json').readAsStringSync()],revision:4);
  final rotation=data.rotations['online_capture']!;
  NeuralModel load(String path)=>NeuralModel(jsonDecode(File(path).readAsStringSync()) as Map<String,dynamic>);
  final old=load('assets/models/eval_$name.json'),candidate=load('lab_out/eval_$name.json');
  final probe=Game.start(data,rotation,seed:1,trainingSubset:true);
  if(!old.compatibleGame(probe)||!candidate.compatibleGame(probe))throw StateError('Incompatible comparison');
  final games=<Map<String,dynamic>>[];
  final points=<double>[];
  int wins=0,losses=0,draws=0,capped=0;
  final watch=Stopwatch()..start();
  for(int i=0;i<pairs;i++){
    final seed=1850000000+(name=='deep'?1000000:0)+(mode=='q'?100000:0)+i*7919;
    double score=0;bool complete=true;
    for(final seat in (i.isEven?[0,1]:[1,0])){
      var g=Game.start(data,rotation,seed:seed,trainingSubset:true);
      final rng=[Random(seed^0x73519),Random(seed^0x14573)];
      final stats=[for(int p=0;p<2;p++)<String,int>{'choices':0,'below_p5':0,'depth_sum':0,'nodes':0,'microseconds':0}];
      int decisions=0;
      while(g.winner<0&&decisions<500){
        final p=g.actor,legal=g.legal();
        if(legal.length==1){g=g.afterLegal(legal.single);decisions++;continue;}
        final model=p==seat?candidate:old,timer=Stopwatch()..start();
        final r=sampledDecision(GameObservation.fromGame(g,p),p,5,rng[p],model.score,
          worlds:2,millis:2000,iterative:true,quiescence:mode=='q');
        final s=stats[p];
        s['choices']=s['choices']!+1;
        s['below_p5']=s['below_p5']!+(r.depth<5?1:0);
        s['depth_sum']=s['depth_sum']!+r.depth;
        s['nodes']=s['nodes']!+r.nodes;
        s['microseconds']=s['microseconds']!+timer.elapsedMicroseconds;
        g=g.afterLegal(r.move);decisions++;
      }
      if(g.winner<0){capped++;complete=false;}
      else if(g.winner==2){draws++;score+=.5;}
      else if(g.winner==seat){wins++;score++;}
      else{losses++;}
      games.add({'pair':i,'seed':seed,'candidate_seat':seat,'winner':g.winner,
        'decisions':decisions,'candidate':stats[seat],'old':stats[1-seat]});
    }
    if(complete)points.add(score/2);
    if((i+1)%25==0)stdout.writeln('$name $mode: ${i+1}/$pairs pairs');
  }
  if(points.isEmpty)throw StateError('No completed pairs');
  final mean=points.reduce((a,b)=>a+b)/points.length;
  final random=Random(8820031);
  final boot=List.generate(20000,(_){
    double sum=0;
    for(int i=0;i<points.length;i++){sum+=points[random.nextInt(points.length)];}
    return sum/points.length;
  })..sort();
  final report={'model':name,'mode':mode,'pairs':pairs,'complete_pairs':points.length,
    'wins':wins,'losses':losses,'draws':draws,'capped':capped,'score':mean,
    'paired_bootstrap_95_ci':[boot[500],boot[19499]],'seconds':watch.elapsedMilliseconds/1000,
    'depth':5,'budget_ms':2000,'worlds':2,'games':games};
  File('comparison_${name}_$mode.json').writeAsStringSync(jsonEncode(report));
  stdout.writeln(jsonEncode(report..remove('games')));
}
