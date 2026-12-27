import 'dart:async';
import 'dart:isolate';
import 'dart:math';
import '../engine/game_engine.dart';
import '../shared/cards/card_view_data.dart';
import 'neural_model.dart';

enum AiMode { local, minimax, hidden, sampled, random }
class SearchRequest {
  final Game? full;
  final GameObservation? observation;
  final int player, depth, seed;
  final int? millis;
  final NeuralModel? model;
  final bool sampled,quiescence;
  SearchRequest.full(this.full,{required this.player,required this.depth,required this.millis,this.seed=0,this.model,this.quiescence=true}):observation=null,sampled=false;
  SearchRequest.hidden(this.observation,{required this.player,required this.depth,required this.millis,this.seed=0,this.model,this.sampled=false,this.quiescence=true}):full=null;
}
class SearchResult {
  final Move move;
  final double score;
  final int nodes,depth,quiescenceNodes;
  final String method;
  const SearchResult(this.move,this.score,this.nodes,this.depth,this.method,{this.quiescenceNodes=0});
}

double evaluate(Game g,int p){
  if(g.winner>=0)return g.winner==2?0:g.winner==p?100000:-100000;
  double value(int i){
    final s=g.sides[i];
    double v=s.hp*12.0+s.bugs*6.0+s.hand.length*1.7+s.deck.length*.65;
    for(final c in s.board){
      v+=3+g.power(c,i)*.65+c.tokens*.65;
      if(g.has(c,i,CardKeyword.frenzy))v+=3;
      if(g.has(c,i,CardKeyword.poisonous))v+=2.5;
      if(g.has(c,i,CardKeyword.sneaky))v+=2.8;
      if(g.has(c,i,CardKeyword.hunter))v+=1.1;
      if(g.has(c,i,CardKeyword.tough)&&!c.spent)v+=2.6;
    }
    return v;
  }
  return value(p)-value(1-p);
}
class _Timeout implements Exception{}
/// Resolve the current action at the nominal horizon, never stand pat inside
/// an effect. The safety limit aborts the iteration rather than scoring a
/// partially resolved position.
const int maxQuiescenceDecisions=64;
double _quiesce(Game g,int player,PositionScore score,double alpha,double beta,
    void Function() tick,void Function() extension,[int remaining=maxQuiescenceDecisions]){
  tick();
  if(g.winner>=0||g.phase=='turn')return score(g,player);
  if(remaining==0)throw _Timeout();
  extension();
  final moves=g.legal();
  if(moves.isEmpty)throw StateError('Unresolved phase without a legal decision: ${g.phase}');
  final maximizing=g.actor==player;
  double best=maximizing?double.negativeInfinity:double.infinity;
  for(final m in moves){
    final v=_quiesce(g.afterLegal(m),player,score,alpha,beta,tick,extension,remaining-1);
    if(maximizing){best=max(best,v);alpha=max(alpha,best);}
    else{best=min(best,v);beta=min(beta,best);}
    if(alpha>=beta)break;
  }
  return best;
}
class _Entry{
  final int depth,flag;
  final double score;
  final Move? best;
  const _Entry(this.depth,this.score,this.flag,this.best);
}
class _Minimax {
  final int player;
  final int? budget;
  final NeuralModel? model;
  final bool quiescence;
  double score(Game g)=>g.winner>=0||model==null?evaluate(g,player):1000*model!.score(g,player);
  final Stopwatch watch=Stopwatch()..start();
  final Map<String,_Entry> table={};
  int nodes=0,qNodes=0;
  _Minimax(this.player,this.budget,this.model,this.quiescence);
  void tick(){
    nodes++;
    if(nodes>1000000||(budget!=null&&(nodes==1||(nodes&31)==0)&&watch.elapsedMilliseconds>=budget!))throw _Timeout();
  }
  List<Move> ordered(Game g,Move? preferred){
    final moves=g.legal().toList();
    double rank(Move m){
      if(m==preferred)return 100000;
      if(m.kind=='mindbug'||m.kind=='action')return 20;
      final c=g.card(m.a);
      if(m.kind=='attack'||m.kind=='play'||m.kind=='block')return 5+(c?.def.power??0).toDouble();
      return 0;
    }
    moves.sort((a,b)=>rank(b).compareTo(rank(a)));return moves;
  }
  double search(Game g,int depth,double alpha,double beta){
    if(depth<=0&&quiescence)return _quiesce(g,player,(state,_)=>score(state),alpha,beta,tick,()=>qNodes++);
    tick();
    if(depth<=0||g.winner>=0)return score(g);
    final key=g.key, entry=table[key],a0=alpha,b0=beta;
    if(entry!=null&&entry.depth==depth){
      if(entry.flag==0)return entry.score;
      if(entry.flag==1)alpha=max(alpha,entry.score);
      if(entry.flag==2)beta=min(beta,entry.score);
      if(alpha>=beta)return entry.score;
    }
    final maximizing=g.actor==player;
    double best=maximizing?double.negativeInfinity:double.infinity;
    Move? bestMove;
    for(final m in ordered(g,entry?.best)){
      final v=search(g.afterLegal(m),depth-1,alpha,beta);
      if((maximizing&&v>best)||(!maximizing&&v<best)){best=v;bestMove=m;}
      if(maximizing){alpha=max(alpha,best);}else{beta=min(beta,best);}
      if(alpha>=beta)break;
    }
    if(bestMove==null)return score(g);
    if(table.length<40000)table[key]=_Entry(depth,best,best<=a0?2:best>=b0?1:0,bestMove);
    return best;
  }
  SearchResult run(Game g,int maxDepth){
    final moves=g.legal();
    if(moves.isEmpty)throw StateError('No legal action');
    Move best=moves.first;
    double bestScore=0;int completed=0;
    for(int d=1;d<=maxDepth;d++){
      try{
        double candidateScore=double.negativeInfinity;Move candidate=best;
        for(final m in ordered(g,best)){
          final v=search(g.afterLegal(m),d-1,candidateScore,double.infinity);
          if(v>candidateScore){candidateScore=v;candidate=m;}
        }
        best=candidate;bestScore=candidateScore;completed=d;
        if(bestScore.abs()>=100000)break;
      }on _Timeout{break;}
    }
    return SearchResult(best,bestScore,nodes,completed,quiescence?'Minimax αβ + Q':'Minimax αβ',quiescenceNodes:qNodes);
  }
}
class _Arm {
  int visits=0,available=0;
  double total=0;
}
/// Information-set tree, with root determinizations sampled from the sanitized observation.
/// Each node uses the acting player's observation, not the complete hidden state.
/// Experimental: root sampling does not re-determinize at opponent nodes.
SearchResult hiddenSearch(SearchRequest r){
  final obs=r.observation!,random=Random(r.seed),watch=Stopwatch()..start();
  final roots=obs.legal;
  if(roots.isEmpty)throw StateError('No legal action');
  final tree=<String,Map<String,_Arm>>{};
  int iterations=0,nodes=0,qNodes=0;
  String? rootKey;
  final rootMoveKeys=<Move,String>{};
  while(iterations<600&&nodes<1000000&&(r.millis==null||watch.elapsedMilliseconds<r.millis!)){
    final g=obs.sample(random);
    rootKey??=informationKey(g,g.actor);
    for(final m in roots){rootMoveKeys[m]=informationMove(g,m);}
    final path=<_Arm>[];
    for(int ply=0;ply<max(8,r.depth*3)&&g.winner<0;ply++){
      final moves=g.legal();if(moves.isEmpty)break;
      final key=informationKey(g,g.actor);
      final node=tree.putIfAbsent(key,()=>{});
      final choices=<String,Move>{};
      for(final m in moves){choices.putIfAbsent(informationMove(g,m),()=>m);}
      for(final k in choices.keys){node.putIfAbsent(k,()=>_Arm()).available++;}
      final sign=g.actor==r.player?1.0:-1.0;
      final unvisited=choices.keys.where((k)=>node[k]!.visits==0).toList();
      String chosen;
      if(unvisited.isNotEmpty){chosen=unvisited[random.nextInt(unvisited.length)];}
      else{
        double best=double.negativeInfinity;chosen=choices.keys.first;
        for(final k in choices.keys){
          final a=node[k]!;
          final score=sign*a.total/a.visits+1.35*sqrt(log(max(1,a.available))/a.visits);
          if(score>best){best=score;chosen=k;}
        }
      }
      final arm=node[chosen]!;
      path.add(arm);nodes++;
      g.applyLegal(choices[chosen]!);
      if(arm.visits==0){
        // Rollout from expansion, without storing hidden states.
        for(int j=ply+1;j<max(8,r.depth*3)&&g.winner<0;j++){
          final legal=g.legal();if(legal.isEmpty)break;
          g.applyLegal(legal[random.nextInt(legal.length)]);nodes++;
          if((r.millis!=null&&watch.elapsedMilliseconds>=r.millis!))break;
        }
        break;
      }
      if((r.millis!=null&&watch.elapsedMilliseconds>=r.millis!))break;
    }
    final PositionScore score=r.model?.score??heuristicScore;
    double value;
    try{
      if(r.quiescence){
        value=_quiesce(g,r.player,score,double.negativeInfinity,double.infinity,(){
          nodes++;
          if(nodes>1000000||(r.millis!=null&&watch.elapsedMilliseconds>=r.millis!))throw _Timeout();
        },()=>qNodes++);
      }else{value=score(g,r.player);}
    }on _Timeout{break;}
    for(final a in path){a.visits++;a.total+=value;}
    iterations++;
  }
  final root=iterations==0?null:tree[rootKey];
  Move best=roots.first;int count=-1;double value=0;
  for(final m in roots){
    final arm=root?[rootMoveKeys[m]];
    if(arm!=null&&arm.visits>0&&arm.visits>count){count=arm.visits;best=m;value=arm.total/max(1,arm.visits);}
  }
  return SearchResult(best,value,nodes,iterations,r.quiescence?'ISMCTS + Q':'ISMCTS expérimental',quiescenceNodes:qNodes);
}
typedef PositionScore=double Function(Game,int);
double heuristicScore(Game g,int p){
  if(g.winner>=0)return g.winner==2?0:g.winner==p?1:-1;
  return (evaluate(g,p)/65).clamp(-.99,.99).toDouble();
}
/// Independent deterministic worlds have independent transposition tables.
class _SampleTree{
  final int player;
  final PositionScore score;
  final void Function() tick;
  final table=<String,_Entry>{};
  final history=<Move,int>{};
  final bool quiescence;
  int qNodes=0;
  _SampleTree(this.player,this.score,this.tick,this.quiescence);
  double look(Game g,int left,double alpha,double beta){
    if(left<=0&&quiescence)return _quiesce(g,player,score,alpha,beta,tick,()=>qNodes++);
    tick();
    if(left<=0||g.winner>=0)return score(g,player);
    final moves=g.legal();if(moves.isEmpty)return score(g,player);
    // Exact state, including turn and RNG; do not merge distinct hidden worlds.
    final key=left>=2?g.key:null;
    final entry=key==null?null:table[key];
    final a0=alpha,b0=beta;
    if(entry!=null&&entry.depth==left){
      if(entry.flag==0)return entry.score;
      if(entry.flag==1)alpha=max(alpha,entry.score);
      if(entry.flag==2)beta=min(beta,entry.score);
      if(alpha>=beta)return entry.score;
    }
    if(moves.length>1){
      int rank(Move m){
        if(m==entry?.best)return 100000000;
        return (history[m]??0)+(switch(m.kind){
          'mindbug'||'action'||'hunt'||'destroy_target'||'control'=>12,
          'attack'||'block'||'play'=>6,
          _=>0,
        });
      }
      // Avoid repeated comparator-side scoring.
      final ranked=[for(int i=0;i<moves.length;i++)(move:moves[i],rank:rank(moves[i]),order:i)];
      ranked.sort((a,b){final cmp=b.rank.compareTo(a.rank);return cmp==0?a.order.compareTo(b.order):cmp;});
      for(int i=0;i<moves.length;i++){moves[i]=ranked[i].move;}
    }
    final maximizing=g.actor==player;
    double v=maximizing?double.negativeInfinity:double.infinity;
    Move? best;
    for(final m in moves){
      final next=look(g.afterLegal(m),left-1,alpha,beta);
      if(best==null||(maximizing?next>v:next<v)){v=next;best=m;}
      if(maximizing){alpha=max(alpha,v);}else{beta=min(beta,v);}
      if(alpha>=beta){
        if(history.length<4096)history.update(m,(x)=>min(100000,x+left*left),ifAbsent:()=>left*left);
        break;
      }
    }
    if(key!=null&&table.length<12000&&(entry==null||entry.depth<=left)){
      table[key]=_Entry(left,v,v<=a0?2:v>=b0?1:0,best);
    }
    return v;
  }
}
/// Iterative search in sampled worlds. Root pruning uses the maximum possible
/// score (+1) of each unevaluated world, so no promising root is discarded.
/// All scores passed to this function must be in [-1,1].
/// Direct callers in the historical training/benchmark lab retain the legacy
/// horizon by default; live SearchRequest explicitly enables quiescence.
SearchResult sampledDecision(GameObservation obs,int player,int depth,Random rng,PositionScore score,
    {int worlds=2,int? millis,bool iterative=false,bool quiescence=false}){
  final roots=obs.legal;
  if(roots.isEmpty)throw StateError('No legal action');
  if(roots.length==1)return SearchResult(roots.single,0,0,0,'Forced');
  final watch=Stopwatch()..start();
  final samples=List.generate(worlds,(_)=>obs.sample(rng));
  int nodes=0,completed=0;
  void tick(){
    nodes++;
    // A monotonic clock check every 32 nodes reduces hot-loop overhead.
    if(nodes>1000000||(millis!=null&&(nodes==1||(nodes&31)==0)&&watch.elapsedMilliseconds>=millis))throw _Timeout();
  }
  final trees=List.generate(worlds,(_)=>_SampleTree(player,score,tick,quiescence));
  // Root successors are immutable to the search; build only once per world.
  final children=[for(final world in samples)[for(final root in roots)world.afterLegal(root)]];
  var order=List.generate(roots.length,(i)=>i);
  int bestIndex=0;double value=0;
  for(int d=iterative?1:depth;d<=depth;d++){
    final sums=List<double>.filled(roots.length,double.negativeInfinity);
    try{
      double bestSum=double.negativeInfinity;int candidate=order.first;
      for(final i in order){
        double sum=0;bool rejected=false;
        for(int w=0;w<worlds;w++){
          final remaining=worlds-w-1;
          // Strict inequality protects original root-order tie breaking.
          final bound=bestSum-sum-remaining-1e-12;
          final v=trees[w].look(children[w][i],d-1,bound,double.infinity);
          sum+=v;
          if(sum+remaining<bestSum-1e-12){rejected=true;break;}
        }
        if(rejected)continue;
        sums[i]=sum;
        if(sum>bestSum||(sum==bestSum&&i<candidate)){bestSum=sum;candidate=i;}
      }
      bestIndex=candidate;value=bestSum/worlds;completed=d;
      order.sort((a,b){final c=sums[b].compareTo(sums[a]);return c==0?a.compareTo(b):c;});
    }on _Timeout{break;}
  }
  return SearchResult(roots[bestIndex],value,nodes,completed,quiescence?'Sampled minimax + Q':depth==1?'Greedy (sampled)':'Sampled minimax',quiescenceNodes:trees.fold<int>(0,(n,t)=>n+t.qNodes));
}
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

