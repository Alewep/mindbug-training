import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../../../lib/data/game_data.dart';
import '../../../lib/engine/game_engine.dart';
import '../../../lib/ai/neural_model.dart';
import '../../../lib/ai/search.dart';

const pairs=200,shards=10;
const protocols=['time50','time250','depth5'];
void main(List<String> args){
  final job=int.parse(args[0]),smoke=args.length>1&&args[1]=='smoke';
  if(job<0||job>=30)throw ArgumentError('Expected job 0–29');
  final protocol=protocols[job~/shards],shard=job%shards;
  final depth=protocol=='depth5'?5:25;
  final int? budget=protocol=='depth5'?null:protocol=='time50'?50:250;
  final maxIterations=protocol=='depth5'?600:1000000;
  final data=GameData.fromParts(File('data/cards/catalog.json').readAsStringSync(),
    [File('data/rotations/online_capture.json').readAsStringSync()],revision:4);
  final rotation=data.rotations['online_capture']!;
  final model=NeuralModel(jsonDecode(File('assets/models/eval_mlp-g2-s.json').readAsStringSync()) as Map<String,dynamic>);
  if(!model.compatibleGame(Game.start(data,rotation,seed:1,trainingSubset:true)))throw StateError('Incompatible model');
  final rows=<Map<String,dynamic>>[];
  for(int pair=shard;pair<(smoke?shard+1:pairs);pair+=shards){
    final seed=1770000000+pair*7919+(smoke?10000000:0);
    for(final seat in (pair.isEven?[0,1]:[1,0])){
      var g=Game.start(data,rotation,seed:seed,trainingSubset:true);
      final rng=[Random(seed^0x73519),Random(seed^0x14573)];
      final stats=[for(int p=0;p<2;p++)<String,int>{'choices':0,'forced':0,'nodes':0,'q_nodes':0,'microseconds':0,'depth_sum':0,'below_target':0,'fallback':0,'iterations':0,'path_depth_sum':0,'node_cap':0,'over_budget':0}];
      int decisions=0;
      while(g.winner<0&&decisions<500){
        final p=g.actor,s=stats[p],legal=g.legal();
        if(legal.isEmpty)throw StateError('No legal action');
        Move move;
        if(legal.length==1){s['forced']=s['forced']!+1;move=legal.single;}
        else{
          final timer=Stopwatch()..start();
          final obs=GameObservation.fromGame(g,p),choiceSeed=rng[p].nextInt(1<<30);
          SearchResult result;
          if(p==seat){
            final a=leafIsmcts(SearchRequest.hidden(obs,player:p,depth:depth,millis:budget,seed:choiceSeed,model:model,quiescence:true),maxIterations:maxIterations);
            result=a.result;
            s['iterations']=s['iterations']!+a.iterations;
            s['path_depth_sum']=s['path_depth_sum']!+a.depthSum;
          }else{
            result=sampledDecision(obs,p,depth,Random(choiceSeed),model.score,worlds:2,millis:budget,iterative:true,quiescence:true);
          }
          timer.stop();
          if(!legal.contains(result.move)||result.depth>depth)throw StateError('Invalid search result');
          s['choices']=s['choices']!+1;
          s['nodes']=s['nodes']!+result.nodes;
          s['q_nodes']=s['q_nodes']!+result.quiescenceNodes;
          s['microseconds']=s['microseconds']!+timer.elapsedMicroseconds;
          s['depth_sum']=s['depth_sum']!+result.depth;
          s['below_target']=s['below_target']!+(result.depth<depth?1:0);
          s['fallback']=s['fallback']!+(result.depth==0?1:0);
          s['node_cap']=s['node_cap']!+(result.nodes>=1000000?1:0);
          s['over_budget']=s['over_budget']!+(budget!=null&&timer.elapsedMicroseconds>budget*1000?1:0);
          move=result.move;
        }
        g=g.afterLegal(move);decisions++;
      }
      rows.add({'pair':pair,'seed':seed,'ismcts_seat':seat,'winner':g.winner,'decisions':decisions,'ismcts':stats[seat],'minimax':stats[1-seat]});
    }
    File('leaf_study_$job.json').writeAsStringSync(jsonEncode({'job':job,'protocol':protocol,'depth':depth,'budget_ms':budget,'max_iterations':maxIterations,'smoke':smoke,'rows':rows}));
    stdout.writeln('$protocol shard $shard: ${rows.length} games');
  }
  if(smoke&&rows.any((r)=>(r['winner'] as int)<0))throw StateError('Smoke incomplete game');
}
