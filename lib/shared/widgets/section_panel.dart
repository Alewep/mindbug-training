import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
class SectionPanel extends StatelessWidget {
  final Widget child;
  const SectionPanel({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFF505A5C))),
    child: child,
  );
}