SearchResult search(SearchRequest request){
  final model=request.model;
  if(model!=null){
    final g=request.full??request.observation!.sample(Random(request.seed));
    if(!model.compatibleGame(g))throw StateError('Neural model incompatible with rotation');
  }
  if(request.full!=null){
    return _Minimax(request.player,request.millis,model,request.quiescence).run(request.full!,request.depth);
  }
  if(request.sampled||request.depth==1){
    return sampledDecision(request.observation!,request.player,request.depth,Random(request.seed),
      model?.score??heuristicScore,millis:request.millis,iterative:true,quiescence:request.quiescence);
  }
  return hiddenSearch(request);
}

void _worker((SendPort,SearchRequest) input){
  try{input.$1.send(search(input.$2));}
  catch(e){input.$1.send('Erreur moteur : $e');}
}
/// Kill the worker on cancellation, not just its UI callback.
class SearchJob{
  final ReceivePort _port=ReceivePort();
  final Completer<SearchResult?> _result=Completer<SearchResult?>();
  Isolate? _isolate;
  bool _cancelled=false;
  Future<SearchResult?> run(SearchRequest request) async{
    if(_cancelled)return null;
    final subscription=_port.listen((value){
      if(_result.isCompleted)return;
      if(value is SearchResult){_result.complete(value);}
      else{_result.completeError(StateError(value.toString()));}
    });
    try{
      _isolate=await Isolate.spawn(_worker,(_port.sendPort,request));
      if(_cancelled){_isolate?.kill(priority:Isolate.immediate);return null;}
      return await _result.future;
    }finally{_isolate?.kill();_port.close();await subscription.cancel();}
  }
  void cancel(){
    _cancelled=true;_isolate?.kill(priority:Isolate.immediate);_port.close();
    if(!_result.isCompleted)_result.complete(null);
  }
}

