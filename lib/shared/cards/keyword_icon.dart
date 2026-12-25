import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'card_view_data.dart';

class KeywordIcon extends StatelessWidget {
  final CardKeyword keyword;
  final bool spent, suppressed;
  final double size;
  const KeywordIcon({super.key, required this.keyword, this.spent = false,
    this.suppressed = false, this.size = 20});
  static String label(CardKeyword keyword) => switch (keyword) {
    CardKeyword.frenzy => 'Furie', CardKeyword.tough => 'Coriace',
    CardKeyword.poisonous => 'Venimeux', CardKeyword.sneaky => 'Furtif',
    CardKeyword.hunter => 'Chasseur', CardKeyword.swift => 'Rapide',
  };
  @override
  Widget build(BuildContext context) {
    final (glyph, color) = switch (keyword) {
      CardKeyword.frenzy => (LucideIcons.swords, const Color(0xFFE1AE70)),
      CardKeyword.tough => (spent ? LucideIcons.shieldOff : LucideIcons.shield, const Color(0xFF91B7E5)),
      CardKeyword.poisonous => (LucideIcons.skull, const Color(0xFFA8CD83)),
      CardKeyword.sneaky => (LucideIcons.eyeOff, const Color(0xFFC6A9EC)),
      CardKeyword.hunter => (LucideIcons.crosshair, const Color(0xFFDF9090)),
      CardKeyword.swift => (LucideIcons.zap, const Color(0xFFEDD17C)),
    };
    final description = '${label(keyword)}${spent ? ' consommé' : ''}${suppressed ? ' neutralisé' : ''}';
    return Semantics(label: description, child: SizedBox.square(
      dimension: size, child: Stack(alignment: Alignment.center, children: [
        Icon(glyph, color: suppressed ? Colors.grey : color, size: size),
        if (suppressed) Transform.rotate(angle: -0.78,
          child: Container(width: size, height: 2, color: Colors.grey)),
      ]),
    ));
  }
}
