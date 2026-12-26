import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindbug_training/data/game_data.dart';
import 'package:mindbug_training/engine/game_engine.dart';
import 'package:mindbug_training/ai/neural_model.dart';
import 'package:mindbug_training/ai/neural_features.dart';
import 'package:mindbug_training/ai/search.dart';

/// Independent implementation of the original exported observation encoding.
double reference(NeuralModel model,Game g,int p){
  if(g.winner>=0)return g.winner==2?0:g.winner==p?1:-1;
  final s=encode(g,p),x=List<double>.filled(model.arch.first,0);
  final stats=s['stats'] as List;
  for(int i=0;i<stats.length;i++){x[i]=(stats[i] as num)/model.scales[i];}
  x[model.scales.length+model.phases.indexOf(g.phase)]=1;
  final n=model.tokens.length;
  int off=model.scales.length+model.phases.length;
  for(final z in ['hand','ownDiscard','oppDiscard','pending','source']){
    final v=s[z];final list=v is List?v:v==null?const[]:[v];
    for(final id in list){x[off+model.index[id]!]++;}
    off+=n;
  }
  for(final z in ['ownBoard','oppBoard']){
    for(final row in s[z] as List){
      final k=off+model.index[row[0]]!*6;
      x[k]++;x[k+1]+=(row[1] as num)/10;x[k+2]+=(row[2] as num)/3;
      for(int i=3;i<6;i++){x[k+i]+=(row[i] as num).toDouble();}
    }
    off+=6*n;
  }
  var a=x;
  for(int l=0;l<model.weights.length;l++){
    final b=model.biases[l].toList(),w=model.weights[l];
    for(int i=0;i<a.length;i++){for(int j=0;j<b.length;j++){b[j]+=a[i]*w[i*b.length+j];}}
    if(l<model.weights.length-1){for(int j=0;j<b.length;j++){b[j]=max(0.0,b[j]);}}
    a=b;
  }
  return (2/(1+exp(-a.single.clamp(-30,30)))-1).clamp(-.99,.99).toDouble();
}
void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  late GameData data;
  late List<NeuralModel> models;
  setUpAll(()async{
    data=GameData.fromParts(await rootBundle.loadString('data/cards/catalog.json'),
      [await rootBundle.loadString('data/rotations/online_capture.json')],revision:4);
    models=[for(final id in ['small','deep'])NeuralModel(jsonDecode(await rootBundle.loadString('assets/models/eval_$id.json')) as Map<String,dynamic>)];
  });
  Game start(int seed)=>Game.start(data,data.rotations['online_capture']!,seed:seed,trainingSubset:true);
  test('Fast search transitions preserve complete game state, source, legal moves and public events',(){
    final rng=Random(620);
    for(int seed=0;seed<20;seed++){
      var g=start(seed);
      for(int step=0;step<150&&g.winner<0;step++){
        final before=g.key,legal=g.legal(),m=legal[rng.nextInt(legal.length)];
        final normal=g.after(m),fast=g.afterLegal(m);
        expect(fast.key,normal.key);expect(fast.legal(),normal.legal());
        expect(fast.history,isEmpty);expect(g.key,before);
        for(final p in [0,1])expect(jsonEncode(encode(fast,p)),jsonEncode(encode(normal,p)));
        g=normal;
      }
    }
  });
  test('Fused neural inference matches independent dense reference with actual trained weights',(){
    final rng=Random(981);
    for(int seed=0;seed<10;seed++){
      var g=start(seed);
      for(int step=0;step<80&&g.winner<0;step++){
        for(final model in models){for(final p in [0,1]){
          expect(model.score(g,p),closeTo(reference(model,g,p),1e-10));
        }}
        final legal=g.legal();g=g.after(legal[rng.nextInt(legal.length)]);
      }
    }
  });
  test('Optimized sampled search agrees with exhaustive search at depths 1 through 4',(){
    final model=models.first;
    for(int seed=0;seed<4;seed++){
      final g=start(seed),p=g.actor,obs=GameObservation.fromGame(g,p),roots=g.legal();
      double exact(Game state,int left){
        if(left==0||state.winner>=0)return model.score(state,p);
        final legal=state.legal();
        if(legal.isEmpty)return model.score(state,p);
        final scores=legal.map((m)=>exact(state.after(m),left-1));
        return state.actor==p?scores.reduce(max):scores.reduce(min);
      }
      for(int depth=1;depth<=4;depth++){
        final random=Random(11),worlds=List.generate(2,(_)=>obs.sample(random));
        final expected=[for(final root in roots)worlds.map((w)=>exact(w.after(root),depth-1)).reduce((a,b)=>a+b)/2];
        final result=sampledDecision(obs,p,depth,Random(11),model.score,iterative:true);
        expect(result.depth,depth);
        expect(result.score,closeTo(expected.reduce(max),1e-10));
        expect(expected[roots.indexOf(result.move)],closeTo(expected.reduce(max),1e-10));
      }
    }
  });
}
