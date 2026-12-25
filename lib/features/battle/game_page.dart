import 'dart:math';
import 'package:flutter/material.dart';
import '../../engine/game_engine.dart';
import '../../ai/search.dart';
import '../../shared/cards/card_view_data.dart';
import '../../shared/cards/creature_card.dart';
import 'battle_board.dart';

class GamePage extends StatefulWidget{
  final Game game;
  final AiMode mode;
  final int depth;
  const GamePage({super.key,required this.game,required this.mode,required this.depth});
  @override State<GamePage> createState()=>_GamePageState();
}
class _GamePageState extends State<GamePage>{
  late Game game;
  CardDensity density=CardDensity.compact;
  String? selectedId,error;
  SearchJob? job;
  SearchResult? last;
  bool thinking=false,paused=false;
  int ticket=0;
  final random=Random();
  @override void initState(){super.initState();game=widget.game.clone();WidgetsBinding.instance.addPostFrameCallback((_)=>_next());}
  @override void dispose(){ticket++;job?.cancel();super.dispose();}
  bool get local=>widget.mode==AiMode.local;
  bool get aiTurn=>!local&&game.winner<0&&game.actor==1;
  int get bottom=>local&&game.winner<0?game.actor:0;
  Future<void> _next() async{
    if(!mounted||!aiTurn||thinking||paused)return;
    final current=++ticket;
    final worker=SearchJob();job=worker;
    setState((){thinking=true;error=null;});
    final duration=switch(widget.depth){3=>350,5=>1100,_=>2600};
    // Hidden worker receives only the sanitized information set.
    final request=widget.mode==AiMode.hidden
      ?SearchRequest.hidden(GameObservation.fromGame(game,1),player:1,depth:widget.depth,millis:duration,seed:random.nextInt(1<<30))
      :SearchRequest.full(game.clone(),player:1,depth:widget.depth,millis:duration);
    try{
      final result=await worker.run(request);
      if(!mounted||current!=ticket)return;
      setState((){
        thinking=false;last=result;job=null;
        if(result!=null&&game.legal().contains(result.move)){game=game.after(result.move);selectedId=null;}
        else{paused=true;error='Recherche annulée ou action non valide.';}
      });
      if(mounted)WidgetsBinding.instance.addPostFrameCallback((_)=>_next());
    }catch(e){
      if(!mounted||current!=ticket)return;
      setState((){thinking=false;paused=true;error='$e';job=null;});
    }
  }
  void _cancel(){
    ticket++;job?.cancel();job=null;
    setState((){thinking=false;paused=true;});
  }
  void _apply(Move m){
    if(aiTurn||!game.legal().contains(m))return;
    setState((){game=game.after(m);selectedId=null;error=null;});
    _next();
  }
  void _inspect(CardViewData c)=>showModalBottomSheet<void>(context:context,isScrollControlled:true,builder:(context)=>
    SafeArea(child:SingleChildScrollView(padding:const EdgeInsets.all(20),child:Column(mainAxisSize:MainAxisSize.min,children:[
      CreatureCard(card:c,density:CardDensity.comfort),const SizedBox(height:12),Text(c.name),
      Text(c.effect.isEmpty?'Aucun effet textuel':c.effect),TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Fermer')),
    ]))));
  void _history()=>showModalBottomSheet<void>(context:context,builder:(context)=>SafeArea(child:ListView(
    children:[const ListTile(title:Text('Historique public')),for(final line in game.history.reversed)ListTile(dense:true,title:Text(line))])));
  void _fullInfo()=>showModalBottomSheet<void>(context:context,builder:(context)=>SafeArea(child:ListView(
    children:[for(int p=0;p<2;p++)...[
      ListTile(title:Text('Joueur ${p+1} · Main')),for(final c in game.sides[p].hand)ListTile(title:Text(c.def.name)),
      ListTile(title:Text('Joueur ${p+1} · Pioche (ordre)')),for(final c in game.sides[p].deck)ListTile(title:Text(c.def.name)),
    ]])));
  String get prompt=>switch(game.phase){
    'finished'=>game.winner==2?'Égalité':local?'Joueur ${game.winner+1} gagne':game.winner==0?'Victoire !':'Défaite',
    'mindbug'=>'Utiliser un Mindbug ?', 'allocate'=>'Répartir l’octonite (${game.queue.first.n})',
    'block'=>'Bloquer ou laisser passer ?', 'hunter'=>'Choisir une cible de Chasseur',
    'quick'=>'Utiliser Rapide ?', 'fury'=>'Deuxième attaque Furie ?',
    'sacrifice'=>'Choisir les créatures à détruire', 'discard4'||'discard_self'=>'Choisir la carte à défausser',
    'deathOrder'=>'Choisir l’ordre des effets Détruit', _=>'Choisir une action',
  };
  @override Widget build(BuildContext context){
    final p=bottom,o=1-p,own=game.sides[p],enemy=game.sides[o];
    final legal=aiTurn?const<Move>[]:game.legal();
    final selected=selectedId;
    final filtered=selected==null?legal:legal.where((m)=>m.a==selected||m.b==selected).toList();
    final moves=filtered.isEmpty?legal:filtered;
    final pending=game.pending;
    return Scaffold(appBar:AppBar(title:Text(local?'Partie locale':widget.mode==AiMode.hidden?'IA · ISMCTS':'IA · Minimax'),
      actions:[
        if(widget.mode==AiMode.minimax)IconButton(tooltip:'Information complète',onPressed:_fullInfo,icon:const Icon(Icons.visibility)),
        IconButton(tooltip:'Historique',onPressed:_history,icon:const Icon(Icons.history)),
      ]),body:SafeArea(child:Column(children:[
        Padding(padding:const EdgeInsets.symmetric(horizontal:8),child:SegmentedButton<CardDensity>(
          segments:[for(final d in CardDensity.values)ButtonSegment(value:d,label:Text(d.label))],
          selected:{density},onSelectionChanged:(v)=>setState(()=>density=v.first),showSelectedIcon:false)),
        Text('Tour ${game.turn} · Décision J${game.actor+1} · Moteur expérimental',
          style:Theme.of(context).textTheme.labelSmall),
        if(pending!=null)ListTile(dense:true,leading:Text('${pending.def.power}'),title:Text('Carte proposée : ${pending.def.name}'),
          subtitle:Text(pending.def.effect,maxLines:2,overflow:TextOverflow.ellipsis),
          onTap:()=>_inspect(game.view(pending))),
        Expanded(child:BattleBoard(enemy:enemy.board.map((c)=>game.view(c,controller:o)).toList(),
          own:own.board.map((c)=>game.view(c,controller:p)).toList(),hand:own.hand.map((c)=>game.view(c)).toList(),
          density:density,selectedId:selected,targets:legal.map((m)=>m.a).where((id)=>id.isNotEmpty).toSet(),
          enemyHp:enemy.hp,ownHp:own.hp,enemyMindbugs:enemy.bugs,ownMindbugs:own.bugs,
          enemyHand:enemy.hand.length,enemyDeck:enemy.deck.length,ownDeck:own.deck.length,
          enemyDiscard:enemy.discard.length,ownDiscard:own.discard.length,status:prompt,
          onSelect:(c)=>setState(()=>selectedId=selectedId==c.id?null:c.id),onInspect:_inspect)),
        const Divider(height:1),
        Padding(padding:const EdgeInsets.fromLTRB(8,4,8,6),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text(prompt,style:const TextStyle(fontWeight:FontWeight.w700)),
          if(error!=null)Text(error!,maxLines:2,overflow:TextOverflow.ellipsis),
          if(aiTurn)Row(children:[
            Expanded(child:Text(thinking?'L’IA réfléchit…':'IA en pause')),
            TextButton(onPressed:thinking?_cancel:(){setState(()=>paused=false);_next();},child:Text(thinking?'Annuler':'Reprendre')),
          ]),
          if(thinking)const LinearProgressIndicator(),
          if(last!=null)Text('${last!.method} · ${last!.nodes} nœuds',style:Theme.of(context).textTheme.labelSmall),
          if(!aiTurn&&game.winner<0)SizedBox(height:100,child:ListView(children:[
            if(selected!=null)TextButton(onPressed:()=>setState(()=>selectedId=null),child:const Text('Toutes les actions')),
            for(final m in moves)Padding(padding:const EdgeInsets.only(bottom:3),child:FilledButton.tonal(
              onPressed:()=>_apply(m),child:Text(game.label(m),textAlign:TextAlign.center))),
          ])),
          if(game.winner>=0)FilledButton(onPressed:()=>Navigator.pop(context),child:const Text('Retour')),
        ])),
      ])));
  }
}
