import '../data/app_language.dart';
import 'dart:math';
import '../data/game_data.dart';
import '../shared/cards/card_view_data.dart';

/// An instance has an opaque identity, unrelated to its definition or initial owner.
class Unit {
  final String uid;
  final CardDefinition def;
  int tokens, bonus;
  bool spent, tempSneaky;
  Unit(this.uid,this.def,{this.tokens=0,this.bonus=0,this.spent=false,this.tempSneaky=false});
  Unit clone()=>Unit(uid,def,tokens:tokens,bonus:bonus,spent:spent,tempSneaky:tempSneaky);
}
class Side {
  int hp=3, bugs=2;
  final List<Unit> hand=[], deck=[], board=[], discard=[];
  Side clone()=>Side()..hp=hp..bugs=bugs
    ..hand.addAll([for(final c in hand)c.clone()])..deck.addAll([for(final c in deck)c.clone()])
    ..board.addAll([for(final c in board)c.clone()])..discard.addAll([for(final c in discard)c.clone()]);
  void refill(){while(hand.length<5&&deck.isNotEmpty){hand.add(deck.removeAt(0));}}
}
class Task {
  final String kind, id;
  final int actor, n;
  final List<String> ids;
  const Task(this.kind,this.actor,{this.id='',this.n=0,this.ids=const[]});
  String get key=>'$kind:$actor:$id:$n:${ids.join(",")}';
}
class Move {
  final String kind,a,b;
  const Move(this.kind,[this.a='',this.b='']);
  String get key=>'$kind:$a:$b';
  @override bool operator==(Object o)=>o is Move&&o.kind==kind&&o.a==a&&o.b==b;
  @override int get hashCode=>Object.hash(kind,a,b);
}

