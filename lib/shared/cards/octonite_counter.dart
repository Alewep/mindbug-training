import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
class OctoniteCounter extends StatelessWidget {
  final int count;
  final double size;
  const OctoniteCounter({super.key, required this.count, this.size = 24});
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: count <= 0 ? null : Semantics(
      label: '$count octonites',
      child: Stack(alignment: Alignment.center, children: [
        Icon(LucideIcons.hexagon, color: const Color(0xFFEFB95E), size: size),
        SizedBox(width: size * .57, height: size * .57,
          child: FittedBox(child: Text('$count', style: const TextStyle(
            color: Color(0xFFEFB95E), fontWeight: FontWeight.w800)))),
      ]),
    ),
  );
}
