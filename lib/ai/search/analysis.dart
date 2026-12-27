part of '../search.dart';

/// Complete root evaluations at a common horizon. Unlike the opponent search,
/// this intentionally does not prune whole root actions: every legal action
/// needs a comparable score for coaching.
class ActionEstimate {
  final Move move;
  final double score;
  final double? shallowScore;
  const ActionEstimate(this.move,this.score,{this.shallowScore});
  double? get shallowPercent=>shallowScore==null?null:(shallowScore!+1)*50;
  double get percent=>(score+1)*50;
}
class PositionAnalysis {
  final List<ActionEstimate> actions;
  final double baseline;
  final int depth,nodes,worlds,elapsedMs,quiescenceNodes;
  final bool neural;
  const PositionAnalysis(this.actions,this.baseline,this.depth,this.nodes,this.worlds,this.elapsedMs,this.neural,{this.quiescenceNodes=0});
  double get baselinePercent=>(baseline+1)*50;
  ActionEstimate get best=>actions.first;
  ActionEstimate? forMove(Move move){
    for(final a in actions){if(a.move==move)return a;}
    return null;
  }
}
class AnalysisRequest {
  final GameObservation observation;
  final NeuralModel? model;
  final int depth,seed,worlds;
  final int? millis;
  final bool quiescence;
  const AnalysisRequest(this.observation,{this.model,this.depth=4,this.millis=1000,this.seed=0,this.worlds=4,this.quiescence=true});
}
PositionAnalysis analyzePosition(AnalysisRequest request){
  final obs=request.observation,p=obs.viewer,roots=obs.legal;
  if(roots.isEmpty)throw StateError('No legal action');
  final watch=Stopwatch()..start(),rng=Random(request.seed);
  final worlds=List.generate(request.worlds.clamp(1,16).toInt(),(_)=>obs.sample(rng));
  final model=request.model;
  if(model!=null&&!model.compatibleGame(worlds.first))throw StateError('Incompatible model');
  final PositionScore score=model?.score??heuristicScore;
  final baseline=worlds.fold<double>(0,(sum,g)=>sum+score(g,p))/worlds.length;
  int nodes=0,completed=0;
  void tick(){
    nodes++;
    if(nodes>1000000||(request.millis!=null&&(nodes==1||(nodes&31)==0)&&watch.elapsedMilliseconds>=request.millis!))throw _Timeout();
  }
  final trees=List.generate(worlds.length,(_)=>_SampleTree(p,score,tick,request.quiescence));
  final children=[for(final g in worlds)[for(final m in roots)g.afterLegal(m)]];
  // Legacy reference is kept for reproducible benchmarks. The normal analysis
  // publishes only completed horizons with every root evaluated to a quiet leaf.
  List<double>? scores,shallow;
  if(!request.quiescence){
    scores=[for(int i=0;i<roots.length;i++)
      children.fold<double>(0,(sum,row)=>sum+score(row[i],p))/worlds.length];
    shallow=List<double>.of(scores);
    nodes=roots.length*worlds.length;completed=1;
  }
  for(int d=request.quiescence?1:2;d<=request.depth;d++){
    final next=List<double>.filled(roots.length,0);
    try{
      if(request.millis!=null&&watch.elapsedMilliseconds>=request.millis!)break;
      for(int w=0;w<worlds.length;w++){
        for(int i=0;i<roots.length;i++){
          next[i]+=trees[w].look(children[w][i],d-1,double.negativeInfinity,double.infinity);
        }
      }
      scores=next.map((s)=>s/worlds.length).toList();
      shallow??=List<double>.of(scores);
      completed=d;
    }on _Timeout{break;}
  }
  if(scores==null)throw StateError('No complete stabilized analysis within budget');
  final values=scores;
  final order=List.generate(roots.length,(i)=>i)..sort((a,b){
    final cmp=values[b].compareTo(values[a]);return cmp==0?a.compareTo(b):cmp;
  });
  return PositionAnalysis([for(final i in order)ActionEstimate(roots[i],values[i],shallowScore:shallow![i])],
    baseline,completed,nodes,worlds.length,watch.elapsedMilliseconds,model!=null,quiescenceNodes:trees.fold<int>(0,(n,t)=>n+t.qNodes));
}
void _analysisWorker((SendPort,AnalysisRequest) input){
  try{input.$1.send(analyzePosition(input.$2));}
  catch(e){input.$1.send(e.toString());}
}
/// Separate cancellable worker; no full Game is sent across the analysis boundary.
class AnalysisJob{
  final ReceivePort _port=ReceivePort();
  final Completer<PositionAnalysis?> _result=Completer<PositionAnalysis?>();
  Isolate? _isolate;
  bool _cancelled=false;
  Future<PositionAnalysis?> run(AnalysisRequest request)async{
    if(_cancelled)return null;
    final subscription=_port.listen((value){
      if(_result.isCompleted)return;
      if(value is PositionAnalysis){_result.complete(value);}
      else{_result.completeError(StateError(value.toString()));}
    });
    try{
      _isolate=await Isolate.spawn(_analysisWorker,(_port.sendPort,request));
      if(_cancelled){_isolate?.kill(priority:Isolate.immediate);return null;}
      return await _result.future;
    }finally{_isolate?.kill();_port.close();await subscription.cancel();}
  }
  void cancel(){
    _cancelled=true;_isolate?.kill(priority:Isolate.immediate);_port.close();
    if(!_result.isCompleted)_result.complete(null);
  }
}

