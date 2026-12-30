import '../engine/game_engine.dart';
import '../shared/cards/card_view_data.dart';

/// Schema is deliberately stable. Task types are control-flow metadata, not
/// extra Policy action types. Zero is reserved for absent card references.
const primitiveTypes=['PLAY','ATTACK','BLOCK','DESTROY','DISCARD','RECOVER','TOKEN','CONTROL','REVEAL','MINDBUG','PASS','RESOLVE'];
const taskTypes=['turn','mindbug','allocate','quick','hunter','block','fury','discard4','discard_self','sacrifice','deathOrder','garden_discard','reveal_wipe','copy_play','revive_death','paid_recover','death_token_target','marmite_token','discard_control','control_target','end','playEffect','quickCheck','attackStart','attackDefend','furyCheck','death'];
const cardFeatureNames=['opponent','board','hand','discard','pending','base_power','power','tokens','tough','swift','frenzy','sneaky','hunter','poison'];
const globalNames=['hp','opp_hp','bugs','opp_bugs','deck','opp_deck','opp_hand','unused','active','actor','turn'];
class EntityEncoding {
  final Map<String,dynamic> data;
  final List<Move> moves;
  EntityEncoding(this.data,this.moves);
}
EntityEncoding erpvEncode(Game g,int p,{bool policy=true}){
  final tokens=g.pool.keys.toList()..sort();
  final defs={for(int i=0;i<tokens.length;i++)tokens[i]:i+1};
  final ids=<String,int>{};
  final cards=<List<num>>[];
  final q=g.queue;
  void add(Unit c,int owner,int zone){
    if(ids.containsKey(c.uid))throw StateError('Duplicate card');
    ids[c.uid]=cards.length+1;
    final board=zone==0;
    bool has(CardKeyword k)=>board?g.has(c,owner,k):c.def.keywords.contains(k);
    bool queued(Set<String> kinds)=>q.any((t)=>t.id==c.uid&&kinds.contains(t.kind));
    // Swift is only live while an entry/Swift check is pending; Frenzy
    // remains a reusable keyword except during the second attack sequence.
    final swift=has(CardKeyword.swift)&&(zone==1||zone==3||(board&&queued({'quick','quickCheck'})));
    final second=q.any((t)=>t.id==c.uid&&t.kind=='attackStart'&&t.n==1);
    // During a second attack the queue no longer contains furyCheck. For
    // a current attack, availability means a future furyCheck/fury task.
    final attacking=queued({'attackStart','attackDefend','hunter','block','furyCheck','fury'});
    final frenzy=has(CardKeyword.frenzy)&&(!board||(!second&&(!attacking||queued({'furyCheck','fury'})||q.any((t)=>t.id==c.uid&&t.kind=='attackStart'&&t.n==0))));
    cards.add([defs[c.def.id]!,owner==p?0:1,zone==0?1:0,zone==1?1:0,zone==2?1:0,zone==3?1:0,
      c.def.power/10, (board?g.power(c,owner):c.def.power)/10,c.tokens/3,
      has(CardKeyword.tough)&&!c.spent?1:0,swift?1:0,frenzy?1:0,has(CardKeyword.sneaky)?1:0,has(CardKeyword.hunter)?1:0,has(CardKeyword.poisonous)?1:0]);
  }
  for(final owner in [p,1-p]){
    final s=g.sides[owner];
    if(owner==p){for(final c in s.hand){add(c,owner,1);}}
    for(final c in s.board){add(c,owner,0);}
    for(final c in s.discard){add(c,owner,2);}
  }
  if(g.pending!=null)add(g.pending!,g.active,3);
  int ref(String id)=>ids[id]??0;
  int prim(String type)=>primitiveTypes.indexOf(type)+1;
  List<num> atom(String kind,String source,String target,int actor,[int n=0])=>[prim(kind),ref(source),ref(target),actor==p?0:1,n/3];
  final tasks=<Map<String,dynamic>>[];
  for(final t in q.reversed){
    final type=taskTypes.indexOf(t.kind)+1;
    if(type==0)throw StateError('Unknown task ${t.kind}');
    final extra=<int>[], copied=<int>[];
    for(final x in t.ids){if(defs.containsKey(x)){copied.add(defs[x]!);}else{extra.add(ref(x));}}
    tasks.add({'kind':type,'source':ref(t.id),'actor':t.actor==p?0:1,'n':t.n/3,'refs':extra,'defs':copied});
  }
  final own=g.sides[p],opp=g.sides[1-p];
  final globals=<num>[own.hp/3,opp.hp/3,own.bugs/2,opp.bugs/2,own.deck.length/10,opp.deck.length/10,opp.hand.length/5,g.unused.length/46,g.active==p?1:0,g.actor==p?1:0,g.turn/20];
  final moves=policy&&g.winner<0&&g.actor==p?g.legal():<Move>[];
  final actions=<Map<String,dynamic>>[];
  final t=q.isEmpty?null:q.first;
  for(final m in moves){
    final source=t!.id, actor=t.actor, a=m.a,b=m.b;
    final atoms=<List<num>>[];
    int mode=0; // 0 single, 1 ordered sequence, 2 simultaneous set.
    void put(String k,String s,String c,[int n=0])=>atoms.add(atom(k,s,c,actor,n));
    switch(m.kind){
      case 'play': put('PLAY','',a);
      case 'revive': put('PLAY',source,a);
      case 'attack': put('ATTACK',a,'');
      case 'direct': put('ATTACK',source,'');
      case 'hunt': put('ATTACK',source,a);
      case 'block': put('BLOCK',a,source);
      case 'destroy_target': put('DESTROY',source,a);
      case 'discard': put('DISCARD',source,a);
      case 'recover': put('RECOVER',source,a);
      case 'token': put('TOKEN',source,a,1);
      case 'control': put('CONTROL',source,a);
      case 'reveal': put('REVEAL',source,a);
      case 'mindbug': put('MINDBUG','',g.pending!.uid);
      case 'accept': put('PASS','',g.pending!.uid);
      case 'skip': put('PASS',source,'');
      case 'pass': put('PASS','',source);
      case 'death': put('RESOLVE',a,'');
      case 'sacrifice':
        mode=2;
        if(a.isNotEmpty)put('DESTROY',source,a);
        if(b.isNotEmpty)put('DESTROY',source,b);
        if(atoms.isEmpty)put('PASS',source,'');
      case 'discard_pair':
        mode=2;put('DISCARD',source,a);put('DISCARD',source,b);
      case 'action':
        final c=g.board(a)!;
        switch(c.def.mechanic){
          case 'extra_destroy':mode=1;put('TOKEN',a,a,-1);put('DESTROY',a,b);
          case 'paid_control':mode=1;put('TOKEN',a,a,-1);put('CONTROL',a,b);
          // Random stolen card is unknown; encode the activation, not outcome.
          case 'fig_action':put('RESOLVE',a,'');
          default:throw StateError('Unsupported action mechanic');
        }
      default:throw StateError('Unknown move ${m.kind}');
    }
    actions.add({'mode':mode,'atoms':atoms});
  }
  return EntityEncoding({'cards':cards,'global':globals,'tasks':tasks,'actions':actions},moves);
}
