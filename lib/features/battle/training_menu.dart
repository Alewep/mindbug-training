import '../../ai/model_store.dart';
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
  AiMode mode=AiMode.sampled; int depth=4;
  int budget=2000;
  String evaluator='small';
  final store=DataStore.instance;
  @override Widget build(BuildContext context)=>ListenableBuilder(listenable:store,builder:(context,_){
    final data=store.data,r=store.selected;
    final models=ModelStore.instance.compatible(data,r);
    final chosen=models.containsKey(evaluator)?evaluator:'heuristic';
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
          (AiMode.sampled,tr('Recherche échantillonnée','Sampled search'),tr('Information cachée, deux mondes échantillonnés','Hidden information, two sampled worlds')),
          (AiMode.hidden,tr('ISMCTS expérimental','Experimental ISMCTS'),tr('Arbre de simulations à information cachée','Hidden-information simulation tree')),
          (AiMode.random,tr('Aléatoire','Random'),tr('Actions légales uniformément aléatoires (référence Elo 0)','Uniform random legal actions (Elo 0 reference)')),
        ]) RadioListTile<AiMode>(value:m,groupValue:mode,onChanged:(v)=>setState((){mode=v!;if(mode==AiMode.hidden&&depth==1)depth=2;}),title:Text(label),subtitle:Text(subtitle)),
        if(mode!=AiMode.local&&mode!=AiMode.random)...[
          const SizedBox(height:12),
          Text(tr('Fonction d’évaluation','Evaluation function'),style:Theme.of(context).textTheme.titleMedium),
          for(final id in ['heuristic','small','deep'])RadioListTile<String>(
            value:id,groupValue:chosen,onChanged:id=='heuristic'||models.containsKey(id)?(v)=>setState(()=>evaluator=v!):null,
            title:Text(id=='heuristic'?tr('Heuristique classique','Classic heuristic'):id=='small'?tr('Réseau léger','Small neural net'):tr('Réseau profond','Deep neural net')),
            subtitle:Text(id=='heuristic'?tr('Sans réseau','No network'):models.containsKey(id)?
              models[id]!.arch.join(' → '):tr('Poids entraînés compatibles non disponibles','Compatible trained weights unavailable'))),
          if(ModelStore.instance.error!=null)Text(tr('Certains modèles sont indisponibles.','Some models are unavailable.')),
          Text(mode==AiMode.hidden?tr('Budget de simulation ISMCTS','ISMCTS simulation budget'):tr('Profondeur de recherche','Search depth')),
          Wrap(spacing:6,runSpacing:4,children:[
            for(final d in (mode==AiMode.hidden?[2,3,4,5,7]:[1,2,3,4,5,7]))
              ChoiceChip(label:Text(d==1?tr('Direct (1 coup)','Greedy (1 move)'):'$d'),selected:depth==d,onSelected:(_)=>setState(()=>depth=d)),
          ]),
          Text(tr('Temps de calcul maximal','Maximum thinking time')),
          Wrap(spacing:6,children:[for(final ms in [500,1000,2000,4000,8000])ChoiceChip(label:Text('${ms/1000} s'),selected:budget==ms,onSelected:(_)=>setState(()=>budget=ms))]),
          if(mode!=AiMode.hidden)Text(tr('La profondeur réellement terminée dépend de la position et du temps disponible.','Completed depth depends on the position and time budget.')),
          if(mode==AiMode.sampled&&depth==1)Text(tr('Évalue les coups légaux sans explorer les réponses.','Evaluates legal moves without exploring replies.')),
        ],
        const SizedBox(height:16),
        FilledButton(onPressed:data==null||r==null||count<20?null:(){
          try{
            final game=Game.start(data,r,trainingSubset:!exact);
            Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>GamePage(game:game,mode:mode,depth:depth,model:models[chosen],modelId:chosen,budgetMs:budget)));
          }catch(e){ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}
        },child:Text(exact?tr('Nouvelle partie','New game'):tr('Partie d’entraînement filtrée','Experimental training game'))),
        Text(tr('Scores heuristiques et moteur de règles en cours de validation.','Heuristic scores and rules engine are still being validated.')),
      ])));
  });
}
