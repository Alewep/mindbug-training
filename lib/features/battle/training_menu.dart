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
  bool quiescence=true;
  bool timeLimited=false;
  bool coaching=false;
  final depth=TextEditingController(text:'5');
  final seconds=TextEditingController(text:'2');
  GlobalKey<FormState> form=GlobalKey<FormState>();
  final store=DataStore.instance;
  bool get usesSearch=>mode!=AiMode.local&&mode!=AiMode.random;
  @override void initState(){
    super.initState();
    evaluator=ModelStore.preferred(ModelStore.instance.compatible(store.data,store.selected).keys);
    _loadPreset(evaluator);
  }
  void _loadPreset(String id){
    evaluator=id;
    depth.text=ModelStore.trainingDepth(id).toString();
    quiescence=ModelStore.trainingQ(id);
  }
  void _reset(String id){
    FocusScope.of(context).unfocus();
    setState((){
      mode=AiMode.sampled;coaching=false;timeLimited=false;seconds.text='2';
      _loadPreset(id);
      // Recreate FormFields so initial values and error states reset too.
      form=GlobalKey<FormState>();
    });
  }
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
    final chosen=evaluator=='heuristic'||models.containsKey(evaluator)?evaluator:ModelStore.preferred(models.keys);
    final ordered=ModelStore.orderedIds(models.keys);
    final rated=ModelStore.ratedRotation(data,r);
    String rating(String id,int p){
      final score=ModelStore.elo(id,p,quiescence);
      return !rated||score==null?'—':'${score.round()}${p==5&&quiescence?'*':''}';
    }
    final supported=r?.copies.entries.where((e)=>Game.supports(data!.cards[e.key]!)).toList()??const <MapEntry<String,int>>[];
    final count=supported.fold<int>(0,(n,e)=>n+e.value);
    final exact=r?.complete==true&&supported.length==r?.copies.length;
    return Scaffold(appBar:AppBar(title:Text(tr('Entraînement','Training')),actions:[
      TextButton.icon(key:const ValueKey('reset-training'),onPressed:()=>_reset(ModelStore.preferred(models.keys)),
        icon:const Icon(Icons.restart_alt),label:Text(tr('Reset','Reset'))),
    ]),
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
                  (AiMode.sampled,'MINIMAX'),
                  (AiMode.hidden,'UCT (ISMCTS)'),
                  (AiMode.minimax,'MINIMAX-FULL'),
                  (AiMode.random,tr('IA · Aléatoire','AI · Random')),
                  (AiMode.local,tr('Deux joueurs','Two players')),
                ])DropdownMenuItem(value:m,child:Text(label,overflow:TextOverflow.ellipsis)),
              ],onChanged:(v)=>setState((){mode=v!;if(mode==AiMode.hidden&&depth.text=='1')depth.text='2';})),
            if(usesSearch)...[
              const SizedBox(height:16),
              DropdownButtonFormField<String>(
                key:const ValueKey('ai-network'),value:chosen,isExpanded:true,decoration:field(tr('Modèle entraîné','Trained model')),
                items:[
                  for(final id in ordered)
                    DropdownMenuItem(value:id,child:Text(ModelStore.label(id),overflow:TextOverflow.ellipsis)),
                ],onChanged:(v)=>setState(()=>_loadPreset(v!))),
              if(chosen!='heuristic')Padding(padding:const EdgeInsets.only(top:6),child:Text('[${models[chosen]!.arch.join(", ")}]',style:Theme.of(context).textTheme.bodySmall)),
              if(rated&&mode==AiMode.sampled)...[
                const SizedBox(height:8),
                Row(key:const ValueKey('model-elo'),children:[
                  Expanded(child:Text('Elo P1${quiescence?"+Q":""} : ${rating(chosen,1)}',style:Theme.of(context).textTheme.bodyMedium)),
                  Expanded(child:Text('Elo P5${quiescence?"+Q":""} : ${rating(chosen,5)}',style:Theme.of(context).textTheme.bodyMedium)),
                ]),
                Text(tr('Minimax échantillonné · hasard = 0','Sampled minimax · random = 0'),style:Theme.of(context).textTheme.bodySmall),
                if(quiescence)Text(tr('* P5+Q indicatif (47 recherches plafonnées).','* P5+Q descriptive (47 capped searches).'),
                  style:Theme.of(context).textTheme.bodySmall),
              ],
              if(models.isEmpty)Padding(padding:const EdgeInsets.only(top:6),
                child:Text(tr('Aucun réseau compatible.','No compatible network.'),style:Theme.of(context).textTheme.bodySmall)),
              const SizedBox(height:16),
              number(depth,'ai-depth',tr('Profondeur','Depth'),mode==AiMode.hidden?2:1,25),
              ValueListenableBuilder<TextEditingValue>(valueListenable:depth,builder:(context,value,_)=>Text('Agent : ${ModelStore.agentLabel(mode,chosen,int.tryParse(value.text)??0)}',key:const ValueKey('agent-name'),style:Theme.of(context).textTheme.titleSmall)),
              SwitchListTile(key:const ValueKey('time-limit-toggle'),contentPadding:EdgeInsets.zero,
                title:Text(tr('Limite de temps','Time limit')),value:timeLimited,onChanged:(v)=>setState(()=>timeLimited=v)),
              if(timeLimited)number(seconds,'ai-time',tr('Temps max.','Max time'),1,60,unit:'s'),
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
                  final budget=usesSearch&&timeLimited?int.parse(seconds.text)*1000:null;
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
