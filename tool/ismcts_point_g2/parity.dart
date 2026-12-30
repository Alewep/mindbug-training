import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../../lib/ai/point_model.dart';
import '../../lib/ai/point_search.dart';
import '../../lib/data/game_data.dart';
import '../../lib/engine/game_engine.dart';
void main(List<String> args){
  final dir=args.isEmpty?'point_result':args.first;
  final model=PointModel(jsonDecode(File('$dir/point-policy-value.json').readAsStringSync()) as Map<String,dynamic>);
  final samples=jsonDecode(File('$dir/parity.json').readAsStringSync()) as List;
  double error=0;
  for(final r in samples){
    final x=model.infer(Map<String,dynamic>.from(r['state'] as Map));
    error=max(error,(x.value-(r['value'] as num)).abs());
    final p=r['policy'] as List;if(x.policy.length!=p.length)throw StateError('Policy shape');
    for(int i=0;i<p.length;i++){error=max(error,(x.policy[i]-(p[i] as num)).abs());}
  }
  if(samples.isEmpty||error>1e-4)throw StateError('Python/Dart mismatch $error');
  final data=GameData.fromParts(File('data/cards/catalog.json').readAsStringSync(),[File('data/rotations/online_capture.json').readAsStringSync()],revision:4);
  final rotation=data.rotations['online_capture']!;
  var g=Game.start(data,rotation,seed:1234,trainingSubset:true);
  if(!model.compatibleGame(g))throw StateError('Model incompatible');
  for(int step=0;step<500&&g.winner<0;step++){
    final legal=g.legal(),p=g.actor;
    final move=legal.length==1?legal.single:pointPuct(GameObservation.fromGame(g,p),p,model,seed:step,millis:null,cap:24).result.move;
    if(!legal.contains(move))throw StateError('Illegal PUCT');
    g=g.afterLegal(move);
  }
  if(g.winner<0)throw StateError('Incomplete smoke game');
  stdout.writeln('PARITY $error, full PUCT game passed');
}