/// Experimental leaf-value ISMCTS, only used in the offline study.
({SearchResult result,int iterations,int depthSum}) leafIsmcts(SearchRequest r,{int maxIterations=1000000}){
  final obs=r.observation!,random=Random(r.seed),watch=Stopwatch()..start();
  final roots=obs.legal;
  if(roots.isEmpty)throw StateError('No legal action');
  final tree=<String,Map<String,_Arm>>{};
  int iterations=0,nodes=0,qNodes=0,maxDepth=0,depthSum=0;
  String? rootKey;
  final rootMoveKeys=<Move,String>{};
  while(iterations<maxIterations&&nodes<1000000&&(r.millis==null||watch.elapsedMilliseconds<r.millis!)){
    final g=obs.sample(random);
    rootKey??=informationKey(g,g.actor);
    for(final m in roots){rootMoveKeys[m]=informationMove(g,m);}
    final path=<_Arm>[];
    for(int ply=0;ply<r.depth&&g.winner<0&&nodes<1000000;ply++){
      final moves=g.legal();if(moves.isEmpty)break;
      final key=informationKey(g,g.actor);
      final node=tree.putIfAbsent(key,()=>{});
      final choices=<String,Move>{};
      for(final m in moves){choices.putIfAbsent(informationMove(g,m),()=>m);}
      for(final k in choices.keys){node.putIfAbsent(k,()=>_Arm()).available++;}
      final sign=g.actor==r.player?1.0:-1.0;
      final unvisited=choices.keys.where((k)=>node[k]!.visits==0).toList();
      String chosen;
      if(unvisited.isNotEmpty){chosen=unvisited[random.nextInt(unvisited.length)];}
      else{
        double best=double.negativeInfinity;chosen=choices.keys.first;
        for(final k in choices.keys){
          final a=node[k]!;
          final score=sign*a.total/a.visits+1.35*sqrt(log(max(1,a.available))/a.visits);
          if(score>best){best=score;chosen=k;}
        }
      }
      final arm=node[chosen]!;
      path.add(arm);nodes++;
      g.applyLegal(choices[chosen]!);
      // First visit: evaluate immediately, without a random rollout.
      if(arm.visits==0)break;
      if((r.millis!=null&&watch.elapsedMilliseconds>=r.millis!))break;
    }
    if(path.isEmpty)break;
    if(r.millis!=null&&watch.elapsedMilliseconds>=r.millis!)break;
    final PositionScore score=r.model?.score??heuristicScore;
    double value;
    try{
      if(r.quiescence){
        value=_quiesce(g,r.player,score,double.negativeInfinity,double.infinity,(){
          nodes++;
          if(nodes>1000000||(r.millis!=null&&watch.elapsedMilliseconds>=r.millis!))throw _Timeout();
        },()=>qNodes++);
      }else{value=score(g,r.player);}
    }on _Timeout{break;}
    for(final a in path){a.visits++;a.total+=value;}
    iterations++;
    depthSum+=path.length;
    maxDepth=max(maxDepth,path.length);
  }
  final root=iterations==0?null:tree[rootKey];
  Move best=roots.first;int count=-1;double value=0;
  for(final m in roots){
    final arm=root?[rootMoveKeys[m]];
    if(arm!=null&&arm.visits>0&&arm.visits>count){count=arm.visits;best=m;value=arm.total/max(1,arm.visits);}
  }
  return (result:SearchResult(best,value,nodes,maxDepth,r.quiescence?'Leaf ISMCTS + Q':'Leaf ISMCTS',quiescenceNodes:qNodes),iterations:iterations,depthSum:depthSum);
}

