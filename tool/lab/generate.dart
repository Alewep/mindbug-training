import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../../lib/data/game_data.dart';
import '../../lib/engine/game_engine.dart';
import '../../lib/ai/search.dart';

const phases=['turn','mindbug','allocate','quick','hunter','block','fury','discard4','discard_self','sacrifice','deathOrder'];
const statNames=['own_hp','own_mindbugs','own_hand_count','own_deck_count','own_board_count','own_discard_count',
  'opp_hp','opp_mindbugs','opp_hidden_hand_count','opp_hidden_deck_count','opp_board_count','opp_discard_count',
  'active_is_self','actor_is_self','turn','pending_octonite_count','unused_hidden_count','total_hidden_count'];
Map<String,dynamic> encode(Game g,int p){
  List<Object> board(int i)=>[for(final c in g.sides[i].board)
    [c.def.id,g.power(c,i),c.tokens,c.spent?1:0,g.suppressed(c,i)?1:0,c.tempSneaky?1:0]];
  final dealt=g.sides.fold<int>(0,(n,s)=>n+s.hand.length+s.deck.length+s.board.length+s.discard.length)+(g.pending==null?0:1);
  final unused=g.pool.values.fold<int>(0,(n,v)=>n+v)-dealt;
  final visible=[...g.sides[p].hand,for(final s in g.sides)...s.board,for(final s in g.sides)...s.discard,if(g.pending!=null)g.pending!];
  String? source;
  if(g.queue.isNotEmpty){for(final c in visible){if(c.uid==g.queue.first.id){source=c.def.id;break;}}}
  return {
    'stats':[for(final i in [p,1-p]) ...[
      g.sides[i].hp,g.sides[i].bugs,g.sides[i].hand.length,g.sides[i].deck.length,
      g.sides[i].board.length,g.sides[i].discard.length],
      g.active==p?1:0,g.actor==p?1:0,g.turn,
      g.queue.isEmpty?0:g.queue.first.n,unused,
      g.sides[1-p].hand.length+g.sides[0].deck.length+g.sides[1].deck.length+unused],
    'phase':g.phase,
    'hand':[for(final c in g.sides[p].hand)c.def.id]..sort(),
    'ownBoard':board(p),'oppBoard':board(1-p),
    'ownDiscard':[for(final c in g.sides[p].discard)c.def.id]..sort(),
    'oppDiscard':[for(final c in g.sides[1-p].discard)c.def.id]..sort(),
    'pending':g.pending?.def.id,'source':source,
  };
}
double look(Game g,int player){
  if(g.winner>=0)return evaluate(g,player);
  final moves=g.legal();
  if(moves.isEmpty)return evaluate(g,player);
  double best=g.actor==player?-double.infinity:double.infinity;
  for(final m in moves){
    final v=evaluate(g.after(m),player);
    best=g.actor==player?max(best,v):min(best,v);
  }
  return best;
}
Move choose(Game g,Random rng){
  final p=g.actor, legal=g.legal();
  if(legal.length==1)return legal.single;
  if(rng.nextDouble()<.15)return legal[rng.nextInt(legal.length)];
  final obs=GameObservation.fromGame(g,p);
  final sums=List<double>.filled(legal.length,0);
  for(int s=0;s<2;s++){
    final sampled=obs.sample(rng);
    for(int i=0;i<legal.length;i++){sums[i]+=look(sampled.after(legal[i]),p);}
  }
  int best=0;
  for(int i=1;i<legal.length;i++){if(sums[i]>sums[best])best=i;}
  return legal[best];
}
Future<void> main(List<String> args) async{
  final total=args.isEmpty?100000:int.parse(args[0]);
  if(total<50||total>100000)throw ArgumentError('games: 50..100000');
  final data=GameData.parse(File('data/snapshots/v1.json').readAsStringSync());
  final rotation=data.rotations.values.first;
  final dir=Directory('lab_out')..createSync(recursive:true);
  final out=File('${dir.path}/positions.jsonl').openWrite();
  final rng=Random(20261226);
  final sampleRng=Random(72931);
  final watch=Stopwatch()..start();
  final probe=Game.start(data,rotation,trainingSubset:true,seed:3);
  final swapped=probe.clone();
  final hidden=swapped.sides[1].hand, deck=swapped.sides[0].deck;
  final x=hidden.first;hidden[0]=deck.first;deck[0]=x;
  if(jsonEncode(encode(probe,0))!=jsonEncode(encode(swapped,0)))throw StateError('Hidden information leak');
  final stats=encode(probe,0)['stats'] as List;
  if(stats[8]!=5||stats[3]!=5||stats[9]!=5||stats[17]!=15+stats[16])throw StateError('Hidden counts incorrect');
  int finished=0,capped=0,rows=0;
  final wins=[0,0,0];
  final splits={'train':0,'validation':0,'test':0};
  try{
    for(int id=0;id<total;id++){
      var g=Game.start(data,rotation,trainingSubset:true,seed:rng.nextInt(1<<30));
      final split=id<total*2/3?'train':id<total*5/6?'validation':'test';
      final positions=<Map<String,dynamic>>[];
      for(int step=0;step<300&&g.winner<0;step++){
        final p=sampleRng.nextInt(2);
        positions.add({'game':id,'split':split,'player':p,'state':encode(g,p)});
        g=g.after(choose(g,rng));
      }
      if(g.winner<0){capped++;continue;}
      finished++;wins[g.winner]++;splits[split]=splits[split]!+1;
      // Uniform random positions across each completed game; separate RNG from policy.
      positions.shuffle(sampleRng);
      for(final row in positions.take(16)){
        row['target']=g.winner == 2 ? 0.5 : (g.winner == row['player'] ? 1.0 : 0.0);
        out.writeln(jsonEncode(row));rows++;
      }
      if((id+1)%1000==0){stdout.writeln('Games ${id+1}/$total, positions=$rows');await out.flush();}
    }
  }finally{await out.close();}
  final meta={'schema':1,'games_requested':total,'games_finished':finished,'games_capped':capped,
    'positions':rows,'max_positions_per_game':16,'perspective':'random player, not only decision maker','split_games':splits,'wins':wins,'seconds':watch.elapsedMilliseconds/1000,
    'data_revision':data.revision,'rotation_id':rotation.id,'rotation_revision':rotation.revision,
    'pool':probe.pool,'tokens':data.cards.keys.toList()..sort(),'phases':phases,'stat_names':statNames,
    'policy':'15% random, 2 sampled worlds, depth 2 heuristic','seed':20261226};
  File('${dir.path}/dataset.json').writeAsStringSync(jsonEncode(meta));
  stdout.writeln(jsonEncode(meta));
}
