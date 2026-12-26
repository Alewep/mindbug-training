import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'card_view_data.dart';
import 'keyword_icon.dart';
import 'octonite_counter.dart';

class CreatureCard extends StatelessWidget {
  final CardViewData card;
  final CardDensity density;
  final bool selected, target;
  final double? width, height;
  final VoidCallback? onTap, onLongPress;
  const CreatureCard({super.key, required this.card, this.density = CardDensity.normal,
    this.width, this.height, this.selected = false, this.target = false, this.onTap, this.onLongPress});
  @override
  Widget build(BuildContext context) {
    final w = width ?? density.width;
    final scale = w / 108;
    final battle = height != null;
    final powerColor = card.power > card.basePower ? AppTheme.accent :
        card.power < card.basePower ? const Color(0xFFEF9191) : AppTheme.text;
    return SizedBox(width: w, height: height ?? w * 1.53,
      child: Semantics(button: onTap != null, selected: selected,
        child: Material(
          color: selected ? const Color(0xFF2C3828) : AppTheme.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9),
            side: BorderSide(color: selected || target ? AppTheme.accent : const Color(0xFF657173),
              width: selected ? 2.5 : target ? 1.5 : 1)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, onLongPress: onLongPress,
            child: Padding(padding: EdgeInsets.all((battle ? 4 : 6) * scale), child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(height: 27 * scale, child: Row(children: [
                  Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic, children: [
                      Text('${card.power}', style: TextStyle(fontSize: (battle ? 27 : 24) * scale,
                        height: 1, fontWeight: FontWeight.w800, color: powerColor)),
                      if (card.power != card.basePower) Padding(
                        padding: const EdgeInsets.only(left: 2),
                        child: Text('(${card.basePower})', style: TextStyle(fontSize: 10 * scale,
                          color: AppTheme.muted))),
                    ]))),
                  OctoniteCounter(count: card.octonite, size: 25 * scale),
                ])),
                SizedBox(height: (battle ? 37 : 33) * scale, child: Center(
                  child: Text(card.name, maxLines: battle ? 3 : 2, overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center, style: TextStyle(fontSize: (battle ? 14 : 12) * scale,
                      fontWeight: FontWeight.w700, height: 1.12)))),
                SizedBox(height: 25 * scale, child: Center(
                  child: FittedBox(fit: BoxFit.scaleDown, child: Row(
                    mainAxisSize: MainAxisSize.min, children: [
                    for (final keyword in CardKeyword.values)
                      if (card.keywords.contains(keyword)) Padding(
                        padding: EdgeInsets.symmetric(horizontal: 2 * scale),
                        child: KeywordIcon(keyword: keyword, size: (battle ? 23 : 21) * scale,
                          spent: keyword == CardKeyword.tough && card.toughSpent,
                          suppressed: card.suppressed.contains(keyword))),
                  ])))),
                const Divider(height: 1, thickness: 1, color: Color(0xFF505A5C)),
                SizedBox(height: 4 * scale),
                Expanded(child: Text(card.effect, textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis, maxLines: battle ? null : 4,
                  style: TextStyle(fontSize: (battle ? 13 : 10.5) * scale, height: 1.16))),
              ],
            )),
          ),
        ),
      ),
    );
  }
}