/// Public presentation events, emitted only when a listener is supplied.
class BattleEvent {
  final String kind, title, detail;
  final CardViewData? card;
  /// Public combat metadata, never used by the rules or the search.
  final String? targetId;
  final int? targetPlayer;
  const BattleEvent(this.kind,this.title,this.detail,{this.card,this.targetId,this.targetPlayer});
}
typedef BattleEventSink = void Function(BattleEvent event, Game snapshot);
/// Decision queue: actor is not necessarily the active player.
class Game {
  static const supportedEffects={
    'none','heal2','destroy_big','wipe','wipe_keywords','last_wipe',
    'recover_bug','steal_life','extra_destroy','boost8','discard4',
    'suppress_death','offturn_sneaky','paid_boost8','sacrifice',
    'discard_self','suppress_keywords','paid_sneaky','boost_allies',
    'garden_discard','steal_hand','reveal_wipe','revive_death','fig_action',
    'paid_recover','copy_play','death_token_target','discard_control','paid_unused','marmite','paid_control',
  };
  static bool supports(CardDefinition c)=>supportedEffects.contains(c.mechanic)&&
    (c.mechanic!='none'||c.effect.isEmpty);
  final Map<String,CardDefinition> catalog;
  final Map<String,int> pool;
  final int dataRevision, rotationRevision;
  final String rotationId;
  final List<Side> sides;
  final List<Task> queue;
  Unit? pending;
  final List<Unit> unused;
  int randomState;
  int nextRandom(int length){
    randomState=(1664525*randomState+1013904223)&0xffffffff;
    return (randomState >> 8)%length;
  }
  BattleEventSink? _eventSink;
  bool _simulation=false;
  int active, turn, winner;
  final List<String> history;
  Game._(this.catalog,this.pool,this.dataRevision,this.rotationId,this.rotationRevision,
      this.sides,this.queue,this.active,this.turn,this.winner,this.history,{this.pending,List<Unit>? unused,this.randomState=1}):unused=unused??[];
  factory Game.start(GameData data,RotationDefinition rotation,{int? seed,bool trainingSubset=false}){
    final copies=<String,int>{};
    for(final e in rotation.copies.entries){
      final c=data.cards[e.key]!;
      if(supports(c)){copies[e.key]=e.value;}
      else if(!trainingSubset){throw StateError('Carte non implémentée : ${c.name}');}
    }
    if(!trainingSubset&&!rotation.complete)throw StateError('Rotation non confirmée complète.');
    final all=<Unit>[];
    for(final e in copies.entries){for(int i=0;i<e.value;i++){all.add(Unit('u${all.length}',data.cards[e.key]!));}}
    if(all.length<20)throw StateError('Au moins 20 exemplaires jouables sont nécessaires.');
    final rng=Random(seed);all.shuffle(rng);
    final sides=[Side(),Side()];
    for(int p=0;p<2;p++){sides[p].deck.addAll(all.skip(p*10).take(10));sides[p].refill();}
    final first=rng.nextInt(2);
    final g=Game._(data.cards,Map.unmodifiable(copies),data.revision,rotation.id,rotation.revision,
      sides,[Task('turn',first)],first,1,-1,[],unused:all.skip(20).toList(),randomState:rng.nextInt(1<<30));
    g.settle();return g;
  }
  /// Deterministic fixtures for rule tests and future puzzle editor.
  factory Game.position(Map<String,CardDefinition> catalog,List<Side> sides,{int active=0,List<Unit> unused=const[],int randomSeed=1}){
    final pool=<String,int>{};
    for(final s in sides){for(final c in [...s.hand,...s.deck,...s.board,...s.discard]){
      if(!supports(c.def))throw StateError('Unsupported fixture card');
      pool.update(c.def.id,(n)=>n+1,ifAbsent:()=>1);
    }}
    for(final c in unused){pool.update(c.def.id,(n)=>n+1,ifAbsent:()=>1);}
    final g=Game._(catalog,pool,1,'fixture',1,sides.map((s)=>s.clone()).toList(),
      [Task('turn',active)],active,1,-1,[],unused:unused.map((c)=>c.clone()).toList(),randomState:randomSeed);
    g.settle();return g;
  }
  Game clone()=>Game._(catalog,pool,dataRevision,rotationId,rotationRevision,
    sides.map((s)=>s.clone()).toList(),List.of(queue),active,turn,winner,List.of(history),pending:pending?.clone(),unused:unused.map((c)=>c.clone()).toList(),randomState:randomState);
  /// Search-only deep copy: no history, no UI work, and no shared mutable units.
  Game simulationCopy()=>Game._(catalog,pool,dataRevision,rotationId,rotationRevision,
    [sides[0].clone(),sides[1].clone()],List.of(queue),active,turn,winner,[],pending:pending?.clone(),
    unused:[for(final c in unused)c.clone()],randomState:randomState).._simulation=true;
  /// Only for a move already obtained from legal() on this exact position.
  Game afterLegal(Move m){final g=simulationCopy();g.applyLegal(m);return g;}
  int get actor=>queue.isEmpty?active:queue.first.actor;
  String get phase=>winner>=0?'finished':queue.first.kind;
  Unit? board(String id){if(id.isEmpty)return null;for(final s in sides){for(final c in s.board){if(c.uid==id)return c;}}return null;}
  Unit? card(String id){if(id.isEmpty)return null;if(pending?.uid==id)return pending;
    for(final s in sides){for(final c in s.board){if(c.uid==id)return c;}for(final c in s.hand){if(c.uid==id)return c;}for(final c in s.discard){if(c.uid==id)return c;}}return null;}
  int owner(String id){for(int p=0;p<2;p++){if(sides[p].board.any((c)=>c.uid==id)||sides[p].discard.any((c)=>c.uid==id))return p;}return -1;}
  String mechanic(Unit c)=>c.def.mechanic??'unsupported';
  Set<CardKeyword> rawKeywords(Unit c,int p)=>{
    ...c.def.keywords,
    if(c.tempSneaky||(mechanic(c)=='offturn_sneaky'&&p!=active))CardKeyword.sneaky,
  };
  bool suppressed(Unit c,int p)=>c.tokens>0&&sides[1-p].board.any((e)=>mechanic(e)=='suppress_keywords');
  bool has(Unit c,int p,CardKeyword k)=>!suppressed(c,p)&&(c.def.keywords.contains(k)||(k==CardKeyword.sneaky&&(c.tempSneaky||(mechanic(c)=='offturn_sneaky'&&p!=active))));
  int power(Unit c,int p){
    int v=c.def.power+c.bonus;
    for(final e in sides[p].board){if(e.uid!=c.uid&&mechanic(e)=='boost_allies')v+=e.tokens;}
    return v;
  }
  CardViewData view(Unit c,{int? controller}){
    final p=controller;
    return CardViewData(id:c.uid,name:c.def.name,basePower:c.def.power,
      power:p==null?c.def.power:power(c,p),octonite:p==null?c.def.octonite:c.tokens,
      keywords:p==null?c.def.keywords:rawKeywords(c,p),toughSpent:c.spent,
      suppressed:p!=null&&suppressed(c,p)?rawKeywords(c,p):const{},effect:c.def.effect);
  }
  void emit(String kind,String title,String detail,{Unit? unit,int? controller,String? targetId,int? targetPlayer}){
    final sink=_eventSink;
    if(sink==null)return;
    sink(BattleEvent(kind,title,detail,card:unit==null?null:view(unit,controller:controller),targetId:targetId,targetPlayer:targetPlayer),this);
  }
  String playerName(int p)=>tr('Joueur ${p+1}','Player ${p+1}');
  void prepend(List<Task> tasks)=>queue.insertAll(0,tasks);
  void log(String text){history.add(text);if(history.length>150)history.removeAt(0);}
  void checkWin(){
    if(winner>=0)return;
    if(sides[0].hp<=0&&sides[1].hp<=0){winner=2;}
    else if(sides[0].hp<=0){winner=1;}else if(sides[1].hp<=0){winner=0;}
    if(winner>=0){queue.clear();if(_eventSink!=null)emit('finish',tr('Fin de partie','Game over'),winner==2?tr('Égalité','Draw'): tr('${playerName(winner)} remporte la partie.','${playerName(winner)} wins.'));}
  }
  static const deathEffects={'heal2','destroy_big','last_wipe','recover_bug','discard_self','steal_hand','death_token_target','marmite'};
  static const playEffects={'steal_life','discard4','sacrifice','reveal_wipe','revive_death','copy_play','discard_control'};
  List<Move> actionMoves(Unit c,int p){
    final opp=sides[1-p];
    switch(mechanic(c)){
      case 'extra_destroy':return c.tokens>0?[for(final e in opp.board)Move('action',c.uid,e.uid)]:[];
      case 'paid_control':return c.tokens>0?[for(final e in opp.board)if(e.tokens>0)Move('action',c.uid,e.uid)]:[];
      case 'fig_action':return [Move('action',c.uid)];
      default:return [];
    }
  }
  bool actionAvailable(Unit c,int p){
    switch(mechanic(c)){
      case 'extra_destroy':return c.tokens>0&&sides[1-p].board.isNotEmpty;
      case 'paid_control':return c.tokens>0&&sides[1-p].board.any((e)=>e.tokens>0);
      case 'fig_action':return true;
      default:return false;
    }
  }
  void resetCard(Unit c){c.tokens=0;c.bonus=0;c.spent=false;c.tempSneaky=false;}
  void enter(Unit c,int p){
    resetCard(c);sides[p].board.add(c);
    if(_eventSink!=null)emit('play',tr('Carte jouée','Card played'),c.def.name,unit:c,controller:p);
    prepend([if(c.def.octonite>0)Task('allocate',p,id:c.uid,n:c.def.octonite),
      Task('playEffect',p,id:c.uid),Task('quickCheck',p,id:c.uid)]);
  }
  void takeControl(String id,int p){
    final c=board(id);if(c==null||owner(id)==p)return;
    sides[1-p].board.remove(c);sides[p].board.add(c);
    if(_eventSink!=null)emit('effect',tr('Contrôle transféré','Control transferred'),c.def.name,unit:c,controller:p);
  }
  void resolveAction(Move m,int p,{required bool normal}){
    final c=board(m.a)!;
    final effect=mechanic(c);
    if(normal)prepend([Task('end',effect=='extra_destroy'?active:1-active)]);
    if(effect=='fig_action'){
      sides[p].board.remove(c);resetCard(c);sides[p].hand.add(c);
      final hand=sides[1-p].hand;
      if(hand.isNotEmpty){final picked=hand.removeAt(nextRandom(hand.length));sides[1-p].refill();enter(picked,p);}
    }else{
      c.tokens--;
      if(_eventSink!=null)emit('effect','Action · ${c.def.name}',c.def.effect,unit:c,controller:p);
      if(effect=='extra_destroy')destroy([m.b]);
      if(effect=='paid_control')takeControl(m.b,p);
    }
  }
  List<Move> legal(){
    if(winner>=0||queue.isEmpty)return const[];
    final t=queue.first,p=t.actor,own=sides[p],opp=sides[1-p],u=board(t.id);
    switch(t.kind){
      case 'turn':return [
        for(final c in own.hand)Move('play',c.uid),
        for(final c in own.board)Move('attack',c.uid),
        for(final c in own.board)...actionMoves(c,p),
      ];
      case 'mindbug':return [const Move('accept'),if(own.bugs>0)const Move('mindbug')];
      case 'allocate':return [for(final s in sides)for(final c in s.board)Move('token',c.uid)];
      case 'quick':return [const Move('skip'),if(u!=null)Move('attack',u.uid),
        if(u!=null)...actionMoves(u,p)];
      case 'hunter':return [const Move('direct'),for(final e in opp.board)Move('hunt',e.uid)];
      case 'block':return [const Move('pass'),for(final c in own.board)
        if(u!=null&&(!has(u,1-p,CardKeyword.sneaky)||has(c,p,CardKeyword.sneaky)))Move('block',c.uid)];
      case 'fury':return [const Move('skip'),if(u!=null)Move('attack',u.uid)];
      case 'discard4':case 'discard_self':return [for(final c in own.hand)Move('discard',c.uid)];
      case 'sacrifice':return [
        for(final a in own.board.isEmpty?<Unit?>[null]:own.board)
          for(final b in opp.board.isEmpty?<Unit?>[null]:opp.board)Move('sacrifice',a?.uid??'',b?.uid??'')];
      case 'garden_discard':return [for(final c in own.hand)Move('discard',c.uid)];
      case 'reveal_wipe':return [const Move('skip'),for(final c in own.hand)Move('reveal',c.uid)];
      case 'copy_play':return [const Move('skip'),for(final c in own.hand)if(playEffects.contains(mechanic(c)))Move('reveal',c.uid)];
      case 'revive_death':return [for(final s in sides)for(final c in s.discard)if(deathEffects.contains(mechanic(c)))Move('revive',c.uid)];
      case 'paid_recover':return [for(final c in own.discard)Move('recover',c.uid)];
      case 'death_token_target':return [for(final c in opp.board)if(c.tokens>0)Move('destroy_target',c.uid)];
      case 'marmite_token':return [for(final s in sides)for(final c in s.board)Move('token',c.uid)];
      case 'discard_control':return [const Move('skip'),if(own.hand.length>=2&&opp.board.isNotEmpty)
        for(int i=0;i<own.hand.length;i++)for(int j=i+1;j<own.hand.length;j++)Move('discard_pair',own.hand[i].uid,own.hand[j].uid)];
      case 'control_target':return [for(final c in opp.board)Move('control',c.uid)];
      case 'deathOrder':return [for(final id in t.ids)Move('death',id)];
      default:return const[];
    }
  }
  String label(Move m){
    String name(String id)=>card(id)?.def.name??tr('aucune','none');
    return switch(m.kind){
      'play'=>tr('Jouer · ${name(m.a)}','Play · ${name(m.a)}'),'attack'=>tr('Attaquer · ${name(m.a)}','Attack · ${name(m.a)}'),
      'action'=>m.b.isEmpty?'Action · ${name(m.a)}':'Action · ${name(m.a)} → ${name(m.b)}',
      'accept'=>tr('Laisser jouer','Accept'),'mindbug'=>tr('Utiliser un Mindbug','Use a Mindbug'),'token'=>'Octonite → ${name(m.a)}',
      'skip'=>tr('Ne pas utiliser','Skip'),'direct'=>tr('Attaque normale','Normal attack'),'hunt'=>tr('Chasser · ${name(m.a)}','Hunt · ${name(m.a)}'),
      'pass'=>tr('Ne pas bloquer','Pass'),'block'=>tr('Bloquer · ${name(m.a)}','Block · ${name(m.a)}'),'discard'=>tr('Défausser · ${name(m.a)}','Discard · ${name(m.a)}'),
      'reveal'=>tr('Révéler · ${name(m.a)}','Reveal · ${name(m.a)}'),'revive'=>tr('Jouer depuis la défausse · ${name(m.a)}','Play from discard · ${name(m.a)}'),
      'recover'=>tr('Reprendre · ${name(m.a)}','Recover · ${name(m.a)}'),'destroy_target'=>tr('Détruire · ${name(m.a)}','Defeat · ${name(m.a)}'),
      'control'=>tr('Contrôler · ${name(m.a)}','Control · ${name(m.a)}'),'discard_pair'=>tr('Défausser · ${name(m.a)} / ${name(m.b)}','Discard · ${name(m.a)} / ${name(m.b)}'),
      'sacrifice'=>tr('Détruire · ${name(m.a)} / ${name(m.b)}','Defeat · ${name(m.a)} / ${name(m.b)}'),'death'=>tr('Résoudre · ${name(m.a)}','Resolve · ${name(m.a)}'),
      _=>m.kind,
    };
  }
  /// All mutations happen on a copy for search.
  Game after(Move m,{BattleEventSink? onEvent}){
    final g=clone();g._eventSink=onEvent;
    try{g.apply(m);}finally{g._eventSink=null;}
    return g;
  }
  void apply(Move m){
    if(!legal().contains(m))throw StateError('Action illégale : ${m.key}');
    applyLegal(m);
  }
  /// Trusted search transition. The caller must supply a currently legal move.
  void applyLegal(Move m){
    final t=queue.removeAt(0),p=t.actor,own=sides[p];
    if(!_simulation)log('J${p+1} · ${label(m)}');
    switch(t.kind){
      case 'turn':
        if(m.kind=='play'){
          pending=own.hand.firstWhere((c)=>c.uid==m.a);own.hand.remove(pending);own.refill();
          if(_eventSink!=null)emit('play',tr('Carte proposée','Card proposed'),tr('${playerName(p)} joue ${pending!.def.name}.','${playerName(p)} plays ${pending!.def.name}.'),unit:pending);
          prepend([Task('mindbug',1-p)]);
        }else if(m.kind=='attack'){
          prepend([Task('attackStart',p,id:m.a),Task('end',1-active)]);
        }else{
          resolveAction(m,p,normal:true);
        }
      case 'mindbug':
        final steal=m.kind=='mindbug',controller=steal?p:1-p;
        if(steal)own.bugs--;
        final c=pending!;pending=null;sides[controller].board.add(c);
        if(_eventSink!=null)emit(steal?'mindbug':'play',steal?tr('Mindbug !','Mindbug!'):tr('Carte acceptée','Card accepted'),steal?tr('${playerName(p)} prend le contrôle de ${c.def.name}. Le joueur actif conserve son tour.','${playerName(p)} takes control of ${c.def.name}. The active player continues their turn.'):tr('${c.def.name} rejoint le terrain de ${playerName(controller)}.','${c.def.name} enters ${playerName(controller)}\'s board.'),unit:c,controller:controller);
        prepend([
          if(c.def.octonite>0)Task('allocate',controller,id:c.uid,n:c.def.octonite),
          Task('playEffect',controller,id:c.uid),Task('quickCheck',controller,id:c.uid),
          steal?Task('turn',active):Task('end',1-active),
        ]);
      case 'allocate':
        final c=board(m.a)!;c.tokens++;
        if(_eventSink!=null)emit('token','Octonite +1',tr('${c.def.name} possède ${c.tokens} octonite(s).','${c.def.name} has ${c.tokens} octonite.'),unit:c,controller:owner(c.uid));
        if(t.n>1)prepend([Task('allocate',p,id:t.id,n:t.n-1)]);
      case 'quick':
        if(m.kind=='attack')prepend([Task('attackStart',p,id:m.a)]);
        if(m.kind=='action')resolveAction(m,p,normal:false);
      case 'hunter':
        if(m.kind=='hunt'){if(_eventSink!=null)emit('attack',tr('Chasseur','Hunter'),tr('${board(t.id)?.def.name??"Créature"} cible ${board(m.a)?.def.name??"une créature"}.','${board(t.id)?.def.name??"Creature"} targets ${board(m.a)?.def.name??"a creature"}.'),unit:board(t.id),controller:p);combat(t.id,m.a,p);}
        else prepend([Task('block',1-p,id:t.id)]);
      case 'block':
        if(m.kind=='pass'){own.hp--;if(_eventSink!=null)emit('damage',tr('Attaque non bloquée','Unblocked attack'),tr('${playerName(p)} perd 1 PV (reste ${own.hp}).','${playerName(p)} loses 1 life (${own.hp} remaining).'),unit:board(t.id),controller:1-p,targetPlayer:p);checkWin();}
        else{if(_eventSink!=null)emit('block',tr('Blocage','Block'),tr('${board(m.a)?.def.name??"Créature"} bloque ${board(t.id)?.def.name??"l’attaque"}.','${board(m.a)?.def.name??"Creature"} blocks ${board(t.id)?.def.name??"the attack"}.'),unit:board(m.a),controller:p);combat(t.id,m.a,1-p);}
      case 'fury':
        if(m.kind=='attack')prepend([Task('attackStart',p,id:m.a,n:1)]);
      case 'discard4':case 'discard_self':
        final c=own.hand.firstWhere((c)=>c.uid==m.a);
        own.hand.remove(c);own.discard.add(c);own.refill();
        if(_eventSink!=null)emit('discard',tr('Défausse','Discard'),tr('${playerName(p)} défausse ${c.def.name}.','${playerName(p)} discards ${c.def.name}.'),unit:c);
        if(t.kind=='discard4'&&c.def.power>=4){own.hp--;if(_eventSink!=null)emit('damage',tr('Perte de PV','Life lost'),tr('${playerName(p)} perd 1 PV (reste ${own.hp}).','${playerName(p)} loses 1 life (${own.hp} remaining).'));}
      case 'sacrifice':if(_eventSink!=null)emit('effect',tr('Choix de destruction','Choose creatures to defeat'),tr('${playerName(p)} désigne les créatures à détruire.','${playerName(p)} chooses creatures to defeat.'));destroy([if(m.a.isNotEmpty)m.a,if(m.b.isNotEmpty)m.b]);
      case 'garden_discard':
        final c=own.hand.firstWhere((c)=>c.uid==m.a);own.hand.remove(c);own.discard.add(c);own.refill();
        if(_eventSink!=null)emit('discard',tr('Défausse','Discard'),c.def.name,unit:c);
        if(t.n>1)prepend([Task('garden_discard',p,n:t.n-1)]);
      case 'reveal_wipe':
        if(m.kind=='reveal'){
          final c=own.hand.firstWhere((c)=>c.uid==m.a);
          if(_eventSink!=null)emit('effect',tr('Carte révélée','Card revealed'),c.def.name,unit:c);
          destroy(sides[1-p].board.where((e)=>c.def.keywords.any((k)=>has(e,1-p,k))).map((e)=>e.uid).toList());
        }
      case 'copy_play':
        if(m.kind=='reveal'){
          final c=own.hand.firstWhere((c)=>c.uid==m.a);
          if(_eventSink!=null)emit('effect',tr('Effet Jouer copié','Play effect copied'),c.def.name,unit:c);
          prepend([Task('playEffect',p,id:t.id,ids:[c.def.id])]);
        }
      case 'revive_death':
        final c=card(m.a)!;for(final side in sides){side.discard.remove(c);}enter(c,p);
      case 'paid_recover':
        final c=own.discard.firstWhere((c)=>c.uid==m.a);own.discard.remove(c);resetCard(c);own.hand.add(c);
      case 'death_token_target':destroy([m.a]);
      case 'marmite_token':
        final c=board(m.a)!;c.tokens++;if(_eventSink!=null)emit('token','Octonite +1',c.def.name,unit:c,controller:owner(c.uid));
      case 'discard_control':
        if(m.kind=='discard_pair'){
          final a=own.hand.firstWhere((c)=>c.uid==m.a),b=own.hand.firstWhere((c)=>c.uid==m.b);
          own.hand.remove(a);own.hand.remove(b);own.discard.addAll([a,b]);own.refill();
          prepend([Task('control_target',p)]);
        }
      case 'control_target':takeControl(m.a,p);
      case 'deathOrder':
        final rest=t.ids.where((id)=>id!=m.a).toList();
        prepend([Task('death',owner(m.a),id:m.a),if(rest.isNotEmpty)Task('deathOrder',active,ids:rest)]);
      default:throw StateError('Unknown decision ${t.kind}');
    }
    settle();
  }
  void combat(String attacker,String blocker,int p){
    final a=board(attacker),b=board(blocker);if(a==null||b==null)return;
    final ap=power(a,p),bp=power(b,1-p);
    if(_eventSink!=null)emit('combat','Combat',tr('${a.def.name} ($ap) contre ${b.def.name} ($bp).','${a.def.name} ($ap) vs ${b.def.name} ($bp).'),unit:a,controller:p,targetId:b.uid);
    final dead=<String>[
      if(ap<=bp||has(b,1-p,CardKeyword.poisonous))a.uid,
      if(bp<=ap||has(a,p,CardKeyword.poisonous))b.uid,
    ];destroy(dead);
  }
  void destroy(List<String> ids){
    final candidates=<({Unit c,int p,bool tough})>[];
    for(final id in ids.toSet()){
      final c=board(id);if(c==null)continue;final p=owner(id);
      candidates.add((c:c,p:p,tough:has(c,p,CardKeyword.tough)&&!c.spent));
    }
    final deaths=<String>[];
    for(final x in candidates){
      if(x.tough){x.c.spent=true;if(_eventSink!=null)emit('shield',tr('Coriace consommé','Tough spent'),tr('${x.c.def.name} résiste à la destruction.','${x.c.def.name} survives defeat.'),unit:x.c,controller:x.p);continue;}
      sides[x.p].board.remove(x.c);sides[x.p].discard.add(x.c);
      if(_eventSink!=null)emit('destroy',tr('Créature détruite','Creature defeated'),tr('${x.c.def.name} rejoint la défausse de ${playerName(x.p)}.','${x.c.def.name} enters ${playerName(x.p)}\'s discard pile.'),unit:x.c,controller:x.p);
      if(deathEffects.contains(mechanic(x.c)))deaths.add(x.c.uid);
    }
    if(deaths.isNotEmpty)prepend([Task('deathOrder',active,ids:deaths)]);
  }
  void settle(){
    for(int guard=0;guard<2000;guard++){
      checkWin();if(winner>=0)return;
      if(queue.isEmpty)throw StateError('Decision queue empty');
      final t=queue.first,p=t.actor,own=sides[p],opp=sides[1-p],u=board(t.id);
      if(t.kind=='turn'){
        if(own.hand.isEmpty&&own.board.isEmpty){winner=1-p;queue.clear();if(_eventSink!=null)emit('finish',tr('Fin de partie','Game over'),tr('${playerName(p)} ne dispose plus d’action. ${playerName(winner)} gagne.','${playerName(p)} has no legal action. ${playerName(winner)} wins.'));}return;
      }
      if({'mindbug','allocate','hunter','block','fury','quick','sacrifice','discard4','discard_self','deathOrder','garden_discard','reveal_wipe','copy_play','revive_death','paid_recover','death_token_target','marmite_token','discard_control','control_target'}.contains(t.kind)){
        // These phases always contain an explicit accept/pass/skip/direct option.
        if(!{'mindbug','hunter','block','fury','quick','sacrifice','reveal_wipe','copy_play','discard_control'}.contains(t.kind)&&legal().isEmpty){queue.removeAt(0);continue;}
        // Forced decisions are explicit too, except a no-Mindbug acceptance.
        if(t.kind=='mindbug'&&own.bugs==0){applyLegal(const Move('accept'));return;}
        return;
      }
      queue.removeAt(0);
      switch(t.kind){
        case 'end':
          active=p;turn++;
          for(final s in sides){for(final c in s.board){c.bonus=0;c.tempSneaky=false;}}
          prepend([Task('turn',p)]);
          if(_eventSink!=null)emit('turn',tr('Tour $turn','Turn $turn'),tr('${playerName(p)} prend la main.','${playerName(p)} takes their turn.'));
        case 'playEffect':
          if(u==null)break;
          switch(t.ids.isEmpty?mechanic(u):catalog[t.ids.first]!.mechanic){
            case 'reveal_wipe':prepend([Task('reveal_wipe',p,id:u.uid)]);
            case 'revive_death':prepend([Task('revive_death',p,id:u.uid)]);
            case 'copy_play':prepend([Task('copy_play',p,id:u.uid)]);
            case 'discard_control':prepend([Task('discard_control',p,id:u.uid)]);
            case 'steal_life':
              if(own.hp<opp.hp){opp.hp--;own.hp++;if(_eventSink!=null)emit('effect',tr('Jouer · ${u.def.name}','Play · ${u.def.name}'),tr('1 PV volé : ${playerName(p)} a ${own.hp} PV, ${playerName(1-p)} en a ${opp.hp}.','1 life stolen: ${playerName(p)} has ${own.hp} life, ${playerName(1-p)} has ${opp.hp}.'),unit:u,controller:p);}
              else{if(_eventSink!=null)emit('effect',tr('Jouer · ${u.def.name}','Play · ${u.def.name}'),tr('Condition non remplie : aucun PV volé.','Condition not met: no life stolen.'),unit:u,controller:p);}
            case 'discard4':
              if(opp.hand.isNotEmpty){if(_eventSink!=null)emit('effect',tr('Jouer · ${u.def.name}','Play · ${u.def.name}'),u.def.effect,unit:u,controller:p);prepend([Task('discard4',1-p)]);}
            case 'sacrifice':
              if(_eventSink!=null)emit('effect',tr('Jouer · ${u.def.name}','Play · ${u.def.name}'),u.def.effect,unit:u,controller:p);prepend([Task('sacrifice',p,id:u.uid)]);
          }
        case 'quickCheck':
          if(u!=null&&has(u,p,CardKeyword.swift)){if(_eventSink!=null)emit('effect',tr('Rapide · ${u.def.name}','Fast · ${u.def.name}'),tr('Une action immédiate peut être choisie.','An immediate action may be chosen.'),unit:u,controller:p);prepend([Task('quick',p,id:u.uid)]);}
        case 'attackStart':
          if(u==null)break;
          if(_eventSink!=null)emit('attack',t.n==1?tr('Furie · deuxième attaque','Frenzy · second attack'):tr('Attaque','Attack'),tr('${playerName(p)} attaque avec ${u.def.name}.','${playerName(p)} attacks with ${u.def.name}.'),unit:u,controller:p);
          prepend([Task('attackDefend',p,id:u.uid),if(t.n==0)Task('furyCheck',p,id:u.uid)]);
          switch(mechanic(u)){
            case 'garden_discard':
              final count=own.board.fold<int>(0,(n,c)=>n+c.tokens);
              if(count>0&&opp.hand.isNotEmpty)prepend([Task('garden_discard',1-p,n:min(count,opp.hand.length))]);
            case 'paid_recover':if(u.tokens>0){u.tokens--;prepend([Task('paid_recover',p,id:u.uid)]);}
            case 'paid_unused':if(u.tokens>0){u.tokens--;if(unused.isNotEmpty){own.hand.add(unused.removeAt(0));if(_eventSink!=null)emit('effect',tr('Pioche inutilisée','Unused pile draw'),playerName(p));}}
            case 'marmite':prepend([Task('marmite_token',p,id:u.uid)]);
            case 'wipe_keywords':
              if(_eventSink!=null)emit('effect',tr('Attaque · ${u.def.name}','Attack · ${u.def.name}'),u.def.effect,unit:u,controller:p);
              destroy(opp.board.where((c)=>has(c,1-p,CardKeyword.sneaky)||has(c,1-p,CardKeyword.poisonous)).map((c)=>c.uid).toList());
            case 'boost8':u.bonus+=8;if(_eventSink!=null)emit('effect',tr('Puissance +8','+8 power'),u.def.name,unit:u,controller:p);
            case 'paid_boost8':if(u.tokens>0){u.tokens--;u.bonus+=8;if(_eventSink!=null)emit('effect',tr('Octonite · puissance +8','Octonite · +8 power'),u.def.name,unit:u,controller:p);}
            case 'paid_sneaky':if(u.tokens>0){u.tokens--;u.tempSneaky=true;if(_eventSink!=null)emit('effect',tr('Octonite · Furtif','Octonite · Sneaky'),u.def.name,unit:u,controller:p);}
            case 'wipe':if(u.tokens>0){u.tokens--;if(_eventSink!=null)emit('effect','Octonite · ${u.def.name}',u.def.effect,unit:u,controller:p);destroy(opp.board.map((c)=>c.uid).toList());}
          }
        case 'attackDefend':
          if(u==null)break;
          if(has(u,p,CardKeyword.hunter)&&opp.board.isNotEmpty)prepend([Task('hunter',p,id:u.uid)]);
          else prepend([Task('block',1-p,id:u.uid)]);
        case 'furyCheck':
          if(u!=null&&has(u,p,CardKeyword.frenzy)){if(_eventSink!=null)emit('effect',tr('Furie · ${u.def.name}','Frenzy · ${u.def.name}'),tr('Une seconde attaque est disponible.','A second attack is available.'),unit:u,controller:p);prepend([Task('fury',p,id:u.uid)]);}
        case 'death':
          final c=card(t.id);if(c==null)break;
          if(opp.board.any((e)=>mechanic(e)=='suppress_death')){if(_eventSink!=null)emit('shield',tr('Effet Détruit neutralisé','Defeated effect suppressed'),c.def.name,unit:c);break;}
          if(_eventSink!=null)emit('effect',tr('Détruit · ${c.def.name}','Defeated · ${c.def.name}'),c.def.effect,unit:c);
          switch(mechanic(c)){
            case 'steal_hand':
              if(opp.hand.isNotEmpty){own.hand.add(opp.hand.removeAt(nextRandom(opp.hand.length)));opp.refill();if(_eventSink!=null)emit('effect',tr('Carte volée','Card stolen'),playerName(p));}
            case 'death_token_target':prepend([Task('death_token_target',p,id:c.uid)]);
            case 'marmite':opp.hp-=c.tokens;if(_eventSink!=null)emit('damage','Marmite Trooper',tr('${c.tokens} PV perdus','${c.tokens} life lost'));
            case 'heal2':own.hp+=2;if(_eventSink!=null)emit('heal',tr('+2 PV','+2 life'),tr('${playerName(p)} possède ${own.hp} PV.','${playerName(p)} has ${own.hp} life.'));
            case 'destroy_big':destroy(opp.board.where((e)=>power(e,1-p)>=7).map((e)=>e.uid).toList());
            case 'last_wipe':if(own.board.isEmpty)destroy(opp.board.map((e)=>e.uid).toList());
            case 'recover_bug':if(own.bugs==0){own.bugs++;if(_eventSink!=null)emit('mindbug',tr('Mindbug récupéré','Mindbug refreshed'),playerName(p));}
            case 'discard_self':if(own.hand.isNotEmpty)prepend([Task('discard_self',p)]);
          }
        default:throw StateError('Unknown task ${t.kind}');
      }
    }
    throw StateError('Resolution limit exceeded');
  }
  String get key{
    String units(List<Unit> cs)=>cs.map((c)=>'${c.uid}:${c.def.id}:${c.tokens}:${c.bonus}:${c.spent}:${c.tempSneaky}').join(',');
    return '$active/$turn/$winner/$randomState/${units(unused)}/${queue.map((t)=>t.key).join("|")}/${pending==null?"":units([pending!])}/${sides.map((s)=>"${s.hp}:${s.bugs}:${units(s.hand)}:${units(s.deck)}:${units(s.board)}:${units(s.discard)}").join("|")}';
  }
}


