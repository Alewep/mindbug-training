import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../../lib/data/game_data.dart';
import '../../lib/engine/game_engine.dart';
import '../../lib/ai/neural_model.dart';
import '../../lib/ai/search.dart';
import '../../lib/ai/erpv_features.dart';
import '../../lib/ai/erpv_model.dart';
import '../../lib/ai/erpv_search.dart';

import '../protocol.dart';
import '../generation.dart';
Future<void> generate(List<String> args,{required GenerationConfig config})async{
  final protocol=LabProtocol.load(config.raw['protocol'] as String),cfg=protocol.data,search=protocol.generation;
  final shards=cfg['shards'] as int,gamesPerShard=cfg['games_per_shard'] as int,iterations=search['iterations'] as int,depth=search['depth'] as int;
  final total=cfg['games'] as int,smokeGames=cfg['smoke_games'] as int;
  final shard=int.parse(args[0]),smoke=args.contains('smoke');
  if(shard<0||shard>=shards)throw ArgumentError('Invalid shard');
  final count=smoke?smokeGames:gamesPerShard;
  final data=GameData.fromParts(File('data/cards/catalog.json').readAsStringSync(),
    [File('data/rotations/online_capture.json').readAsStringSync()],revision:cfg['revision'] as int);
  final rotation=data.rotations[cfg['rotation']]!;
  final teacher=config.raw['teacher'] as Map;
  if(teacher['family']!='ismcts'||!['UCT','PUCT'].contains(teacher['algorithm'])||search['millis']!=null)throw StateError('Unsupported teacher or timed search');
  final weights=jsonDecode(File(config.teacherPath).readAsStringSync()) as Map<String,dynamic>;
  final model=teacher['architecture']=='ERPV'?null:NeuralModel(weights);
  final net=teacher['architecture']=='ERPV'?ErpvNet(weights):null;
  final probe=Game.start(data,rotation,seed:3,trainingSubset:true);
  if(!(net?.compatibleGame(probe)??model!.compatibleGame(probe))||probe.pool.length!=cfg['card_types']||rotation.total!=cfg['copies'])throw StateError('Incompatible teacher/pool');
  final p=probe.actor,swapped=probe.clone(),hidden=swapped.sides[1-p].hand,deck=swapped.sides[p].deck;
  final x=hidden.first;hidden[0]=deck.first;deck[0]=x;
  if(jsonEncode(erpvEncode(probe,p).data)!=jsonEncode(erpvEncode(swapped,p).data))throw StateError('Hidden information leak');
  final dir=Directory('erpv_data')..createSync(recursive:true);
  final out=File('${dir.path}/shard_${shard.toString().padLeft(2,'0')}.jsonl').openWrite();
  int finished=0,capped=0,rows=0,searches=0,explored=0,forced=0,iterationSum=0;
  final wins=[0,0,0],splitCounts=<String,int>{};
  final watch=Stopwatch()..start();
  try{
    while(finished<count){
      final attempt=finished+capped;
      if(attempt>=count+max(100,count~/10))throw StateError('Too many capped games');
      final id=shard*gamesPerShard+finished;
      final seed=(cfg['seed'] as int)+shard*(cfg['shard_seed_stride'] as int)+attempt+(smoke?(cfg['smoke_seed_offset'] as int):0);
      final rng=Random(seed^0x73519),sampleRng=Random(seed^0x14573),teacherRng=Random(seed^0x84137);
      final split=protocol.split(id,smoke?smokeGames:total);
      var g=Game.start(data,rotation,seed:seed,trainingSubset:true);
      final positions=<Map<String,dynamic>>[];
      for(int step=0;step<(cfg['max_decisions'] as int)&&g.winner<0;step++){
        final p=g.actor,encoding=erpvEncode(g,p),legal=encoding.moves;
        if(legal.isEmpty)throw StateError('Empty legal list');
        late List<double> visits;
        late Move move;
        if(legal.length==1){forced++;move=legal.single;visits=[1.0];}
        else{
          final obs=GameObservation.fromGame(g,p);
          if(obs.legal.length!=legal.length||List.generate(legal.length,(i)=>obs.legal[i]==legal[i]).any((x)=>!x))throw StateError('Observation legal order mismatch');
          final teacherSeed=teacherRng.nextInt(1<<30);
          final a=teacher['algorithm']=='PUCT'?erpvPuct(obs,p,net!,seed:teacherSeed,depth:depth,millis:null,cap:iterations,cpuct:(protocol.search['puct_c'] as num).toDouble(),onRootVisits:(v){visits=v;}):leafIsmcts(SearchRequest.hidden(obs,player:p,depth:depth,millis:null,seed:teacherSeed,model:model,quiescence:search['quiescence'] as bool),maxIterations:iterations,leafScore:net?.score,onRootVisits:(v){visits=v;});
          if(a.iterations!=iterations||!legal.contains(a.result.move)||visits.length!=legal.length||visits.any((v)=>!v.isFinite||v<0)||visits.fold<double>(0,(s,v)=>s+v)<=0)throw StateError('Invalid teacher search');
          searches++;iterationSum+=a.iterations;
          if(rng.nextDouble()<(cfg['exploration'] as num)){explored++;move=legal[rng.nextInt(legal.length)];}else{move=a.result.move;}
        }
        final sum=visits.fold<double>(0,(s,v)=>s+v);
        positions.add({'game':id,'split':split,'player':p,'state':encoding.data,'policy':[for(final v in visits)v/sum]});
        g=g.afterLegal(move);
      }
      if(g.winner<0){capped++;continue;}
      finished++;wins[g.winner]++;splitCounts.update(split,(v)=>v+1,ifAbsent:()=>1);
      positions.shuffle(sampleRng);
      for(final row in positions.take(cfg['max_positions_per_game'] as int)){
        row['value']=g.winner == 2 ? 0.5 : (g.winner == row['player'] ? 1.0 : 0.0);
        out.writeln(jsonEncode(row));rows++;
      }
      if(finished%100==0){stdout.writeln('Shard $shard $finished/$count rows=$rows');await out.flush();}
    }
  }finally{await out.close();}
  final meta={'schema':1,'shard':shard,'smoke':smoke,'games':finished,'capped':capped,'rows':rows,'splits':splitCounts,'wins':wins,
    'teacher':teacher['agent'],'protocol':protocol.raw,'iterations':iterations,'depth':depth,'searches':searches,'iteration_sum':iterationSum,'explored':explored,'forced':forced,'seconds':watch.elapsedMilliseconds/1000,
    'cards':probe.pool.keys.toList()..sort(),'primitives':primitiveTypes,'tasks':taskTypes,'card_features':cardFeatureNames,'globals':globalNames,'pool':probe.pool,'data_revision':cfg['revision'],'rotation_id':rotation.id,'rotation_revision':rotation.revision};
  File('${dir.path}/meta_${shard.toString().padLeft(2,'0')}.json').writeAsStringSync(jsonEncode(meta));
  stdout.writeln('DATASET '+jsonEncode(meta));
}