/// Experimental value-guided PUCT for the offline comparison.
({SearchResult result,int iterations,int depthSum,int priorEvaluations}) leafPuct(SearchRequest r,{bool guided=true,int maxIterations=1000000,double cpuct=1.35,double temperature=.35,int priorWorlds=2}){
  if(r.quiescence||r.depth<1||temperature<=0||priorWorlds<1||cpuct<=0)throw ArgumentError('Invalid PUCT experiment configuration');
  final priorRng=Random(r.seed^0x2a741);
  final priors=<String,Map<String,double>>{};
  int priorEvaluations=0;
  final obs=r.observation!,random=Random(r.seed),watch=Stopwatch()..start();
  final roots=obs.legal;
  if(roots.isEmpty)throw StateError('No legal action');
  final tree=<String,Map<String,_Arm>>{};
  int iterations=0,nodes=0,qNodes=0,maxDepth=0,depthSum=0;
  String? rootKey;
  final rootMoveKeys=<Move,String>{};
  searchLoop: while(iterations<maxIterations&&nodes<1000000&&(r.millis==null||watch.elapsedMilliseconds<r.millis!)){
    final g=obs.sample(random);
    rootKey??=informationKey(g,g.actor);
    for(final m in roots){rootMoveKeys[m]=informationMove(g,m);}
    final path=<_Arm>[];
    for(int ply=0;ply<r.depth&&g.winner<0&&nodes<1000000;ply++){
      final moves=g.legal();if(moves.isEmpty)break;
      final key=informationKey(g,g.actor);
      final node=tree.putIfAbsent(key,()=>{});
      final choices=<String,Move>{};
      for(final m in moves){choices.putIfAbsent(informationMove(g,m),()=>m);}
      for(final k in choices.keys){node.putIfAbsent(k,()=>_Arm()).available++;}
      final sign=g.actor==r.player?1.0:-1.0;
      // Compute a prior once per information set, from the acting player's
      // observation, not the root player's private cards or sampled true state.
      var prior=priors[key];
      if(prior==null){
        final logits={for(final k in choices.keys)k:0.0};
        if(guided&&choices.length>1){
          final actor=g.actor, actorObs=GameObservation.fromGame(g,actor);
          final PositionScore evaluateChild=r.model?.score??heuristicScore;
          for(int w=0;w<priorWorlds;w++){
            if(r.millis!=null&&watch.elapsedMilliseconds>=r.millis!)break searchLoop;
            final world=actorObs.sample(priorRng);
            final legal=<String,Move>{};
            for(final m in world.legal()){legal.putIfAbsent(informationMove(world,m),()=>m);}
            for(final k in choices.keys){
              if(r.millis!=null&&watch.elapsedMilliseconds>=r.millis!)break searchLoop;
              final move=legal[k];
              if(move==null)throw StateError('Inconsistent PUCT information set');
              logits[k]=logits[k]!+evaluateChild(world.afterLegal(move),actor)/priorWorlds;
              priorEvaluations++;
            }
          }
        }
        final highest=logits.values.reduce(max);
        final weights=logits.map((k,v)=>MapEntry(k,exp((v-highest)/temperature)));
        final total=weights.values.reduce((a,b)=>a+b);
        prior=weights.map((k,v)=>MapEntry(k,v/total));
        priors[key]=prior;
      }
      final mass=choices.keys.fold<double>(0,(sum,k)=>sum+(prior![k]??0));
      final visits=choices.keys.fold<int>(0,(sum,k)=>sum+node[k]!.visits);
      double best=double.negativeInfinity;
      String chosen=choices.keys.first;
      // Random tie-breaking avoids a systematic first-action advantage.
      final order=choices.keys.toList()..shuffle(random);
      for(final k in order){
        final a=node[k]!;
        final q=a.visits==0?0.0:sign*a.total/a.visits;
        final p=mass>0?(prior[k]??0)/mass:1/choices.length;
        final value=q+cpuct*p*sqrt(max(1,visits))/(1+a.visits);
        if(value>best){best=value;chosen=k;}
      }
      final arm=node[chosen]!;
      path.add(arm);nodes++;
      g.applyLegal(choices[chosen]!);
      // First visit: evaluate immediately, without a random rollout.
      if(arm.visits==0)break;
      if((r.millis!=null&&watch.elapsedMilliseconds>=r.millis!))break;
    }
    if(path.isEmpty)break;
    if(r.millis!=null&&watch.elapsedMilliseconds>=r.millis!)break;
    final PositionScore score=r.model?.score??heuristicScore;
    double value;
    try{
      if(r.quiescence){
        value=_quiesce(g,r.player,score,double.negativeInfinity,double.infinity,(){
          nodes++;
          if(nodes>1000000||(r.millis!=null&&watch.elapsedMilliseconds>=r.millis!))throw _Timeout();
        },()=>qNodes++);
      }else{value=score(g,r.player);}
    }on _Timeout{break;}
    for(final a in path){a.visits++;a.total+=value;}
    iterations++;
    depthSum+=path.length;
    maxDepth=max(maxDepth,path.length);
  }
  final root=iterations==0?null:tree[rootKey];
  Move best=roots.first;int count=-1;double value=0;
  for(final m in roots){
    final arm=root?[rootMoveKeys[m]];
    if(arm!=null&&arm.visits>0&&arm.visits>count){count=arm.visits;best=m;value=arm.total/max(1,arm.visits);}
  }
  return (result:SearchResult(best,value,nodes,maxDepth,guided?'Leaf PUCT guided':'Leaf PUCT uniform',quiescenceNodes:qNodes),iterations:iterations,depthSum:depthSum,priorEvaluations:priorEvaluations);
}

