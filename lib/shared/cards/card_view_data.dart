enum CardKeyword { frenzy, tough, poisonous, sneaky, hunter, swift }
enum CardDensity {
  compact(84), normal(108), comfort(138);
  const CardDensity(this.width);
  final double width;
  double get height => width * 1.53;
  String get label => switch (this) {
    compact => 'Compact', normal => 'Normal', comfort => 'Confort',
  };
}
/// Presentation only; not a card definition or a game state.
class CardViewData {
  final String id, name, effect;
  final int basePower, power, octonite;
  final Set<CardKeyword> keywords, suppressed;
  final bool toughSpent;
  const CardViewData({
    required this.id, required this.name, required this.basePower,
    int? power, this.effect = '', this.octonite = 0,
    this.keywords = const {}, this.suppressed = const {},
    this.toughSpent = false,
  }) : power = power ?? basePower;
  CardViewData copyWith({int? power, int? octonite, bool? toughSpent,
      Set<CardKeyword>? suppressed}) => CardViewData(
    id: id, name: name, basePower: basePower, effect: effect,
    keywords: keywords, power: power ?? this.power,
    octonite: octonite ?? this.octonite, toughSpent: toughSpent ?? this.toughSpent,
    suppressed: suppressed ?? this.suppressed,
  );
}
