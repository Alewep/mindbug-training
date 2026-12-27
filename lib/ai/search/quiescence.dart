part of '../search.dart';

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
