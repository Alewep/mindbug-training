import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../../../lib/data/game_data.dart';
import '../../../lib/engine/game_engine.dart';
import '../../../lib/ai/neural_model.dart';
import '../../../lib/ai/search.dart';

// Protocol fixed before collecting results. 1000 independent deal seeds per
// protocol, two games per seed with the two policies swapping seats.
const pairs=1000,shards=8;
void main(List<String> args){
  final protocol=args[0],shard=int.parse(args[1]);
  if(!['time','depth'].contains(protocol)||shard<0||shard>=shards)throw ArgumentError('Invalid shard');
  final depth=protocol=='time'?25:5;
  final budget=protocol=='time'?250:2000;
  final data=GameData.fromParts(File('data/cards/catalog.json').readAsStringSync(),
    [File('data/rotations/online_capture.json').readAsStringSync()],revision:4);
  final rotation=data.rotations['online_capture']!;
  final model=NeuralModel(jsonDecode(File('assets/models/eval_small.json').readAsStringSync()) as Map<String,dynamic>);
  if(!model.compatibleGame(Game.start(data,rotation,seed:1,trainingSubset:true)))throw StateError('Model incompatible');
  final rows=<Map<String,dynamic>>[];
  final watch=Stopwatch()..start();
  for(int pair=shard;pair<pairs;pair+=shards){
    // Separate held-out deal seed ranges for the two protocols.
    final seed=1100000000+(protocol=='time'?0:1000000)+pair*7919;
    for(final qSeat in (pair.isEven?[0,1]:[1,0])){
      var g=Game.start(data,rotation,seed:seed,trainingSubset:true);
      final seats=[Random(seed^0x13579),Random(seed^0x24680)];
      final stats=[for(int p=0;p<2;p++)<String,int>{
        'choices':0,'forced':0,'depth_sum':0,'depth_zero':0,'below_target':0,
        'nodes':0,'q_nodes':0,'microseconds':0,'over_budget':0,
      }];
      int decisions=0;
      while(g.winner<0&&decisions<500){
        final p=g.actor,s=stats[p],legal=g.legal();
        if(legal.length==1){
          s['forced']=s['forced']!+1;
          g=g.afterLegal(legal.single);decisions++;continue;
        }
        final t=Stopwatch()..start();
        final result=sampledDecision(GameObservation.fromGame(g,p),p,depth,
          Random(seats[p].nextInt(1<<30)),model.score,
          worlds:2,millis:budget,iterative:true,quiescence:p==qSeat);
        t.stop();
        if(!legal.contains(result.move))throw StateError('Illegal search action');
        s['choices']=s['choices']!+1;
        s['depth_sum']=s['depth_sum']!+result.depth;
        s['depth_zero']=s['depth_zero']!+(result.depth==0?1:0);
        s['below_target']=s['below_target']!+(result.depth<depth?1:0);
        s['nodes']=s['nodes']!+result.nodes;
        s['q_nodes']=s['q_nodes']!+result.quiescenceNodes;
        s['microseconds']=s['microseconds']!+t.elapsedMicroseconds;
        s['over_budget']=s['over_budget']!+(t.elapsedMicroseconds>budget*1000?1:0);
        g=g.afterLegal(result.move);decisions++;
      }
      rows.add({'pair':pair,'seed':seed,'q_seat':qSeat,'winner':g.winner,
        'decisions':decisions,'q':stats[qSeat],'legacy':stats[1-qSeat]});
    }
    // Preserve completed games if a job is interrupted; aggregate rejects missing pairs.
    File('study_${protocol}_$shard.json').writeAsStringSync(jsonEncode({
      'protocol':protocol,'shard':shard,'pairs':pairs,'depth':depth,'budget_ms':budget,
      'worlds':2,'model':'small','rows':rows}));
    if(rows.length%20==0)stdout.writeln('$protocol shard $shard: ${rows.length} games, ${watch.elapsed.inSeconds}s');
  }
  stdout.writeln('Completed $protocol shard $shard: ${rows.length} games');
}
