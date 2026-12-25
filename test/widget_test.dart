import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:mindbug_training/main.dart';
import 'package:mindbug_training/shared/cards/card_view_data.dart';
import 'package:mindbug_training/shared/cards/creature_card.dart';
import 'package:mindbug_training/shared/cards/octonite_counter.dart';
import 'package:mindbug_training/features/battle/battle_demo_page.dart';

void main() {
  testWidgets('Accueil et navigation', (tester) async {
    await tester.pumpWidget(const MindbugTrainingApp());
    expect(find.text('Mindbug Training'), findsOneWidget);
    expect(find.text('Composition à confirmer'), findsOneWidget);
    await tester.tap(find.text('Jouer'));
    await tester.pumpAndSettle();
    expect(find.text('Entraînement'), findsOneWidget);
    await tester.ensureVisible(find.text('Démo graphique'));
    await tester.tap(find.text('Démo graphique'));
    await tester.pumpAndSettle();
    expect(find.text('Démo du plateau'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Mindbug Training'), findsOneWidget);
  });
  testWidgets('Catalogue et rotations distincts', (tester) async {
    await tester.pumpWidget(const MindbugTrainingApp());
    await tester.tap(find.text('Catalogue'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Catalogue global'), findsOneWidget);
    await tester.tap(find.text('Rotations'));
    await tester.pumpAndSettle();
    expect(find.text('Rotations proposées'), findsOneWidget);
  });
  testWidgets('Dimensions fixes et pictogrammes sans décalage', (tester) async {
    const card = CardViewData(id: 'x', name: 'Chou-fleur bionique', basePower: 1,
      keywords: {CardKeyword.frenzy, CardKeyword.tough}, effect: 'Attaque : +8.');
    Future<void> render(CardViewData c, bool selected) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
        child: CreatureCard(card: c, selected: selected)))));
    }
    await render(card, false);
    final size = tester.getSize(find.byType(CreatureCard));
    final sword = tester.getCenter(find.byIcon(LucideIcons.swords));
    final shield = tester.getCenter(find.byIcon(LucideIcons.shield));
    final octonite = tester.getCenter(find.byType(OctoniteCounter));
    await render(card.copyWith(toughSpent: true, octonite: 2, power: 9), true);
    expect(tester.getSize(find.byType(CreatureCard)), size);
    expect(tester.getCenter(find.byIcon(LucideIcons.swords)), sword);
    expect(tester.getCenter(find.byIcon(LucideIcons.shieldOff)), shield);
    expect(tester.getCenter(find.byType(OctoniteCounter)), octonite);
    expect(find.byIcon(LucideIcons.hexagon), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Plateau étroit et agrandissement', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: BattleDemoPage()));
    await tester.tap(find.text('Compact'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vannihile'));
    await tester.pumpAndSettle();
    expect(find.text('Vannihile'), findsNWidgets(2));
    await tester.longPress(find.byKey(const ValueKey('e1')));
    await tester.pumpAndSettle();
    expect(find.text('Fermer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
