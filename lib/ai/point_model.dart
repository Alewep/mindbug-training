import 'dart:math';
import '../engine/game_engine.dart';
import 'point_features.dart';

/// Offline experimental model; exported PyTorch weights, no native dependency.
class PointModel {
  final Map<String,dynamic> schema;
  final Map<String,dynamic> weights;
  final List<int> mapping;
  final Map<String,List<List<double>>> matrices={};
  final Map<String,List<double>> vectors={};
  PointModel(Map<String,dynamic> j):schema=Map<String,dynamic>.from(j['schema'] as Map),weights=Map<String,dynamic>.from(j['weights'] as Map),mapping=List<int>.from(j['weights']['mapping']){
    if(schema['schema']!=1||schema['cards'].length!=32||schema['card_features'].join(',')!=cardFeatureNames.join(',')||schema['primitives'].join(',')!=primitiveTypes.join(',')||schema['tasks'].join(',')!=taskTypes.join(',')||schema['globals'].join(',')!=globalNames.join(','))throw StateError('Incompatible Point model');
    for(final e in weights.entries){
      if(e.key=='mapping')continue;
      final v=e.value as List;
      if(v.first is List){matrices[e.key]=[for(final row in v)[for(final x in row as List)(x as num).toDouble()]];}
      else{vectors[e.key]=[for(final x in v)(x as num).toDouble()];}
    }
  }
  bool compatibleGame(Game g){
    final cards=g.pool.keys.toList()..sort();
    return g.dataRevision==schema['data_revision']&&g.rotationId==schema['rotation_id']&&g.rotationRevision==schema['rotation_revision']&&cards.join(',')==schema['cards'].join(',')&&g.pool.entries.every((e)=>schema['pool'][e.key]==e.value);
  }
  static List<double> zero(int n)=>List<double>.filled(n,0);
  static List<double> numbers(List x)=>[for(final v in x)(v as num).toDouble()];
  List<double> embed(String k,int i)=>matrices[k]![i];
  List<double> linear(String k,List<double> x,{bool relu=false}){
    final w=matrices['$k.weight']!,b=vectors['$k.bias']!;
    final y=List<double>.of(b);
    for(int i=0;i<y.length;i++){
      double a=y[i];final row=w[i];
      for(int j=0;j<x.length;j++){a+=row[j]*x[j];}
      y[i]=relu&&a<0?0:a;
    }
    return y;
  }
  static double sigmoid(double x)=>1/(1+exp(-x.clamp(-40,40)));
  static double tanh(double x)=>2*sigmoid(2*x)-1;
  List<double> gru(String k,List<List<double>> xs,int n){
    var h=zero(n);
    final wi=matrices['$k.weight_ih_l0']!,wh=matrices['$k.weight_hh_l0']!,bi=vectors['$k.bias_ih_l0']!,bh=vectors['$k.bias_hh_l0']!;
    for(final x in xs){
      final a=List<double>.of(bi),b=List<double>.of(bh);
      for(int i=0;i<3*n;i++){
        for(int j=0;j<x.length;j++){a[i]+=wi[i][j]*x[j];}
        for(int j=0;j<n;j++){b[i]+=wh[i][j]*h[j];}
      }
      h=[for(int i=0;i<n;i++) (() {
        final r=sigmoid(a[i]+b[i]),z=sigmoid(a[n+i]+b[n+i]);
        final candidate=tanh(a[2*n+i]+r*b[2*n+i]);
        return (1-z)*candidate+z*h[i];
      })()];
    }
    return h;
  }
  static List<double> sum(List<List<double>> xs,int n){
    final y=zero(n);for(final x in xs){for(int i=0;i<n;i++){y[i]+=x[i];}}return y;
  }
  ({double value,List<double> policy}) infer(Map<String,dynamic> state){
    final points=<List<double>>[];
    for(final raw in state['cards'] as List){
      final c=raw as List;points.add(linear('point',[...embed('card_id.weight',(c[0] as num).toInt()),...numbers(c.sublist(1))],relu:true));
    }
    final table=[zero(32),...points];
    final mx=zero(32);for(final x in points){for(int j=0;j<32;j++){mx[j]=max(mx[j],x[j]);}}
    List<double> atom(int type,int source,int target,double actor,double n)=>linear('atom',[...embed('primitive.weight',type),...table[source],...table[target],actor,n],relu:true);
    final tasks=<List<double>>[];
    for(final raw in state['tasks'] as List){
      final t=raw as Map;final kind=t['kind'] as int;
      final a=atom(mapping[kind],t['source'] as int,0,(t['actor'] as num).toDouble(),(t['n'] as num).toDouble());
      final refs=sum([for(final id in t['refs'] as List)table[id as int]],32);
      final defs=sum([for(final id in t['defs'] as List)embed('card_id.weight',id as int)],16);
      tasks.add(linear('task',[...a,...embed('task_id.weight',kind),...refs,...defs],relu:true));
    }
    final ctx=linear('context',[...mx,...sum(points,32),...gru('pile',tasks,16),...numbers(state['global'] as List)],relu:true);
    final value=sigmoid(linear('value.2',linear('value.0',ctx,relu:true)).single);
    final logits=<double>[];
    for(final raw in state['actions'] as List){
      final a=raw as Map;
      final atoms=[for(final raw in a['atoms'] as List) (() {
        final x=raw as List;return atom((x[0] as num).toInt(),(x[1] as num).toInt(),(x[2] as num).toInt(),(x[3] as num).toDouble(),(x[4] as num).toDouble());
      })()];
      final e=a['mode']==1?gru('sequence',atoms,32):a['mode']==2?sum(atoms,32):atoms.single;
      logits.add(linear('policy.2',linear('policy.0',[...ctx,...e],relu:true)).single);
    }
    if(logits.isEmpty)return (value:value,policy:<double>[]);
    final highest=logits.reduce(max),es=[for(final x in logits)exp(x-highest)],total=es.fold<double>(0,(s,x)=>s+x);
    return (value:value,policy:[for(final x in es)x/total]);
  }
  double score(Game g,int p){
    if(g.winner>=0)return g.winner==2?0:g.winner==p?1:-1;
    final actor=g.actor,v=2*infer(pointEncode(g,actor,policy:false).data).value-1;
    return actor==p?v:-v;
  }
}
