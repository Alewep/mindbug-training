import 'package:flutter/material.dart';
import '../../data/data_store.dart';
import '../../data/game_data.dart';
import '../../engine/game_engine.dart';
import '../../shared/cards/creature_card.dart';
import '../../shared/cards/card_view_data.dart';
class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key});
  @override State<CatalogPage> createState()=>_CatalogPageState();
}
class _CatalogPageState extends State<CatalogPage>{
  String query=''; CardKeyword? keyword;
  final store=DataStore.instance;
  @override Widget build(BuildContext context)=>ListenableBuilder(listenable:store,builder:(context,_){
    final all=store.data?.cards.values??const <CardDefinition>[];
    final cards=all.where((c)=>(c.name.toLowerCase().contains(query.toLowerCase()))&&
      (keyword==null||c.keywords.contains(keyword))).toList()..sort((a,b)=>a.name.compareTo(b.name));
    return Column(children:[
      Padding(padding:const EdgeInsets.all(12),child:Column(children:[
        Text('Catalogue global · ${all.length} cartes connues'),
        TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Rechercher une carte'),
          onChanged:(v)=>setState(()=>query=v)),
        DropdownButton<CardKeyword?>(value:keyword,isExpanded:true,
          items:[const DropdownMenuItem(value:null,child:Text('Toutes les capacités')),
          for(final k in CardKeyword.values) DropdownMenuItem(value:k,child:Text(k.name))],
          onChanged:(v)=>setState(()=>keyword=v)),
      ])),
      if(store.busy)const LinearProgressIndicator(),
      Expanded(child:ListView.builder(itemCount:cards.length,itemBuilder:(context,i){
        final c=cards[i];
        return ListTile(leading:CircleAvatar(child:Text('${c.power}')),title:Text(c.name),
          subtitle:Text(Game.supports(c)?'Implémentée · expérimentale':'Connue · non jouable'),
          trailing:const Icon(Icons.chevron_right),
          onTap:()=>showModalBottomSheet<void>(context:context,isScrollControlled:true,builder:(context)=>
            SafeArea(child:SingleChildScrollView(padding:const EdgeInsets.all(20),child:Column(
              mainAxisSize:MainAxisSize.min,children:[
                CreatureCard(card:c.view(),density:CardDensity.comfort),const SizedBox(height:12),
                Text(c.name,style:Theme.of(context).textTheme.titleLarge),
                Text(c.effect.isEmpty?'Aucun effet textuel':c.effect),
                Text('Extension : ${c.extension??"à confirmer"} · Révision ${c.revision}'),
                const Text('Données issues des captures, à vérifier.'),
              ])))));
      })),
    ]);
  });
}