/// A sanitized information set. Never includes the actual unknown identities or order.
class GameObservation {
  final Game _visible;
  final int viewer;
  final List<int> deckSizes;
  final int otherHandSize;
  GameObservation._(this._visible,this.viewer,this.deckSizes,this.otherHandSize);
  factory GameObservation.fromGame(Game g,int viewer){
    final sides=[Side(),Side()];
    for(int p=0;p<2;p++){
      final source=g.sides[p], dest=sides[p];
      dest.hp=source.hp;dest.bugs=source.bugs;
      dest.board.addAll(source.board.map((u)=>u.clone()));
      dest.discard.addAll(source.discard.map((u)=>u.clone()));
      if(p==viewer)dest.hand.addAll(source.hand.map((u)=>u.clone()));
    }
    final visible=Game._(g.catalog,g.pool,g.dataRevision,g.rotationId,g.rotationRevision,
      sides,List.of(g.queue),g.active,g.turn,g.winner,[],pending:g.pending?.clone());
    return GameObservation._(visible,viewer,g.sides.map((s)=>s.deck.length).toList(),g.sides[1-viewer].hand.length);
  }
  List<Move> get legal=>_visible.legal();
  Game sample(Random random){
    final g=_visible.simulationCopy(), remaining=Map<String,int>.of(g.pool);
    for(final s in g.sides){for(final c in [...s.hand,...s.board,...s.discard]){
      remaining.update(c.def.id,(n)=>n-1,ifAbsent:()=>-1);
    }}
    if(g.pending!=null)remaining.update(g.pending!.def.id,(n)=>n-1,ifAbsent:()=>-1);
    if(remaining.values.any((n)=>n<0))throw StateError('Inconsistent public observation');
    final bag=<CardDefinition>[];
    for(final e in remaining.entries){for(int i=0;i<e.value;i++){bag.add(g.catalog[e.key]!);}}
    bag.shuffle(random);
    int index=0;
    final taken={for(final s in g.sides)for(final c in [...s.hand,...s.board,...s.discard])c.uid,if(g.pending!=null)g.pending!.uid};
    Unit next(){var id='sample_${index}';while(taken.contains(id)){id='_$id';}taken.add(id);return Unit(id,bag[index++]);}
    if(bag.length<otherHandSize+deckSizes[0]+deckSizes[1])throw StateError('Not enough unknown cards');
    for(int i=0;i<otherHandSize;i++){g.sides[1-viewer].hand.add(next());}
    for(int p=0;p<2;p++){for(int i=0;i<deckSizes[p];i++){g.sides[p].deck.add(next());}}
    while(index<bag.length){g.unused.add(next());}
    g.randomState=random.nextInt(1<<30);
    return g;
  }
}

