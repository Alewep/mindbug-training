import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import '../../lib/data/game_data.dart';
import '../../lib/engine/game_engine.dart';
import '../../lib/ai/search.dart';
import 'generate.dart' as gen;

typedef Eval = double Function(Game,int);
double heuristic(Game g,int p){
  if(g.winner>=0)return g.winner==2?0:g.winner==p?1:-1;
  return (evaluate(g,p)/65).clamp(-.99,.99).toDouble();
}
class Model{
  final List<String> tokens,phases;
  final List<double> scales;
  final List<int> arch;
  final List<Float64List> weights=[],biases=[];
  late final Map<String,int> index;
  int calls=0,micros=0;
  Model(Map<String,dynamic> j):
    tokens=List<String>.from(j['tokens']),phases=List<String>.from(j['phases']),
    scales=(j['stat_scale'] as List).map((x)=>(x as num).toDouble()).toList(),
    arch=List<int>.from(j['architecture']){
    index={for(int i=0;i<tokens.length;i++)tokens[i]:i};
    if(j['schema']!=2||arch.first!=573||arch.last!=1||
       jsonEncode(j['stat_names'])!=jsonEncode(gen.statNames)||
       jsonEncode(phases)!=jsonEncode(gen.phases))throw StateError('Incompatible model');
    final w=j['weights'] as List;
    for(int l=0;l<arch.length-1;l++){
      final rows=w[l*2] as List;
      final b=(w[l*2+1] as List).single as List;
      if(rows.length!=arch[l]||b.length!=arch[l+1])throw StateError('Shape mismatch');
      weights.add(Float64List.fromList([for(final row in rows)for(final x in row as List)(x as num).toDouble()]));
      biases.add(Float64List.fromList(b.map((x)=>(x as num).toDouble()).toList()));
      if(weights.last.length!=arch[l]*arch[l+1])throw StateError('Shape mismatch');
    }
  }
  double score(Game g,int p){
    if(g.winner>=0)return g.winner==2?0:g.winner==p?1:-1;
    final timer=Stopwatch()..start();
    final s=gen.encode(g,p),x=<int,double>{};
    void put(int k,double v){if(v!=0)x.update(k,(a)=>a+v,ifAbsent:()=>v);}
    final stats=s['stats'] as List;
    for(int i=0;i<scales.length;i++){put(i,(stats[i] as num)/scales[i]);}
    final ph=phases.indexOf(s['phase'] as String);
    if(ph>=0)put(scales.length+ph,1);
    int off=scales.length+phases.length,n=tokens.length;
    for(final z in ['hand','ownDiscard','oppDiscard','pending','source']){
      final v=s[z];
      final cards=v is List?v:v==null?const[]:[v];
      for(final t in cards){put(off+index[t]!,1);}
      off+=n;
    }
    for(final z in ['ownBoard','oppBoard']){
      for(final row in s[z] as List){
        final k=off+index[row[0]]!*6;
        put(k,1);put(k+1,(row[1] as num)/10);put(k+2,(row[2] as num)/3);
        for(int i=3;i<6;i++)put(k+i,(row[i] as num).toDouble());
      }
      off+=6*n;
    }
    var a=Float64List.fromList(biases[0]);
    final w=weights[0];
    for(final e in x.entries){
      final k=e.key*arch[1];
      for(int j=0;j<a.length;j++){a[j]+=e.value*w[k+j];}
    }
    for(int j=0;j<a.length;j++){a[j]=max(0.0,a[j]);}
    for(int l=1;l<weights.length;l++){
      final b=Float64List.fromList(biases[l]),w=weights[l];
      for(int i=0;i<a.length;i++){
        if(a[i]==0)continue;
        final k=i*b.length;
        for(int j=0;j<b.length;j++){b[j]+=a[i]*w[k+j];}
      }
      if(l<weights.length-1){for(int j=0;j<b.length;j++){b[j]=max(0.0,b[j]);}}
      a=b;
    }
    calls++;micros+=timer.elapsedMicroseconds;
    return (2/(1+exp(-a.single.clamp(-30,30)))-1).clamp(-.99,.99).toDouble();
  }
}
double look(Game g,int p,Eval score){
  if(g.winner>=0)return score(g,p);
  final moves=g.legal();if(moves.isEmpty)return score(g,p);
  double best=g.actor==p?-double.infinity:double.infinity;
  for(final m in moves){
    final v=score(g.after(m),p);
    best=g.actor==p?max(best,v):min(best,v);
  }
  return best;
}
Move choose(Game g,Random rng,Eval score){
  final p=g.actor,legal=g.legal();
  if(legal.length==1)return legal.single;
  final obs=GameObservation.fromGame(g,p),sums=List<double>.filled(legal.length,0);
  for(int s=0;s<2;s++){
    final sampled=obs.sample(rng);
    for(int i=0;i<legal.length;i++){sums[i]+=look(sampled.after(legal[i]),p,score);}
  }
  int best=0;
  for(int i=1;i<legal.length;i++){if(sums[i]>sums[best])best=i;}
  return legal[best];
}
void main(List<String> args){
  final pairs=args.isEmpty?100:int.parse(args[0]);
  final data=GameData.parse(File('data/snapshots/v1.json').readAsStringSync());
  final rotation=data.rotations.values.first;
  final small=Model(jsonDecode(File('lab_out/eval_small.json').readAsStringSync()) as Map<String,dynamic>);
  final deep=Model(jsonDecode(File('lab_out/eval_deep.json').readAsStringSync()) as Map<String,dynamic>);
  final evals=<String,Eval>{'heuristic':heuristic,'small':small.score,'deep':deep.score};
  final results=<Map<String,dynamic>>[];
  final random=Random(8820031);
  // Seeds disjoint from the self-play seed sequence.
  final seeds=List.generate(pairs,(_)=> (1<<30)+random.nextInt(1<<29));
  for(final names in [['small','heuristic'],['deep','heuristic'],['deep','small']]){
    int win=0,loss=0,draw=0,capped=0;
    final pairScores=<double>[];
    final watch=Stopwatch()..start();
    for(int i=0;i<pairs;i++){
      double points=0;bool complete=true;
      for(int side=0;side<2;side++){
        var g=Game.start(data,rotation,trainingSubset:true,seed:seeds[i]);
        final rng=Random(seeds[i]+17);
        for(int step=0;step<300&&g.winner<0;step++){
          final name=g.actor==side?names[0]:names[1];
          g=g.after(choose(g,rng,evals[name]!));
        }
        if(g.winner<0){capped++;complete=false;}
        else if(g.winner==2){draw++;points+=.5;}
        else if(g.winner==side){win++;points++;}
        else{loss++;}
      }
      if(complete)pairScores.add(points/2);
      if((i+1)%25==0)stdout.writeln('Tournament ${names.join(" vs ")} ${i+1}/$pairs');
    }
    final n=pairScores.length;
    final mean=n==0?0.0:pairScores.reduce((a,b)=>a+b)/n;
    final variance=n<2?0.0:pairScores.map((x)=>pow(x-mean,2).toDouble()).reduce((a,b)=>a+b)/(n-1);
    final margin=n<2?1.0:1.96*sqrt(variance/n);
    final report={'a':names[0],'b':names[1],'wins':win,'losses':loss,'draws':draw,'capped':capped,
      'complete_pairs':n,'paired_score':mean,'approx_95_ci':[max(0.0,mean-margin),min(1.0,mean+margin)],
      'seconds':watch.elapsedMilliseconds/1000};
    results.add(report);stdout.writeln('MATCH_RESULT ${jsonEncode(report)}');
  }
  final report={'pairs_per_match':pairs,'search':'same depth-2, two sampled worlds for all agents, no actual hidden identities',
    'matches':results,'inference':{for(final (name,m) in [('small',small),('deep',deep)])name:{
      'calls':m.calls,'mean_microseconds':m.calls==0?0:m.micros/m.calls}},
    'note':'Experimental rotation and shallow search, not full ISMCTS Elo. Timing includes feature encoding.'};
  File('lab_out/tournament.json').writeAsStringSync(jsonEncode(report));
  stdout.writeln('TOURNAMENT_RESULT ${jsonEncode(report)}');
}
