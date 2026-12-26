import 'ai/model_store.dart';
import 'data/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'shared/theme/app_theme.dart';
import 'features/home/home_page.dart';
import 'features/catalog/catalog_page.dart';
import 'features/rotations/rotations_page.dart';
import 'data/data_store.dart';
import 'features/updates/update_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DataStore.instance.initialize();
  await ModelStore.instance.initialize();
  runApp(const MindbugTrainingApp(enableStartupCheck:true));
}
class MindbugTrainingApp extends StatelessWidget {
  final bool enableStartupCheck;
  const MindbugTrainingApp({super.key,this.enableStartupCheck=false});
  @override Widget build(BuildContext context)=>ListenableBuilder(listenable:DataStore.instance,builder:(context,_)=>MaterialApp(title:'Mindbug Training',
    locale:Locale(DataStore.instance.language),supportedLocales:const [Locale('fr'),Locale('en')],
    localizationsDelegates:GlobalMaterialLocalizations.delegates,
    debugShowCheckedModeBanner:false,theme:AppTheme.dark,home:AppShell(enableStartupCheck:enableStartupCheck)));
}
class AppShell extends StatefulWidget {
  final bool enableStartupCheck;
  const AppShell({super.key,this.enableStartupCheck=false});
  @override State<AppShell> createState()=>_AppShellState();
}
class _AppShellState extends State<AppShell>{
  int tab=0;
  @override void initState(){
    super.initState();
    if(widget.enableStartupCheck) WidgetsBinding.instance.addPostFrameCallback((_) async {
      await UpdateService.instance.startup(context);
    });
  }
  List<Widget> get pages=>[HomePage(key:ValueKey('home-${AppLanguage.current}')),CatalogPage(key:ValueKey('catalog-${AppLanguage.current}')),RotationsPage(key:ValueKey('rotations-${AppLanguage.current}'))];
  List<String> get labels=>['Mindbug Training',tr('Catalogue','Catalog'),tr('Rotations','Rotations')];
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(labels[tab]),
    actions:[const Center(child:Text('V0.11.2')),PopupMenuButton<String>(tooltip:tr('Langue','Language'),icon:const Icon(Icons.language),initialValue:DataStore.instance.language,onSelected:(v)=>DataStore.instance.setLanguage(v),itemBuilder:(_)=>const [PopupMenuItem(value:'fr',child:Text('Français')),PopupMenuItem(value:'en',child:Text('English'))]),IconButton(tooltip:tr('Mises à jour','Updates'),icon:const Icon(Icons.system_update),onPressed:()=>Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>const UpdatePage())))]),
    body:SafeArea(child:IndexedStack(index:tab,children:pages)),
    bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(i)=>setState(()=>tab=i),
      destinations:[
        NavigationDestination(icon:const Icon(Icons.home_outlined),label:tr('Accueil','Home')),
        NavigationDestination(icon:const Icon(Icons.menu_book_outlined),label:tr('Catalogue','Catalog')),
        NavigationDestination(icon:const Icon(Icons.layers_outlined),label:tr('Rotations','Rotations'))]));
}
