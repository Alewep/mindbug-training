import 'package:flutter/material.dart';
import 'shared/theme/app_theme.dart';
import 'features/home/home_page.dart';
import 'features/catalog/catalog_page.dart';
import 'features/rotations/rotations_page.dart';

void main() => runApp(const MindbugTrainingApp());
class MindbugTrainingApp extends StatelessWidget {
  const MindbugTrainingApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Mindbug Training',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark,
    home: const AppShell(),
  );
}
class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}
class _AppShellState extends State<AppShell> {
  int tab = 0;
  static const pages = [HomePage(), CatalogPage(), RotationsPage()];
  static const labels = ['Mindbug Training', 'Catalogue', 'Rotations'];
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(labels[tab]), actions: const [
      Padding(padding: EdgeInsets.all(16), child: Text('V0.1.0')),
    ]),
    body: SafeArea(child: IndexedStack(index: tab, children: pages)),
    bottomNavigationBar: NavigationBar(
      selectedIndex: tab,
      onDestinationSelected: (index) => setState(() => tab = index),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Accueil'),
        NavigationDestination(icon: Icon(Icons.menu_book_outlined), label: 'Catalogue'),
        NavigationDestination(icon: Icon(Icons.layers_outlined), label: 'Rotations'),
      ],
    ),
  );
}
