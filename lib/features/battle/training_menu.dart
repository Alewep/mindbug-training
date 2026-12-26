import '../../data/app_language.dart';
import 'package:flutter/material.dart';
import '../../data/data_store.dart';
import '../../engine/game_engine.dart';
import '../../ai/search.dart';
import 'game_page.dart';
class TrainingMenu extends StatefulWidget {
  const TrainingMenu({super.key});
  @override State<TrainingMenu> createState()=>_TrainingMenuState();
}
class _TrainingMenuState extends State<TrainingMenu>{
  AiMode mode=AiMode.hidden; int depth=5;
  final store=DataStore.instance;
  @override Widget build(BuildContext context)=>ListenableBuilder(listenable:store,builder:(context,_){
    final data=store.data,r=store.selected;
    final supported=r?.copies.entries.where((e)=>Game.supports(data!.cards[e.key]!)).toList()??const <MapEntry<String,int>>[];
    final count=supported.fold<int>(0,(n,e)=>n+e.value);
    final exact=r?.complete==true&&supported.length==r?.copies.length;
    return Scaffold(appBar:AppBar(title:Text(tr('Entraînement','Training'))),body:SafeArea(child:ListView(
      padding:const EdgeInsets.all(16),children:[
        Text(r?.name??tr('Aucune rotation sélectionnée','No rotation selected'),style:Theme.of(context).textTheme.titleLarge),
        Text(tr('$count exemplaires pris en charge sur ${r?.total??0}','$count supported copies out of ${r?.total??0}')),
        if(!exact)Text(tr('Sous-ensemble expérimental : cartes non implémentées exclues. Ce n’est pas la rotation classée complète.','Experimental pool: unsupported cards excluded. This is not a verified ranked rotation.')),
        const SizedBox(height:16),
        for(final (m,label,subtitle) in [
          (AiMode.local,tr('Deux joueurs','Two players'),tr('Tour par tour sur le même téléphone','Take turns on the same phone')),
          (AiMode.minimax,'Minimax',tr('Information complète, mains et pioches connues','Perfect information, known hands and decks')),
          (AiMode.hidden,tr('ISMCTS expérimental','Experimental ISMCTS'),tr('Main et pioches adverses cachées','Hidden enemy hand and decks')),
        ]) RadioListTile<AiMode>(value:m,groupValue:mode,onChanged:(v)=>setState(()=>mode=v!),title:Text(label),subtitle:Text(subtitle)),
        if(mode!=AiMode.local)SegmentedButton<int>(
          segments:[ButtonSegment(value:3,label:Text(tr('Rapide','Fast'))),const ButtonSegment(value:5,label:Text('Normal')),const ButtonSegment(value:7,label:Text('Expert'))],
          selected:{depth},onSelectionChanged:(v)=>setState(()=>depth=v.first),showSelectedIcon:false),
        const SizedBox(height:16),
        FilledButton(onPressed:data==null||r==null||count<20?null:(){
          try{
            final game=Game.start(data,r,trainingSubset:!exact);
            Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>GamePage(game:game,mode:mode,depth:depth)));
          }catch(e){ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}
        },child:Text(exact?tr('Nouvelle partie','New game'):tr('Partie d’entraînement filtrée','Experimental training game'))),
        Text(tr('Scores heuristiques et moteur de règles en cours de validation.','Heuristic scores and rules engine are still being validated.')),
      ])));
  });
}
