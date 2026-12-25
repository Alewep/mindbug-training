import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/data_store.dart';

class ReleaseInfo {
  final String tag,version,notes;
  final int code,size;
  const ReleaseInfo({required this.tag,required this.version,required this.code,required this.size,required this.notes});
  factory ReleaseInfo.fromMap(Map<String,dynamic> m)=>ReleaseInfo(tag:m['tag'] as String,
    version:m['version'] as String,code:m['code'] as int,size:m['size'] as int,notes:m['notes'] as String);
}
class UpdateService extends ChangeNotifier {
  UpdateService._(){
    channel.setMethodCallHandler((call) async {
      if(call.method=='progress'&&call.arguments is int){
        progress=(call.arguments as int).clamp(0,100).toInt();notifyListeners();
      }
    });
  }
  static final instance=UpdateService._();
  static const channel=MethodChannel('mindbug_training/updater');
  bool auto=true,wifiOnly=true,autoData=true,busy=false,loaded=false;
  int progress=0;
  String version='0.10.2',status='';
  ReleaseInfo? available;
  Future<void> load() async {
    if(loaded)return;
    try{
      final prefs=await SharedPreferences.getInstance();
      auto=prefs.getBool('update_auto')??true;
      wifiOnly=prefs.getBool('update_wifi')??true;
      autoData=prefs.getBool('update_data')??true;
      final installed=await channel.invokeMapMethod<String,dynamic>('installed');
      version=installed?['version'] as String? ?? version;
    } catch(_) {/* Offline or non-Android tests. */}
    loaded=true;notifyListeners();
  }
  Future<void> setting(String key,bool v) async {
    switch(key){
      case 'update_auto':auto=v;
      case 'update_wifi':wifiOnly=v;
      case 'update_data':autoData=v;
    }
    notifyListeners();
    try{await (await SharedPreferences.getInstance()).setBool(key,v);}
    catch(_){status='Préférence non enregistrée.';notifyListeners();}
  }
  Future<ReleaseInfo?> check({bool quiet=false}) async {
    if(busy)return available;
    busy=true;status='Recherche…';notifyListeners();
    try{
      final m=await channel.invokeMapMethod<String,dynamic>('check');
      available=m==null?null:ReleaseInfo.fromMap(m);
      status=available==null?'Aucune mise à jour publiée plus récente.':'Mise à jour disponible.';
    }on PlatformException catch(e){status=quiet?'Vérification indisponible.':e.message??'Vérification impossible.';}
    on MissingPluginException{status='Mises à jour disponibles sur Android uniquement.';}
    catch(_){status='Réponse de mise à jour invalide.';}
    finally{busy=false;notifyListeners();}
    return available;
  }
  Future<void> install() async{
    final r=available;if(r==null||busy)return;
    busy=true;progress=0;status='Téléchargement et vérification…';notifyListeners();
    try{
      final answer=await channel.invokeMethod<String>('install',{'tag':r.tag,'wifiOnly':wifiOnly});
      status=answer=='permission'?'Autorise cette source dans Android, reviens puis appuie de nouveau sur Installer.':
        'APK vérifiée. Confirme l’installation dans Android.';
    }on PlatformException catch(e){status=e.message??'Installation impossible.';}
    catch(_){status='Installation impossible.';}
    finally{busy=false;notifyListeners();}
  }
  Future<void> startup(BuildContext context) async{
    await load();
    if(autoData)unawaited(DataStore.instance.update());
    if(!auto)return;
    final r=await check(quiet:true);
    if(r==null||!context.mounted||ModalRoute.of(context)?.isCurrent!=true)return;
    final shellContext=context;
    await showDialog<void>(context:context,builder:(context)=>AlertDialog(
      title:const Text('Mise à jour disponible'),
      content:Text('Version installée : $version\nNouvelle version : ${r.version}\n\n${r.notes.isEmpty?"Une nouvelle APK est disponible.":r.notes.length>400?r.notes.substring(0,400):r.notes}'),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Plus tard')),
        FilledButton(onPressed:(){Navigator.pop(context);Navigator.of(shellContext).push(MaterialPageRoute<void>(builder:(_)=>const UpdatePage()));},child:const Text('Voir la mise à jour')),
      ]));
  }
}
class UpdatePage extends StatefulWidget {
  const UpdatePage({super.key});
  @override State<UpdatePage> createState()=>_UpdatePageState();
}
class _UpdatePageState extends State<UpdatePage>{
  final service=UpdateService.instance;
  @override void initState(){super.initState();unawaited(service.load());}
  @override Widget build(BuildContext context)=>ListenableBuilder(listenable:service,builder:(context,_){
    final r=service.available;
    return Scaffold(appBar:AppBar(title:const Text('Mises à jour')),body:SafeArea(child:ListView(
      padding:const EdgeInsets.all(16),children:[
        Text('Mindbug Training · ${service.version}',style:Theme.of(context).textTheme.titleLarge),
        SwitchListTile(title:const Text('Vérification au lancement'),value:service.auto,onChanged:(v)=>service.setting('update_auto',v)),
        SwitchListTile(title:const Text('Téléchargement APK en Wi-Fi uniquement'),value:service.wifiOnly,onChanged:(v)=>service.setting('update_wifi',v)),
        SwitchListTile(title:const Text('Catalogue et rotations automatiques'),value:service.autoData,onChanged:(v)=>service.setting('update_data',v)),
        FilledButton.tonal(onPressed:service.busy?null:()=>service.check(),child:const Text('Rechercher une mise à jour')),
        if(r!=null)Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text('Version ${r.version}',style:Theme.of(context).textTheme.titleLarge),
          Text('${(r.size/1000000).toStringAsFixed(1)} Mo'),
          if(r.notes.isNotEmpty)Text(r.notes),
          const SizedBox(height:10),
          FilledButton(onPressed:service.busy?null:service.install,child:const Text('Télécharger et installer')),
        ]))),
        if(service.busy)LinearProgressIndicator(value:service.progress>0?service.progress/100:null),
        if(service.status.isNotEmpty)Text(service.status),
        const SizedBox(height:12),
        const Text('L’installation nécessite ta confirmation Android. L’APK est vérifiée (SHA-256, numéro de version, nom du paquet et certificat identique). Les parties restent accessibles hors ligne.'),
      ])));
  });
}