/// PUCT with lagged priors estimated using the existing simulation world.
({SearchResult result,int iterations,int depthSum,int priorEvaluations}) leafPuctReuse(SearchRequest r,{int maxIterations=1000000,double cpuct=1.35,double temperature=.35,int priorVisits=2}){
  if(r.quiescence||r.depth<1||temperature<=0||priorVisits<1||cpuct<=0)throw ArgumentError('Invalid PUCT experiment configuration');
  final priorSums=<String,Map<String,double>>{};
  final priorCounts=<String,Map<String,int>>{};
  final priorSamples=<String,int>{};
  final priors=<String,Map<String,double>>{};
  int priorEvaluations=0;
  final obs=r.observation!,random=Random(r.seed),watch=Stopwatch()..start();
  final roots=obs.legal;
  if(roots.isEmpty)throw StateError('No legal action');
  final tree=<String,Map<String,_Arm>>{};
  int iterations=0,nodes=0,qNodes=0,maxDepth=0,depthSum=0;
  String? rootKey;
  final rootMoveKeys=<Move,String>{};
  searchLoop: while(iterations<maxIterations&&nodes<1000000&&(r.millis==null||watch.elapsedMilliseconds<r.millis!)){
    final g=obs.sample(random);
    rootKey??=informationKey(g,g.actor);
    for(final m in roots){rootMoveKeys[m]=informationMove(g,m);}
    final path=<_Arm>[];
    final pending=<String,Map<String,double>>{};
    for(int ply=0;ply<r.depth&&g.winner<0&&nodes<1000000;ply++){
      final moves=g.legal();if(moves.isEmpty)break;
      final key=informationKey(g,g.actor);
      final node=tree.putIfAbsent(key,()=>{});
      final choices=<String,Move>{};
      for(final m in moves){choices.putIfAbsent(informationMove(g,m),()=>m);}
      for(final k in choices.keys){node.putIfAbsent(k,()=>_Arm()).available++;}
      final sign=g.actor==r.player?1.0:-1.0;
      // Only priors from completed earlier simulations can affect selection.
      // No new determinization, and no look-ahead on this world's outcomes
      // before selecting an action.
      final prior=priors[key];
      final mass=choices.keys.fold<double>(0,(sum,k)=>sum+(prior?[k]??0));
      final visits=choices.keys.fold<int>(0,(sum,k)=>sum+node[k]!.visits);
      double best=double.negativeInfinity;
      String chosen=choices.keys.first;
      // Random tie-breaking avoids a systematic first-action advantage.
      final order=choices.keys.toList()..shuffle(random);
      for(final k in order){
        final a=node[k]!;
        final q=a.visits==0?0.0:sign*a.total/a.visits;
        final p=mass>0?(prior?[k]??0)/mass:1/choices.length;
        final value=q+cpuct*p*sqrt(max(1,visits))/(1+a.visits);
        if(value>best){best=value;chosen=k;}
      }
      // Gather a prior sample AFTER selection, using this iteration's
      // already sampled world, from the acting player's perspective.
      // Publish it only after the whole iteration finishes.
      if(choices.length>1&&(priorSamples[key]??0)<priorVisits&&!pending.containsKey(key)){
        final actor=g.actor;
        final PositionScore evaluateChild=r.model?.score??heuristicScore;
        final logits=<String,double>{};
        for(final e in choices.entries){
          if(r.millis!=null&&watch.elapsedMilliseconds>=r.millis!)break searchLoop;
          logits[e.key]=evaluateChild(g.afterLegal(e.value),actor);
          priorEvaluations++;
        }
        pending[key]=logits;
      }
      final arm=node[chosen]!;
      path.add(arm);nodes++;
      g.applyLegal(choices[chosen]!);
      // First visit: evaluate immediately, without a random rollout.
      if(arm.visits==0)break;
      if((r.millis!=null&&watch.elapsedMilliseconds>=r.millis!))break;
    }
    if(path.isEmpty)break;
    if(r.millis!=null&&watch.elapsedMilliseconds>=r.millis!)break;
    final PositionScore score=r.model?.score??heuristicScore;
    double value;
    try{
      if(r.quiescence){
        value=_quiesce(g,r.player,score,double.negativeInfinity,double.infinity,(){
          nodes++;
          if(nodes>1000000||(r.millis!=null&&watch.elapsedMilliseconds>=r.millis!))throw _Timeout();
        },()=>qNodes++);
      }else{value=score(g,r.player);}
    }on _Timeout{break;}
    for(final a in path){a.visits++;a.total+=value;}
    // Mean logits per action across the first K completed visits to this
    // information set; softmax over those running estimates.
    for(final entry in pending.entries){
      final key=entry.key;
      final sums=priorSums.putIfAbsent(key,()=>{});
      final counts=priorCounts.putIfAbsent(key,()=>{});
      for(final e in entry.value.entries){
        sums[e.key]=(sums[e.key]??0)+e.value;
        counts[e.key]=(counts[e.key]??0)+1;
      }
      priorSamples[key]=(priorSamples[key]??0)+1;
      final means=sums.map((k,v)=>MapEntry(k,v/counts[k]!));
      final highest=means.values.reduce(max);
      final weights=means.map((k,v)=>MapEntry(k,exp((v-highest)/temperature)));
      final total=weights.values.reduce((a,b)=>a+b);
      priors[key]=weights.map((k,v)=>MapEntry(k,v/total));
    }
    iterations++;
    depthSum+=path.length;
    maxDepth=max(maxDepth,path.length);
  }
  final root=iterations==0?null:tree[rootKey];
  Move best=roots.first;int count=-1;double value=0;
  for(final m in roots){
    final arm=root?[rootMoveKeys[m]];
    if(arm!=null&&arm.visits>0&&arm.visits>count){count=arm.visits;best=m;value=arm.total/max(1,arm.visits);}
  }
  return (result:SearchResult(best,value,nodes,maxDepth,'Leaf PUCT reuse $priorVisits',quiescenceNodes:qNodes),iterations:iterations,depthSum:depthSum,priorEvaluations:priorEvaluations);
}
