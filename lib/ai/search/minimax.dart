part of '../search.dart';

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
