import '../../data/app_language.dart';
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
  String version='0.11.3',status='';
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
    catch(_){status=tr('Préférence non enregistrée.','Preference not saved.');notifyListeners();}
  }
  Future<ReleaseInfo?> check({bool quiet=false}) async {
    if(busy)return available;
    busy=true;status=tr('Recherche…','Checking…');notifyListeners();
    try{
      final m=await channel.invokeMapMethod<String,dynamic>('check');
      available=m==null?null:ReleaseInfo.fromMap(m);
      status=available==null?tr('Aucune mise à jour publiée plus récente.','No newer release.'):tr('Mise à jour disponible.','Update available.');
    }on PlatformException catch(e){status=quiet?tr('Vérification indisponible.','Check unavailable.'):e.message??tr('Vérification impossible.','Could not check.');}
    on MissingPluginException{status=tr('Mises à jour disponibles sur Android uniquement.','Updates are only available on Android.');}
    catch(_){status=tr('Réponse de mise à jour invalide.','Invalid update response.');}
    finally{busy=false;notifyListeners();}
    return available;
  }
  Future<void> install() async{
    final r=available;if(r==null||busy)return;
    busy=true;progress=0;status=tr('Téléchargement et vérification…','Downloading and verifying…');notifyListeners();
    try{
      final answer=await channel.invokeMethod<String>('install',{'tag':r.tag,'wifiOnly':wifiOnly});
      status=answer=='permission'?tr('Autorise cette source dans Android, reviens puis appuie de nouveau sur Installer.','Allow this source in Android, return and tap Install again.'):
        tr('APK vérifiée. Confirme l’installation dans Android.','APK verified. Confirm installation in Android.');
    }on PlatformException catch(e){status=e.message??tr('Installation impossible.','Installation failed.');}
    catch(_){status=tr('Installation impossible.','Installation failed.');}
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
      title:Text(tr('Mise à jour disponible','Update available')),
      content:Text(tr('Version installée : $version\nNouvelle version : ${r.version}','Installed version: $version\nNew version: ${r.version}')+'\n\n'+(r.notes.isEmpty?tr('Une nouvelle APK est disponible.','A new APK is available.'):r.notes.length>400?r.notes.substring(0,400):r.notes)),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(context),child:Text(tr('Plus tard','Later'))),
        FilledButton(onPressed:(){Navigator.pop(context);Navigator.of(shellContext).push(MaterialPageRoute<void>(builder:(_)=>const UpdatePage()));},child:Text(tr('Voir la mise à jour','View update'))),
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
    return Scaffold(appBar:AppBar(title:Text(tr('Mises à jour','Updates'))),body:SafeArea(child:ListView(
      padding:const EdgeInsets.all(16),children:[
        Text('Mindbug Training · ${service.version}',style:Theme.of(context).textTheme.titleLarge),
        SwitchListTile(title:Text(tr('Vérification au lancement','Check at startup')),value:service.auto,onChanged:(v)=>service.setting('update_auto',v)),
        SwitchListTile(title:Text(tr('Téléchargement APK en Wi-Fi uniquement','Download APK on Wi-Fi only')),value:service.wifiOnly,onChanged:(v)=>service.setting('update_wifi',v)),
        SwitchListTile(title:Text(tr('Catalogue et rotations automatiques','Automatic catalog and rotations')),value:service.autoData,onChanged:(v)=>service.setting('update_data',v)),
        FilledButton.tonal(onPressed:service.busy?null:()=>service.check(),child:Text(tr('Rechercher une mise à jour','Check for an update'))),
        if(r!=null)Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text('Version ${r.version}',style:Theme.of(context).textTheme.titleLarge),
          Text('${(r.size/1000000).toStringAsFixed(1)} ${tr('Mo','MB')}'),
          if(r.notes.isNotEmpty)Text(r.notes),
          const SizedBox(height:10),
          FilledButton(onPressed:service.busy?null:service.install,child:Text(tr('Télécharger et installer','Download and install'))),
        ]))),
        if(service.busy)LinearProgressIndicator(value:service.progress>0?service.progress/100:null),
        if(service.status.isNotEmpty)Text(service.status),
        const SizedBox(height:12),
        Text(tr('L’installation nécessite ta confirmation Android. L’APK est vérifiée (SHA-256, numéro de version, nom du paquet et certificat identique). Les parties restent accessibles hors ligne.','Android confirmation is required. The APK is verified (SHA-256, version code, package name and matching certificate). Games remain available offline.')),
      ])));
  });
}
