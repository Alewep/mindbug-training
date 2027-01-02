import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../../lib/data/game_data.dart';
import '../../lib/engine/game_engine.dart';
import '../../lib/ai/search.dart';
import '../../lib/ai/neural_model.dart';
import '../../lib/ai/neural_features.dart';

import '../protocol.dart';
import '../generation.dart';
Future<void> generate(List<String> args,{required GenerationConfig config})async{
  final protocol=LabProtocol.load(config.raw['protocol'] as String),cfg=protocol.data,settings=protocol.generation;
  final shards=cfg['shards'] as int,gamesPerShard=cfg['games_per_shard'] as int,total=cfg['games'] as int,depth=settings['depth'] as int;
  final teacherConfig=config.raw['teacher'] as Map;
  if(teacherConfig['family']!='minimax'||teacherConfig['algorithm']!='MINIMAX'||settings['millis']!=null)throw StateError('Unsupported teacher or timed search');
  final shard=int.parse(args[0]),smoke=args.length>1&&args[1]=='smoke';
  if(shard<0||shard>=shards)throw ArgumentError('Invalid shard');
  final count=smoke?(cfg['smoke_games'] as int):gamesPerShard;
  final data=GameData.fromParts(File('data/cards/catalog.json').readAsStringSync(),
    [File('data/rotations/online_capture.json').readAsStringSync()],revision:4);
  final rotation=data.rotations['online_capture']!;
  final teacher=NeuralModel(jsonDecode(File(config.teacherPath).readAsStringSync()) as Map<String,dynamic>);
  final probe=Game.start(data,rotation,seed:3,trainingSubset:true);
  if(!teacher.compatibleGame(probe)||data.cards.length!=32||rotation.total!=46||
      !data.cards.values.every(Game.supports))throw StateError('Incompatible teacher or pool');
  final swapped=probe.clone(),hidden=swapped.sides[1].hand,deck=swapped.sides[0].deck;
  final x=hidden.first;hidden[0]=deck.first;deck[0]=x;
  if(jsonEncode(encode(probe,0))!=jsonEncode(encode(swapped,0)))throw StateError('Hidden information leak');
  final dir=Directory(smoke?'lab_out':'mlp_data')..createSync(recursive:true);
  final out=File('${dir.path}/positions.jsonl').openWrite();
  final watch=Stopwatch()..start();
  final wins=[0,0,0],splits={'train':0,'validation':0,'test':0};
  int finished=0,capped=0,rows=0,choices=0,explored=0,forced=0,depthSum=0,below=0,fallback=0,nodes=0,qNodes=0;
  try{
    while(finished<count){
      final attempt=finished+capped;
      if(attempt>=count+max(100,count~/10))throw StateError('Too many capped games');
      final id=smoke?finished:shard*gamesPerShard+finished;
      final seed=(cfg['seed'] as int)+shard*(cfg['shard_seed_stride'] as int)+attempt+(smoke?(cfg['smoke_seed_offset'] as int):0);
      final rng=Random(seed^0x73519),sampleRng=Random(seed^0x14573);
      final split=protocol.split(id,smoke?count:total);
      var g=Game.start(data,rotation,seed:seed,trainingSubset:true);
      final positions=<Map<String,dynamic>>[];
      for(int step=0;step<(cfg['max_decisions'] as int)&&g.winner<0;step++){
        final p=g.actor,legal=g.legal();
        positions.add({'game':id,'split':split,'player':p,'state':encode(g,p)});
        Move move;
        if(legal.length==1){forced++;move=legal.single;}
        else if(rng.nextDouble()<(cfg['exploration'] as num)){explored++;move=legal[rng.nextInt(legal.length)];}
        else{
          final r=sampledDecision(GameObservation.fromGame(g,g.actor),g.actor,depth,rng,teacher.score,
            worlds:settings['worlds'] as int,millis:null,iterative:false,quiescence:settings['quiescence'] as bool);
          if(r.depth!=depth)throw StateError('Teacher did not complete requested depth');
          choices++;depthSum+=r.depth;below+=r.depth<depth?1:0;fallback+=r.depth==0?1:0;
          nodes+=r.nodes;qNodes+=r.quiescenceNodes;move=r.move;
        }
        g=g.afterLegal(move);
      }
      if(g.winner<0){capped++;continue;}
      finished++;wins[g.winner]++;splits[split]=splits[split]!+1;
      positions.shuffle(sampleRng);
      for(final row in positions.take(cfg['max_positions_per_game'] as int)){
        row['target']=g.winner==2 ? 0.5 : g.winner==row['player'] ? 1.0 : 0.0;
        out.writeln(jsonEncode(row));rows++;
      }
      if(finished%100==0){stdout.writeln('Shard $shard: $finished/$count, positions=$rows, P=${depthSum/max(1,choices)}');await out.flush();}
    }
  }finally{await out.close();}
  final meta={'schema':2,'rules_version':neuralRulesVersion,'games_requested':count,'games_finished':finished,
    'games_capped':capped,'games_attempted':finished+capped,'positions':rows,'max_positions_per_game':cfg['max_positions_per_game'],
    'perspective':'actor','split_games':splits,'wins':wins,
    'seconds':watch.elapsedMilliseconds/1000,'data_revision':data.revision,'rotation_id':rotation.id,
    'rotation_revision':rotation.revision,'pool':probe.pool,'tokens':data.cards.keys.toList()..sort(),
    'phases':neuralPhases,'stat_names':statNames,'stat_scale':neuralStatScale,
    'policy':'fixed-depth teacher self-play',
    'teacher':teacherConfig['agent'],'protocol':protocol.raw,'teacher_architecture':teacher.arch,
    'depth':depth,'budget_ms':null,'worlds':settings['worlds'],'quiescence':settings['quiescence'],'exploration':cfg['exploration'],
    'seed':cfg['seed'],'shard':shard,'shards':smoke?1:shards,
    'search':{'choices':choices,'forced':forced,'explored':explored,'depth_sum':depthSum,
      'below_target':below,'fallback':fallback,'nodes':nodes,'q_nodes':qNodes}};
  File('${dir.path}/dataset.json').writeAsStringSync(jsonEncode(meta));
  stdout.writeln(jsonEncode(meta));
}
