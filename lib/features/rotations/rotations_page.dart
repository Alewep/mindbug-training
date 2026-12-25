import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../data/data_store.dart';
import '../../data/game_data.dart';
class RotationsPage extends StatefulWidget {
  const RotationsPage({super.key});
  @override State<RotationsPage> createState()=>_RotationsPageState();
}
class _RotationsPageState extends State<RotationsPage>{
  final store=DataStore.instance;
  Future<void> _import() async {
    final controller=TextEditingController();
    final raw=await showDialog<String>(context:context,builder:(context)=>AlertDialog(
      title:const Text('Importer un snapshot JSON'),
      content:TextField(controller:controller,maxLines:8,decoration:const InputDecoration(hintText:'Coller le JSON')),
      actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Annuler')),
        FilledButton(onPressed:()=>Navigator.pop(context,controller.text),child:const Text('Importer'))]));
    controller.dispose();
    if(raw!=null)await store.importSnapshot(raw);
  }
  @override Widget build(BuildContext context)=>ListenableBuilder(listenable:store,builder:(context,_){
    final data=store.data;
    return ListView(padding:const EdgeInsets.all(12),children:[
      const Text('Rotations proposées',style:TextStyle(fontSize:20,fontWeight:FontWeight.w700)),
      Text('Données révision ${data?.revision??0}'),
      for(final r in data?.rotations.values??const <RotationDefinition>[]) Card(child:ListTile(
        leading:Icon(store.selectedId==r.id?Icons.radio_button_checked:Icons.radio_button_unchecked),
        title:Text(r.name),subtitle:Text('${r.copies.length} cartes distinctes · ${r.total} exemplaires\n${r.complete?"Complète":"Composition non confirmée"}'),
        onTap:()=>store.select(r.id),
        trailing:IconButton(tooltip:'Composition',icon:const Icon(Icons.list),onPressed:()=>
          showModalBottomSheet<void>(context:context,builder:(context)=>SafeArea(child:ListView(
            children:[for(final e in r.copies.entries)ListTile(title:Text(data!.cards[e.key]!.name),trailing:Text('×${e.value}'))])))),
      )),
      const SizedBox(height:12),
      FilledButton.icon(onPressed:store.busy?null:store.update,icon:const Icon(Icons.refresh),label:const Text('Rechercher les mises à jour')),
      OutlinedButton(onPressed:store.busy?null:_import,child:const Text('Importer des données JSON')),
      OutlinedButton(onPressed:data==null?null:()async{await Clipboard.setData(ClipboardData(text:data.raw));
        if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('JSON copié')));},child:const Text('Exporter les données JSON')),
      if(store.busy)const LinearProgressIndicator(),
      if(store.error!=null)Text(store.error!),
      const Text('Les rotations ne définissent pas les effets des cartes. Les données restent disponibles hors ligne.'),
    ]);
  });
}
