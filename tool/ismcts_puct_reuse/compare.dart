import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../../lib/data/game_data.dart';
import '../../lib/engine/game_engine.dart';
import '../../lib/ai/neural_model.dart';
import '../../lib/ai/search.dart';

const names=['UCT','PUCT-extra2','PUCT-reuse1','PUCT-reuse2','Minimax'];
final matches=[for(int a=0;a<names.length;a++)for(int b=a+1;b<names.length;b++)(a,b)];
void main(List<String> args){
  final job=int.parse(args[0]),smoke=args.contains('smoke');
  final (a,b)=matches[job];
  final pairs=smoke?2:200;
  const budget=50, depth=25;
  final data=GameData.fromParts(File('data/cards/catalog.json').readAsStringSync(),
    [File('data/rotations/online_capture.json').readAsStringSync()],revision:4);
  final rotation=data.rotations['online_capture']!;
  final model=NeuralModel(jsonDecode(File('assets/models/eval_mlp-g2-s.json').readAsStringSync()) as Map<String,dynamic>);
  final probe=Game.start(data,rotation,seed:1,trainingSubset:true);
  if(!model.compatibleGame(probe))throw StateError('Incompatible model');
  if(smoke){
    final actor=probe.actor, altered=probe.clone();
    final hand=altered.sides[1-actor].hand, deck=altered.sides[actor].deck;
    if(hand.isEmpty||deck.isEmpty)throw StateError('Smoke requires hidden cards');
    final swap=hand.first;hand[0]=deck.first;deck[0]=swap;
    for(final count in [1,2]){
      SearchRequest req(Game g)=>SearchRequest.hidden(GameObservation.fromGame(g,actor),player:actor,depth:5,millis:null,seed:123,model:model,quiescence:false);
      final x=leafPuctReuse(req(probe),priorVisits:count,maxIterations:100);
      final y=leafPuctReuse(req(altered),priorVisits:count,maxIterations:100);
      if(x.iterations!=100||!probe.legal().contains(x.result.move)||x.priorEvaluations<=0||
        x.result.move!=y.result.move||x.result.score!=y.result.score||x.priorEvaluations!=y.priorEvaluations||
        x.result.nodes!=y.result.nodes)throw StateError('Reuse PUCT deterministic hidden-state smoke failed');
    }
  }
  final rows=<Map<String,dynamic>>[];
  for(int pair=0;pair<pairs;pair++){
    final seed=1920000000+pair*7919+(smoke?10000000:0);
    for(final seat in (pair.isEven?[0,1]:[1,0])){
      var g=Game.start(data,rotation,seed:seed,trainingSubset:true);
      final rng=[Random(seed^0x73519),Random(seed^0x14573)];
      final stats=[for(int p=0;p<2;p++)<String,int>{'choices':0,'forced':0,'nodes':0,'microseconds':0,'depth_sum':0,'fallback':0,'iterations':0,'path_depth_sum':0,'prior_evaluations':0,'over_budget':0}];
      int decisions=0;
      while(g.winner<0&&decisions<500){
        final p=g.actor,s=stats[p],agent=p==seat?a:b,legal=g.legal();
        if(legal.isEmpty)throw StateError('No legal action');
        Move move;
        if(legal.length==1){s['forced']=s['forced']!+1;move=legal.single;}
        else{
          final timer=Stopwatch()..start(),obs=GameObservation.fromGame(g,p),choiceSeed=rng[p].nextInt(1<<30);
          final req=SearchRequest.hidden(obs,player:p,depth:depth,millis:budget,seed:choiceSeed,model:model,quiescence:false);
          SearchResult r;
          if(agent==0){
            final t=leafIsmcts(req);
            r=t.result;s['iterations']=s['iterations']!+t.iterations;s['path_depth_sum']=s['path_depth_sum']!+t.depthSum;
          }else if(agent==1){
            final t=leafPuct(req,guided:true);
            r=t.result;s['iterations']=s['iterations']!+t.iterations;s['path_depth_sum']=s['path_depth_sum']!+t.depthSum;
            s['prior_evaluations']=s['prior_evaluations']!+t.priorEvaluations;
          }else if(agent==2||agent==3){
            final t=leafPuctReuse(req,priorVisits:agent-1);
            r=t.result;s['iterations']=s['iterations']!+t.iterations;s['path_depth_sum']=s['path_depth_sum']!+t.depthSum;
            s['prior_evaluations']=s['prior_evaluations']!+t.priorEvaluations;
          }else{
            r=sampledDecision(obs,p,depth,Random(choiceSeed),model.score,worlds:2,millis:budget,iterative:true,quiescence:false);
          }
          timer.stop();
          if(!legal.contains(r.move)||r.depth>depth||r.quiescenceNodes!=0)throw StateError('Invalid search');
          s['choices']=s['choices']!+1;
          s['nodes']=s['nodes']!+r.nodes;
          s['microseconds']=s['microseconds']!+timer.elapsedMicroseconds;
          s['depth_sum']=s['depth_sum']!+r.depth;
          s['fallback']=s['fallback']!+(r.depth==0?1:0);
          s['over_budget']=s['over_budget']!+(timer.elapsedMicroseconds>budget*1000?1:0);
          move=r.move;
        }
        g=g.afterLegal(move);decisions++;
      }
      rows.add({'pair':pair,'seed':seed,'a_seat':seat,'winner':g.winner,'decisions':decisions,'a_stats':stats[seat],'b_stats':stats[1-seat]});
    }
    if((pair+1)%10==0||smoke)stdout.writeln('${names[a]} vs ${names[b]}: ${pair+1}/$pairs pairs');
    if((pair+1)%10==0||pair+1==pairs)File('reuse_$job.json').writeAsStringSync(jsonEncode({'job':job,'a':a,'b':b,'names':names,'depth':depth,'budget_ms':budget,'smoke':smoke,'rows':rows}));
  }
  if(smoke&&rows.any((r)=>(r['winner'] as int)<0))throw StateError('Incomplete smoke game');
}
