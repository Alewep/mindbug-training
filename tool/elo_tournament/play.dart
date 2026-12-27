import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../../lib/data/game_data.dart';
import '../../lib/engine/game_engine.dart';
import '../../lib/ai/search.dart';
import '../../lib/ai/neural_model.dart';

const names=['Random','H','MLP-G1-S','MLP-G1-L','MLP-G2-S','MLP-G2-L'];
const modes=['P1','P1+Q','P5','P5+Q'];
const budget=10000,worlds=2,seedBase=1960000000;
final matches=[for(int a=0;a<names.length;a++)for(int b=a+1;b<names.length;b++)(a,b)];
void main(List<String> args){
  final job=int.parse(args[0]),pairs=args.length>1?int.parse(args[1]):200;
  if(job<0||job>=60||pairs<1||pairs>200)throw ArgumentError('Invalid job or pairs');
  final mode=modes[job~/15],(a,b)=matches[job%15];
  final depth=mode.startsWith('P1')?1:5,q=mode.endsWith('+Q');
  final data=GameData.fromParts(File('data/cards/catalog.json').readAsStringSync(),
    [File('data/rotations/online_capture.json').readAsStringSync()],revision:4);
  final rotation=data.rotations['online_capture']!;
  final probe=Game.start(data,rotation,seed:1,trainingSubset:true);
  final models=[for(final id in ['small','deep','mlp-g2-s','mlp-g2-l'])
    NeuralModel(jsonDecode(File('assets/models/eval_$id.json').readAsStringSync()) as Map<String,dynamic>)];
  if(!models.every((m)=>m.compatibleGame(probe)))throw StateError('Incompatible model');
  final scorers=<PositionScore>[heuristicScore,...models.map((m)=>m.score)];
  final records=<Map<String,dynamic>>[];
  final watch=Stopwatch()..start();
  for(int i=0;i<pairs;i++){
    final seed=seedBase+i*7919+(pairs==200?0:10000000);
    for(final seat in (i.isEven?[0,1]:[1,0])){
      var g=Game.start(data,rotation,seed:seed,trainingSubset:true);
      final rng=[Random(seed^0x73519),Random(seed^0x14573)];
      final stats=[for(int p=0;p<2;p++)<String,int>{'choices':0,'forced':0,'below_target':0,
        'fallback':0,'depth_sum':0,'nodes':0,'q_nodes':0,'microseconds':0,'over_budget':0,'node_cap':0}];
      int decisions=0;
      while(g.winner<0&&decisions<500){
        final p=g.actor,agent=p==seat?a:b,legal=g.legal(),s=stats[p];
        Move move;
        if(legal.length==1){s['forced']=s['forced']!+1;move=legal.single;}
        else if(agent==0){s['choices']=s['choices']!+1;move=legal[rng[p].nextInt(legal.length)];}
        else{
          final timer=Stopwatch()..start();
          final r=sampledDecision(GameObservation.fromGame(g,p),p,depth,
            Random(rng[p].nextInt(1<<30)),scorers[agent-1],worlds:worlds,millis:budget,iterative:true,quiescence:q);
          final us=timer.elapsedMicroseconds;
          s['choices']=s['choices']!+1;
          s['below_target']=s['below_target']!+(r.depth<depth?1:0);
          s['fallback']=s['fallback']!+(r.depth==0?1:0);
          s['depth_sum']=s['depth_sum']!+r.depth;
          s['nodes']=s['nodes']!+r.nodes;
          s['q_nodes']=s['q_nodes']!+r.quiescenceNodes;
          s['microseconds']=s['microseconds']!+us;
          s['over_budget']=s['over_budget']!+(us>budget*1000?1:0);
          s['node_cap']=s['node_cap']!+(r.nodes>1000000?1:0);
          move=r.move;
        }
        g=g.afterLegal(move);decisions++;
      }
      records.add({'pair':i,'seed':seed,'a_seat':seat,'winner':g.winner,'decisions':decisions,
        'a_stats':stats[seat],'b_stats':stats[1-seat]});
    }
    if((i+1)%25==0)stdout.writeln('$mode ${names[a]} vs ${names[b]}: ${i+1}/$pairs pairs');
  }
  final report={'job':job,'mode':mode,'depth':depth,'quiescence':q,'a':names[a],'b':names[b],
    'pairs':pairs,'worlds':worlds,'budget_ms':budget,'seconds':watch.elapsedMilliseconds/1000,'games':records};
  Directory('elo_out')..createSync(recursive:true);
  File('elo_out/match_$job.json').writeAsStringSync(jsonEncode(report));
  stdout.writeln('MATCH $job complete: ${records.length} games, ${report['seconds']} seconds');
}
