import '../../ai/model_store.dart';
import '../../data/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../data/data_store.dart';
import '../../engine/game_engine.dart';
import '../../ai/search.dart';
import 'game_page.dart';

class TrainingMenu extends StatefulWidget {
  const TrainingMenu({super.key});
  @override State<TrainingMenu> createState()=>_TrainingMenuState();
}
class _TrainingMenuState extends State<TrainingMenu>{
  AiMode mode=AiMode.sampled;
  String evaluator=ModelStore.preferredId;
  bool quiescence=false;
  bool coaching=false;
  final depth=TextEditingController(text:'5');
  final seconds=TextEditingController(text:'2');
  final form=GlobalKey<FormState>();
  final store=DataStore.instance;
  bool get usesSearch=>mode!=AiMode.local&&mode!=AiMode.random;
  @override void dispose(){depth.dispose();seconds.dispose();super.dispose();}
  String? range(String? value,int min,int max){
    final n=int.tryParse(value??'');
    return n==null||n<min||n>max?tr('De $min à $max','From $min to $max'):null;
  }
  InputDecoration field(String label,{String? suffix,String? hint})=>InputDecoration(
    labelText:label,suffixText:suffix,helperText:hint,border:const OutlineInputBorder(),
    isDense:true,contentPadding:const EdgeInsets.symmetric(horizontal:14,vertical:16));
  Widget number(TextEditingController controller,String key,String label,int min,int max,{String? unit})=>
    TextFormField(key:ValueKey(key),controller:controller,
      keyboardType:TextInputType.number,textInputAction:TextInputAction.done,
      inputFormatters:[FilteringTextInputFormatter.digitsOnly],
      decoration:field(label,suffix:unit,hint:'$min – $max'),
      validator:(v)=>range(v,min,max),autovalidateMode:AutovalidateMode.onUserInteraction);
  @override Widget build(BuildContext context)=>ListenableBuilder(listenable:store,builder:(context,_){
    final data=store.data,r=store.selected,models=ModelStore.instance.compatible(store.data,store.selected);
    final chosen=evaluator=='heuristic'||models.containsKey(evaluator)?evaluator:models.containsKey('small')?'small':'heuristic';
    final supported=r?.copies.entries.where((e)=>Game.supports(data!.cards[e.key]!)).toList()??const <MapEntry<String,int>>[];
    final count=supported.fold<int>(0,(n,e)=>n+e.value);
    final exact=r?.complete==true&&supported.length==r?.copies.length;
    return Scaffold(appBar:AppBar(title:Text(tr('Entraînement','Training'))),
      body:SafeArea(child:SingleChildScrollView(
        padding:const EdgeInsets.fromLTRB(20,12,20,20),
        child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:480),
          child:Form(key:form,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text(r?.name??tr('Aucune rotation','No rotation'),style:Theme.of(context).textTheme.titleMedium),
            const SizedBox(height:4),
            Text(tr('$count exemplaires jouables${exact?"":" · Rotation expérimentale"}','$count playable copies${exact?"":" · Experimental rotation"}'),
              style:Theme.of(context).textTheme.bodySmall),
            const SizedBox(height:24),
            DropdownButtonFormField<AiMode>(
              key:const ValueKey('ai-method'),value:mode,isExpanded:true,decoration:field(tr('Mode de jeu','Game mode')),
              items:[
                for(final (m,label) in [
                  (AiMode.sampled,tr('IA · Information cachée','AI · Hidden information')),
                  (AiMode.hidden,'IA · ISMCTS'),
                  (AiMode.minimax,tr('IA · Information complète','AI · Perfect information')),
                  (AiMode.random,tr('IA · Aléatoire','AI · Random')),
                  (AiMode.local,tr('Deux joueurs','Two players')),
                ])DropdownMenuItem(value:m,child:Text(label,overflow:TextOverflow.ellipsis)),
              ],onChanged:(v)=>setState((){mode=v!;if(mode==AiMode.hidden&&depth.text=='1')depth.text='2';})),
            if(usesSearch)...[
              const SizedBox(height:16),
              DropdownButtonFormField<String>(
                key:const ValueKey('ai-network'),value:chosen,isExpanded:true,decoration:field(tr('Évaluation','Evaluation')),
                items:[
                  DropdownMenuItem(value:'heuristic',child:Text(tr('H · Heuristique','H · Heuristic'))),
                  for(final id in ModelStore.labels.keys)if(models.containsKey(id))
                    DropdownMenuItem(value:id,child:Text(ModelStore.label(id))),
                ],onChanged:(v)=>setState(()=>evaluator=v!)),
              if(chosen!='heuristic')Padding(padding:const EdgeInsets.only(top:6),child:Text('[${models[chosen]!.arch.join(", ")}]',style:Theme.of(context).textTheme.bodySmall)),
              if(models.isEmpty)Padding(padding:const EdgeInsets.only(top:6),
                child:Text(tr('Aucun réseau compatible.','No compatible network.'),style:Theme.of(context).textTheme.bodySmall)),
              const SizedBox(height:16),
              Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Expanded(child:number(depth,'ai-depth',mode==AiMode.hidden?tr('Horizon max.','Max horizon'):tr('Profondeur max.','Max depth'),mode==AiMode.hidden?2:1,25)),
                const SizedBox(width:12),
                Expanded(child:number(seconds,'ai-time',tr('Temps max.','Max time'),1,60,unit:'s')),
              ]),
              SwitchListTile(key:const ValueKey('quiescence-toggle'),contentPadding:EdgeInsets.zero,title:Text(tr('Quiescence','Quiescence')),value:quiescence,onChanged:(v)=>setState(()=>quiescence=v)),
            ],
            if(mode!=AiMode.local)...[
              const SizedBox(height:12),
              SwitchListTile(key:const ValueKey('analysis-toggle'),contentPadding:EdgeInsets.zero,
                title:Text(tr('Mode analyse','Analysis mode')),
                subtitle:Text(tr('Indications de l’IA pendant la partie','AI hints during the game')),
                value:coaching,onChanged:(v)=>setState(()=>coaching=v)),
            ],
            const SizedBox(height:16),
            FilledButton(key:const ValueKey('start-training'),style:FilledButton.styleFrom(minimumSize:const Size.fromHeight(50)),
              onPressed:data==null||r==null||count<20?null:(){
                if(usesSearch&&!form.currentState!.validate())return;
                FocusScope.of(context).unfocus();
                try{
                  final game=Game.start(data,r,trainingSubset:!exact);
                  final selectedMode=mode,selectedDepth=usesSearch?int.parse(depth.text):1;
                  final budget=usesSearch?int.parse(seconds.text)*1000:1000;
                  final model=usesSearch?models[chosen]:null;
                  final modelId=usesSearch?chosen:'heuristic';
                  final analysisEnabled=coaching&&selectedMode!=AiMode.local;
                  Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>GamePage(game:game,mode:selectedMode,
                    depth:selectedDepth,model:model,modelId:modelId,budgetMs:budget,coaching:analysisEnabled,quiescence:usesSearch&&quiescence)));
                }catch(e){ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}
              },child:Text(tr('Jouer','Play'))),
          ])),
        )),
      )));
  });
}
