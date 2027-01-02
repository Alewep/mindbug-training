import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../../lib/data/game_data.dart';
import '../../lib/engine/game_engine.dart';
import '../../lib/ai/neural_model.dart';
import '../../lib/ai/erpv_model.dart';
import '../../lib/ai/erpv_search.dart';
import '../../lib/ai/search.dart';
import '../protocol.dart';
import '../generation.dart';

// Current generation adapters. Add new model adapters here, without changing
// the runner, seeds, seat balance, or budget.
void main(List<String> args){
  final config=GenerationConfig.load(args.first),matches=config.matches;
  if(!['erpv','mlp'].contains(config.backend))throw StateError('Unsupported tournament backend');
  final protocol=LabProtocol.load(config.raw['protocol'] as String),cfg=protocol.data,ev=protocol.evaluation;
  final modes=(ev['modes'] as Map).keys.cast<String>().toList();
  final smoke=args.contains('smoke'),job=int.parse(args[1]);
  final pairCount=ev['pairs_per_match'] as int,perShard=ev['pairs_per_shard'] as int;
  if(pairCount%perShard!=0)throw StateError('Uneven pair shards');
  final shards=pairCount~/perShard;
  if(job<0||job>=modes.length*matches.length*shards)throw ArgumentError('Invalid job');
  final mode=modes[job~/(matches.length*shards)],match=job~/shards%matches.length,shard=job%shards;
  final (a,b)=matches[match];
  final settings=protocol.mode(mode),depth=settings['depth'] as int,cap=settings['iterations'] as int;
  if(settings['millis']!=null)throw StateError('Timed tournament forbidden');
  final data=GameData.fromParts(File('data/cards/catalog.json').readAsStringSync(),[File('data/rotations/online_capture.json').readAsStringSync()],revision:cfg['revision'] as int);
  final rotation=data.rotations[cfg['rotation']]!;
  final teacher=config.raw['teacher'] as Map, previous=teacher['agent'] as String;
  NeuralModel loadMlp(String path)=>NeuralModel(jsonDecode(File(path).readAsStringSync()) as Map<String,dynamic>);
  final old=teacher['architecture']=='ERPV'?null:loadMlp(config.teacherPath);
  final oldNet=teacher['architecture']=='ERPV'?ErpvNet(jsonDecode(File(config.teacherPath).readAsStringSync()) as Map<String,dynamic>):null;
  final ErpvNet? next=config.backend=='erpv'?ErpvNet(jsonDecode(File('erpv_result/erpv-net.json').readAsStringSync()) as Map<String,dynamic>):null;
  final models=<String,NeuralModel>{if(old!=null)previous:old};
  if(config.backend=='mlp'){
    for(final id in config.raw['candidates'] as List){
      final name=(id as String).contains('-MLP-S-')?'small':'deep';
      models[id]=loadMlp('lab_out/eval_$name.json');
    }
  }
  final probe=Game.start(data,rotation,seed:1,trainingSubset:true);
  if(!models.values.every((m)=>m.compatibleGame(probe))||(next!=null&&!next.compatibleGame(probe))||(oldNet!=null&&!oldNet.compatibleGame(probe)))throw StateError('Incompatible model');
  final rows=<Map<String,dynamic>>[];
  final watch=Stopwatch()..start();
  for(int i=0;i<(smoke?2:perShard);i++){
    final pair=shard*perShard+i,seed=(ev['seed'] as int)+pair*(ev['seed_stride'] as int)+(smoke?(ev['smoke_seed_offset'] as int):0);
    for(final seat in (pair.isEven?[0,1]:[1,0])){
      var g=Game.start(data,rotation,seed:seed,trainingSubset:true);
      final rng=[Random(seed^0x73519),Random(seed^0x14573)];
      final stats=[for(int p=0;p<2;p++)<String,int>{'choices':0,'forced':0,'nodes':0,'iterations':0,'depth_sum':0,'path_depth_sum':0,'microseconds':0,'fallback':0,'over_budget':0}];
      int decisions=0;
      while(g.winner<0&&decisions<(cfg['max_decisions'] as int)){
        final p=g.actor,s=stats[p],agent=p==seat?a:b,legal=g.legal();
        if(legal.isEmpty)throw StateError('No legal move');
        Move move;
        if(legal.length==1){s['forced']=s['forced']!+1;move=legal.single;}
        else{
          final timer=Stopwatch()..start(),obs=GameObservation.fromGame(g,p),choiceSeed=rng[p].nextInt(1<<30);
          late final SearchResult r;
          int iterations=0,depthSum=0;
          if(config.backend=='mlp'){
            r=sampledDecision(obs,p,depth,Random(choiceSeed),models[agent]!.score,worlds:protocol.generation['worlds'] as int,millis:null,iterative:false,quiescence:ev['quiescence'] as bool);
            if(r.depth!=depth)throw StateError('Fixed minimax depth not reached');
          }else{
            final result=agent.startsWith('UCT-')
              ?leafIsmcts(SearchRequest.hidden(obs,player:p,depth:depth,millis:null,seed:choiceSeed,model:agent==previous?old:null,quiescence:ev['quiescence'] as bool),maxIterations:cap,leafScore:agent==previous?oldNet?.score:next!.score)
              :erpvPuct(obs,p,agent==previous?oldNet!:next!,seed:choiceSeed,depth:depth,millis:null,cap:cap,cpuct:(protocol.search['puct_c'] as num).toDouble(),guided:!agent.startsWith('PUCT-UNIFORM-'));
            r=result.result;iterations=result.iterations;depthSum=result.depthSum;
            if(iterations!=cap)throw StateError('Fixed iteration budget not reached');
          }
          timer.stop();
          if(!legal.contains(r.move)||r.depth>depth||r.quiescenceNodes!=0)throw StateError('Invalid search');
          s['choices']=s['choices']!+1;s['nodes']=s['nodes']!+r.nodes;
          s['iterations']=s['iterations']!+iterations;s['depth_sum']=s['depth_sum']!+r.depth;
          s['path_depth_sum']=s['path_depth_sum']!+depthSum;s['microseconds']=s['microseconds']!+timer.elapsedMicroseconds;
          s['fallback']=s['fallback']!+(r.depth==0?1:0);
          move=r.move;
        }
        g=g.afterLegal(move);decisions++;
      }
      rows.add({'pair':pair,'seed':seed,'a_seat':seat,'winner':g.winner,'decisions':decisions,'a_stats':stats[seat],'b_stats':stats[1-seat]});
    }
    stdout.writeln('$mode $a vs $b pair $pair');
  }
  if(smoke&&rows.any((r)=>(r['winner'] as int)<0))throw StateError('Incomplete smoke game');
  Directory('lab_matches').createSync(recursive:true);
  File('lab_matches/match_$job.json').writeAsStringSync(jsonEncode({'protocol':protocol.raw,'generation':config.key,'job':job,'mode':mode,'a':a,'b':b,'smoke':smoke,'seconds':watch.elapsedMilliseconds/1000,'rows':rows}));
}
