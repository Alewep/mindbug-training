import '../../engine/game_engine.dart';

/// Presentation-only selection. Every confirmation returns an existing legal move.
/// A two-card effect is selected in either order; it is never auto-confirmed.
class BattleSelection {
  String? primary,secondary;
  Set<String> get selected=>{if(primary!=null)primary!,if(secondary!=null)secondary!};
  void clear(){primary=null;secondary=null;}
  static Set<String> ids(Move m)=>{if(m.a.isNotEmpty)m.a,if(m.b.isNotEmpty)m.b};
  void select(String id,List<Move> legal){
    if(id==secondary){secondary=null;return;}
    if(id==primary){clear();return;}
    if(primary!=null&&legal.any((m){
      final cards=ids(m);
      return cards.length==2&&cards.contains(primary)&&cards.contains(id);
    })){secondary=id;return;}
    primary=id;secondary=null;
  }
  bool needsSecond(List<Move> legal)=>primary!=null&&secondary==null&&legal.any((m){
    final cards=ids(m);return cards.length==2&&cards.contains(primary);
  });
  Set<String> targets(List<Move> legal){
    if(needsSecond(legal)){
      return {for(final m in legal)if(ids(m).length==2&&ids(m).contains(primary))...ids(m)};
    }
    return {for(final m in legal)...ids(m)};
  }
  List<Move> confirmations(List<Move> legal){
    final byKind=<String,Move>{};
    for(final m in legal){
      final cards=ids(m);
      if(cards.isEmpty||(cards.length==1&&cards.contains(primary)&&secondary==null)||
        (cards.length==2&&selected.length==2&&cards.containsAll(selected))){
        byKind.putIfAbsent(m.kind,()=>m);
      }
    }
    return byKind.values.toList();
  }
}