/// Public board and acting player's private hand, canonicalized independently of hidden instance IDs.
String informationKey(Game g,int actor){
  String describe(Unit c)=>'${c.def.id}:${c.tokens}:${c.bonus}:${c.spent}:${c.tempSneaky}';
  String position(String id){
    if(g.pending?.uid==id)return 'pending';
    for(int p=0;p<2;p++){
      final s=g.sides[p];
      for(int i=0;i<s.board.length;i++){if(s.board[i].uid==id)return 'b$p:$i';}
      for(int i=0;i<s.discard.length;i++){if(s.discard[i].uid==id)return 'd$p:$i';}
      if(p==actor){for(int i=0;i<s.hand.length;i++){if(s.hand[i].uid==id)return 'h:${s.hand[i].def.id}';}}
    }
    return '';
  }
  return '${g.active}/${g.actor}/${g.phase}/${g.pending?.def.id}/'
    '${g.queue.map((t)=>"${t.kind}:${t.actor}:${position(t.id)}:${t.n}:${t.ids.map((id)=>g.catalog.containsKey(id)?id:position(id)).join(",")}").join("|")}/'
    '${g.sides.map((s)=>"${s.hp}:${s.bugs}:${s.hand.length}:${s.deck.length}:${s.board.map(describe).join(",")}:${s.discard.map(describe).join(",")}").join("|")}/'
    '${(g.sides[actor].hand.map((u)=>u.def.id).toList()..sort()).join(",")}';
}
String informationMove(Game g,Move m){
  String pos(String id){
    if(id.isEmpty)return '';
    for(int p=0;p<2;p++){
      final s=g.sides[p];
      for(int i=0;i<s.board.length;i++){if(s.board[i].uid==id)return 'b$p:$i';}
      for(int i=0;i<s.discard.length;i++){if(s.discard[i].uid==id)return 'd$p:$i';}
      if(p==g.actor){for(final c in s.hand){if(c.uid==id)return 'h:${c.def.id}';}}
    }
    return id;
  }
  return '${m.kind}:${pos(m.a)}:${pos(m.b)}';
}
