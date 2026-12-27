import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../lib/data/game_data.dart';
import '../lib/engine/game_engine.dart';
import '../lib/ai/neural_model.dart';
import '../lib/ai/search.dart';

void main(List<String> args){
  if(args.length!=2||!['mlp-g2-s','mlp-g2-l'].contains(args[0])||!['0','1'].contains(args[1]))throw ArgumentError('Expected G2 model ID and Q flag');
  final id=args[0],q=args[1]=='1';
  const depths=[1,3,5,7,9];
  final data=GameData.fromParts(File('data/cards/catalog.json').readAsStringSync(),
    [File('data/rotations/online_capture.json').readAsStringSync()],revision:4);
  final rotation=data.rotations['online_capture']!;
  final model=NeuralModel(jsonDecode(File('assets/models/eval_$id.json').readAsStringSync()) as Map<String,dynamic>);
  final rows=<Map<String,dynamic>>[];
  // Screenshot: turn 7, player 1 HP/2 bugs, AI 3 HP/0 bugs.
  // Six-card hand, of which five visible; own two discard identities unknown.
  // These are plausible reconstructions, not the historical game.
  for(int variant=0;variant<24;variant++){
    final g=Game.start(data,rotation,seed:1,trainingSubset:true);
    final bag=<Unit>[for(final side in g.sides)...side.hand,...g.sides[0].deck,...g.sides[1].deck,...g.unused];
    final own=g.sides[0],opp=g.sides[1];
    for(final s in g.sides){s.hand.clear();s.deck.clear();s.board.clear();s.discard.clear();}
    g.unused.clear();
    Unit take(String id){
      final i=bag.indexWhere((c)=>c.def.id==id);
      if(i<0)throw StateError('Missing $id');
      return bag.removeAt(i);
    }
    own.hp=1;own.bugs=2;opp.hp=3;opp.bugs=0;
    own.board.add(take('olive_drones'));
    opp.board.addAll([take('vanilla_annihilator'),take('melon_master')]);
    own.hand.addAll([for(final id in ['peach_guardian','eighth_gardener','cinnamon_monk','bionic_cauliflower','grape_sentinel'])take(id)]);
    bag.shuffle(Random(57100+variant));
    Unit next()=>bag.removeLast();
    own.hand.add(next());own.discard.addAll([next(),next()]);
    for(int i=0;i<5;i++){opp.hand.add(next());}
    for(int i=0;i<4;i++){opp.deck.add(next());}
    g.unused.addAll(bag);g.active=0;g.turn=7;g.queue..clear()..add(const Task('turn',0));
    final obs=GameObservation.fromGame(g,0);
    for(final requested in depths){
      final a=analyzePosition(AnalysisRequest(obs,model:model,depth:requested,millis:null,seed:18000+variant,worlds:4,quiescence:q));
      rows.add({'variant':variant,'model':id,'quiescence':q,'requested_depth':requested,'sixth':own.hand.last.def.id,'discard':own.discard.map((c)=>c.def.id).toList(),
        'depth':a.depth,'ms':a.elapsedMs,'nodes':a.nodes,'q_nodes':a.quiescenceNodes,
        'best':g.label(a.best.move),'actions':[for(final e in a.actions){'kind':e.move.kind,'uid':e.move.a,'card':g.card(e.move.a)?.def.id,'label':g.label(e.move),'percent':e.percent}]});
    }
  }
  final summary=<Map<String,dynamic>>[];
  for(final requested in depths){
    final all=rows.where((r)=>r['requested_depth']==requested).toList();
    final complete=all.where((r)=>r['depth']==requested).toList();
    final reached=<String,int>{};
    for(final r in all){
      final k=r['depth'].toString();
      reached[k]=(reached[k]??0)+1;
    }
    List<Map<String,dynamic>> actions(Map<String,dynamic> r)=>(r['actions'] as List).cast<Map<String,dynamic>>();
    Map<String,dynamic> drone(Map<String,dynamic> r)=>actions(r).singleWhere((a)=>a['kind']=='attack'&&a['card']=='olive_drones');
    double mean(Iterable<num> values)=>values.reduce((a,b)=>a+b)/values.length;
    final actionsByCard=<String,List<double>>{};
    for(final r in complete){
      // Duplicate card identities in a hand are counted once per variant,
      // taking the best legal action involving that card identity.
      final byCard=<String,double>{};
      for(final a in actions(r)){
        final k="${a['kind']}:${a['card']}",v=(a['percent'] as num).toDouble();
        byCard[k]=max(byCard[k]??double.negativeInfinity,v);
      }
      for(final e in byCard.entries){actionsByCard.putIfAbsent(e.key,()=>[]).add(e.value);}
    }
    final result={
      'model':id,'quiescence':q,'requested_depth':requested,'completed':complete.length,
      'total':all.length,'reached':reached,
      'drone_mean':complete.isEmpty?null:mean(complete.map((r)=>drone(r)['percent'] as num)),
      'drone_best':complete.where((r)=>actions(r).first['kind']=='attack'&&actions(r).first['card']=='olive_drones').length,
      'drone_tied_best':complete.where((r)=>((actions(r).first['percent'] as num)-(drone(r)['percent'] as num)).abs()<1e-8).length,
      'mean_gap':complete.isEmpty?null:mean(complete.map((r)=>(actions(r).first['percent'] as num)-(drone(r)['percent'] as num))),
      'best_counts':{for(final label in complete.map((r)=>r['best']).toSet())label.toString():complete.where((r)=>r['best']==label).length},
      'mean_ms':mean(all.map((r)=>r['ms'] as num)),
      'complete_action_means':{for(final e in actionsByCard.entries)e.key:{'n':e.value.length,'mean':mean(e.value)}},
    };
    summary.add(result);
    stdout.writeln('DEPTH_RESULT ${jsonEncode(result)}');
  }
  final report={'variants':24,'worlds':4,'requested_depths':depths,'model':id,'quiescence':q,'budget_ms':null,'summary':summary,'rows':rows};
  File('screenshot_benchmark.json').writeAsStringSync(jsonEncode(report));
  stdout.writeln('Completed ${rows.length} analyses for $id Q=$q');
}
