import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../../../lib/data/game_data.dart';
import '../../../lib/engine/game_engine.dart';
import '../../../lib/ai/neural_model.dart';
import '../../../lib/ai/search.dart';

const pairs=200, names=['MM/MM-S','MM/MM-L','MM/IS-S','MM/IS-L','IS/MM-S','IS/MM-L','IS/IS-S','IS/IS-L'];
final matches=[for(int a=0;a<8;a++)for(int b=a+1;b<8;b++)(a,b)];
void main(List<String> args){
  final job=int.parse(args[0]),smoke=args.length>1&&args[1]=='smoke';
  if(job<0||job>=56)throw ArgumentError('Invalid job');
  final mode=job<28?'depth2':'time50',depth=job<28?2:25;
  final int? budget=job<28?null:50;
  final cap=job<28?600:1000000;
  final (a,b)=matches[job%28];
  final data=GameData.fromParts(File('data/cards/catalog.json').readAsStringSync(),[File('data/rotations/online_capture.json').readAsStringSync()],revision:4);
  final rotation=data.rotations['online_capture']!;
  final models=[for(final path in ['assets/models/eval_small.json','assets/models/eval_deep.json','research/generations/ismcts/g01/eval_mlp-ismcts-g1-s.json','research/generations/ismcts/g01/eval_mlp-ismcts-g1-l.json'])NeuralModel(jsonDecode(File(path).readAsStringSync()) as Map<String,dynamic>)];
  if(!models.every((m)=>m.compatibleGame(Game.start(data,rotation,seed:1,trainingSubset:true))))throw StateError('Incompatible model');
  final rows=<Map<String,dynamic>>[];
  final watch=Stopwatch()..start();
  for(int pair=0;pair<(smoke?2:pairs);pair++){
    final seed=1880000000+pair*7919+(smoke?10000000:0);
    for(final seat in (pair.isEven?[0,1]:[1,0])){
      var g=Game.start(data,rotation,seed:seed,trainingSubset:true);
      final rng=[Random(seed^0x73519),Random(seed^0x14573)];
      final stats=[for(int p=0;p<2;p++)<String,int>{'choices':0,'forced':0,'nodes':0,'q_nodes':0,'microseconds':0,'depth_sum':0,'below_target':0,'fallback':0,'iterations':0,'path_depth_sum':0,'node_cap':0,'over_budget':0}];
      int decisions=0;
      while(g.winner<0&&decisions<500){
        final p=g.actor,s=stats[p],agent=p==seat?a:b,legal=g.legal();
        if(legal.isEmpty)throw StateError('No legal move');
        Move move;
        if(legal.length==1){s['forced']=s['forced']!+1;move=legal.single;}
        else{
          final timer=Stopwatch()..start(),obs=GameObservation.fromGame(g,p),choiceSeed=rng[p].nextInt(1<<30),model=models[agent%4];
          SearchResult r;
          if(agent>=4){
            final t=leafIsmcts(SearchRequest.hidden(obs,player:p,depth:depth,millis:budget,seed:choiceSeed,model:model,quiescence:false),maxIterations:cap);
            r=t.result;
            s['iterations']=s['iterations']!+t.iterations;
            s['path_depth_sum']=s['path_depth_sum']!+t.depthSum;
            if(budget==null&&t.iterations!=cap)throw StateError('Incomplete ISMCTS iterations');
          }else{
            r=sampledDecision(obs,p,depth,Random(choiceSeed),model.score,worlds:2,millis:budget,iterative:true,quiescence:false);
          }
          timer.stop();
          if(!legal.contains(r.move)||r.depth>depth||r.quiescenceNodes!=0)throw StateError('Invalid result');
          s['choices']=s['choices']!+1;
          s['nodes']=s['nodes']!+r.nodes;
          s['microseconds']=s['microseconds']!+timer.elapsedMicroseconds;
          s['depth_sum']=s['depth_sum']!+r.depth;
          s['below_target']=s['below_target']!+(r.depth<depth?1:0);
          s['fallback']=s['fallback']!+(r.depth==0?1:0);
          s['node_cap']=s['node_cap']!+(r.nodes>=1000000?1:0);
          s['over_budget']=s['over_budget']!+(budget!=null&&timer.elapsedMicroseconds>budget*1000?1:0);
          move=r.move;
        }
        g=g.afterLegal(move);decisions++;
      }
      rows.add({'pair':pair,'seed':seed,'a_seat':seat,'winner':g.winner,'decisions':decisions,'a_stats':stats[seat],'b_stats':stats[1-seat]});
    }
    if((pair+1)%10==0||smoke)stdout.writeln('$mode ${names[a]} vs ${names[b]}: ${pair+1} pairs');
    if((pair+1)%10==0||smoke||pair+1==pairs)File('cross_$job.json').writeAsStringSync(jsonEncode({'job':job,'mode':mode,'a':a,'b':b,'names':names,'depth':depth,'budget_ms':budget,'cap':cap,'quiescence':false,'smoke':smoke,'seconds':watch.elapsedMilliseconds/1000,'rows':rows}));
  }
  if(smoke&&rows.any((r)=>(r['winner'] as int)<0))throw StateError('Incomplete smoke game');
}
