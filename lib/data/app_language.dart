/// Language is presentation-only; never used as a game or card identity.
class AppLanguage {
  static String current='fr';
  static bool get english=>current=='en';
  static String choose(String fr,String en)=>english?en:fr;
  static String keyword(String id)=>switch(id){
    'frenzy'=>choose('Furie','Frenzy'),
    'tough'=>choose('Coriace','Tough'),
    'poisonous'=>choose('Venimeux','Poisonous'),
    'sneaky'=>choose('Furtif','Sneaky'),
    'hunter'=>choose('Chasseur','Hunter'),
    'swift'=>choose('Rapide','Fast'),
    _=>id,
  };
}
String tr(String fr,String en)=>AppLanguage.choose(fr,en);
