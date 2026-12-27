import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../../../lib/data/game_data.dart';
import '../../../lib/engine/game_engine.dart';
import '../../../lib/ai/search.dart';
import '../../../lib/ai/neural_features.dart';

const shards=40,gamesPerShard=2500,total=100000,depth=2,iterations=600;
Future<void> main(List<String> args)async{
  final shard=int.parse(args[0]),smoke=args.length>1&&args[1]=='smoke';
  if(shard<0||shard>=shards)throw ArgumentError('Invalid shard');
  final count=smoke?60:gamesPerShard;
  final data=GameData.fromParts(File('data/cards/catalog.json').readAsStringSync(),
    [File('data/rotations/online_capture.json').readAsStringSync()],revision:4);
  final rotation=data.rotations['online_capture']!;
  final probe=Game.start(data,rotation,seed:3,trainingSubset:true);
  if(data.cards.length!=32||rotation.total!=46||
      !data.cards.values.every(Game.supports))throw StateError('Incompatible pool');
  final swapped=probe.clone(),hidden=swapped.sides[1].hand,deck=swapped.sides[0].deck;
  final x=hidden.first;hidden[0]=deck.first;deck[0]=x;
  if(jsonEncode(encode(probe,0))!=jsonEncode(encode(swapped,0)))throw StateError('Hidden information leak');
  final dir=Directory(smoke?'lab_out':'shard_out')..createSync(recursive:true);
  final out=File('${dir.path}/positions.jsonl').openWrite();
  final watch=Stopwatch()..start();
  final wins=[0,0,0],splits={'train':0,'validation':0,'test':0};
  int finished=0,capped=0,rows=0,choices=0,explored=0,forced=0,iterationSum=0,pathDepthSum=0,depthSum=0,below=0,fallback=0,nodes=0,qNodes=0;
  try{
    while(finished<count){
      final attempt=finished+capped;
      if(attempt>=count+max(100,count~/10))throw StateError('Too many capped games');
      final id=smoke?finished:shard*gamesPerShard+finished;
      final seed=20261227+shard*10000+attempt+(smoke?1000000:0);
      final rng=Random(seed^0x73519),sampleRng=Random(seed^0x14573);
      final split=id<(smoke?count:total)*2/3?'train':id<(smoke?count:total)*5/6?'validation':'test';
      var g=Game.start(data,rotation,seed:seed,trainingSubset:true);
      final positions=<Map<String,dynamic>>[];
      for(int step=0;step<500&&g.winner<0;step++){
        final p=sampleRng.nextInt(2),legal=g.legal();
        positions.add({'game':id,'split':split,'player':p,'state':encode(g,p)});
        Move move;
        if(legal.length==1){forced++;move=legal.single;}
        else if(rng.nextDouble()<.15){explored++;move=legal[rng.nextInt(legal.length)];}
        else{
          final a=leafIsmcts(SearchRequest.hidden(GameObservation.fromGame(g,g.actor),player:g.actor,depth:depth,millis:null,seed:rng.nextInt(1<<30),quiescence:false),maxIterations:iterations);
          final r=a.result;
          if(a.iterations!=iterations||r.depth>depth||!legal.contains(r.move))throw StateError('Incomplete or illegal teacher search');
          iterationSum+=a.iterations;pathDepthSum+=a.depthSum;
          choices++;depthSum+=r.depth;below+=r.depth<depth?1:0;fallback+=r.depth==0?1:0;
          nodes+=r.nodes;qNodes+=r.quiescenceNodes;move=r.move;
        }
        g=g.afterLegal(move);
      }
      if(g.winner<0){capped++;continue;}
      finished++;wins[g.winner]++;splits[split]=splits[split]!+1;
      positions.shuffle(sampleRng);
      for(final row in positions.take(16)){
        row['target']=g.winner==2 ? 0.5 : g.winner==row['player'] ? 1.0 : 0.0;
        out.writeln(jsonEncode(row));rows++;
      }
      if(finished%100==0){stdout.writeln('Shard $shard: $finished/$count, positions=$rows, P=${depthSum/max(1,choices)}');await out.flush();}
    }
  }finally{await out.close();}
  final meta={'schema':2,'rules_version':neuralRulesVersion,'games_requested':count,'games_finished':finished,
    'games_capped':capped,'games_attempted':finished+capped,'positions':rows,'max_positions_per_game':16,
    'perspective':'random player, not only decision maker','split_games':splits,'wins':wins,
    'seconds':watch.elapsedMilliseconds/1000,'data_revision':data.revision,'rotation_id':rotation.id,
    'rotation_revision':rotation.revision,'pool':probe.pool,'tokens':data.cards.keys.toList()..sort(),
    'phases':neuralPhases,'stat_names':statNames,'stat_scale':neuralStatScale,
    'policy':'leaf ISMCTS heuristic H; P2 no Q; 600 iterations; 15% random',
    'teacher':'H','family':'ISMCTS','generation':1,
    'depth':depth,'budget_ms':null,'iterations_per_choice':iterations,'quiescence':false,'exploration':.15,
    'seed':20261227,'shard':shard,'shards':smoke?1:shards,
    'search':{'choices':choices,'forced':forced,'explored':explored,'depth_sum':depthSum,
      'below_target':below,'fallback':fallback,'nodes':nodes,'q_nodes':qNodes,'iterations':iterationSum,'path_depth_sum':pathDepthSum}};
  File('${dir.path}/dataset.json').writeAsStringSync(jsonEncode(meta));
  stdout.writeln(jsonEncode(meta));
}
