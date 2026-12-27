import '../../engine/game_engine.dart';

const neuralRulesVersion='observed_v4_engine_1';
const neuralStatScale=<double>[3,2,5,5,5,10,3,2,5,5,5,10,1,1,20,3,30,45];
const neuralPhases=['turn','mindbug','allocate','quick','hunter','block','fury','discard4','discard_self','sacrifice','deathOrder','garden_discard','reveal_wipe','copy_play','revive_death','paid_recover','death_token_target','marmite_token','discard_control','control_target'];
const statNames=['own_hp','own_mindbugs','own_hand_count','own_deck_count','own_board_count','own_discard_count',
  'opp_hp','opp_mindbugs','opp_hidden_hand_count','opp_hidden_deck_count','opp_board_count','opp_discard_count',
  'active_is_self','actor_is_self','turn','pending_octonite_count','unused_hidden_count','total_hidden_count'];
Map<String,dynamic> encode(Game g,int p){
  List<Object> board(int i)=>[for(final c in g.sides[i].board)
    [c.def.id,g.power(c,i),c.tokens,c.spent?1:0,g.suppressed(c,i)?1:0,c.tempSneaky?1:0]];
  final unused=g.unused.length;
  final visible=[...g.sides[p].hand,for(final s in g.sides)...s.board,for(final s in g.sides)...s.discard,if(g.pending!=null)g.pending!];
  String? source;
  if(g.queue.isNotEmpty){for(final c in visible){if(c.uid==g.queue.first.id){source=c.def.id;break;}}}
  return {
    'stats':[for(final i in [p,1-p]) ...[
      g.sides[i].hp,g.sides[i].bugs,g.sides[i].hand.length,g.sides[i].deck.length,
      g.sides[i].board.length,g.sides[i].discard.length],
      g.active==p?1:0,g.actor==p?1:0,g.turn,
      g.queue.isEmpty?0:g.queue.first.n,unused,
      g.sides[1-p].hand.length+g.sides[0].deck.length+g.sides[1].deck.length+unused],
    'phase':g.phase,
    'hand':[for(final c in g.sides[p].hand)c.def.id]..sort(),
    'ownBoard':board(p),'oppBoard':board(1-p),
    'ownDiscard':[for(final c in g.sides[p].discard)c.def.id]..sort(),
    'oppDiscard':[for(final c in g.sides[1-p].discard)c.def.id]..sort(),
    'pending':g.pending?.def.id,'source':source,
  };
}
