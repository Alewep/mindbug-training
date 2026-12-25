import 'package:flutter/material.dart';
import 'shared/theme/app_theme.dart';
import 'features/home/home_page.dart';
import 'features/catalog/catalog_page.dart';
import 'features/rotations/rotations_page.dart';
import 'data/data_store.dart';
import 'features/updates/update_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DataStore.instance.initialize();
  runApp(const MindbugTrainingApp(enableStartupCheck:true));
}
class MindbugTrainingApp extends StatelessWidget {
  final bool enableStartupCheck;
  const MindbugTrainingApp({super.key,this.enableStartupCheck=false});
  @override Widget build(BuildContext context)=>MaterialApp(title:'Mindbug Training',
    debugShowCheckedModeBanner:false,theme:AppTheme.dark,home:AppShell(enableStartupCheck:enableStartupCheck));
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
  static const pages=[HomePage(),CatalogPage(),RotationsPage()];
  static const labels=['Mindbug Training','Catalogue','Rotations'];
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(labels[tab]),
    actions:[const Center(child:Text('V0.10.2')),IconButton(tooltip:'Mises à jour',icon:const Icon(Icons.system_update),onPressed:()=>Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>const UpdatePage())))]),
    body:SafeArea(child:IndexedStack(index:tab,children:pages)),
    bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(i)=>setState(()=>tab=i),
      destinations:const[
        NavigationDestination(icon:Icon(Icons.home_outlined),label:'Accueil'),
        NavigationDestination(icon:Icon(Icons.menu_book_outlined),label:'Catalogue'),
        NavigationDestination(icon:Icon(Icons.layers_outlined),label:'Rotations')]));
}
