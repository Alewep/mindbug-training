part of '../search.dart';

double evaluate(Game g,int p){
  if(g.winner>=0)return g.winner==2?0:g.winner==p?100000:-100000;
  double value(int i){
    final s=g.sides[i];
    double v=s.hp*12.0+s.bugs*6.0+s.hand.length*1.7+s.deck.length*.65;
    for(final c in s.board){
      v+=3+g.power(c,i)*.65+c.tokens*.65;
      if(g.has(c,i,CardKeyword.frenzy))v+=3;
      if(g.has(c,i,CardKeyword.poisonous))v+=2.5;
      if(g.has(c,i,CardKeyword.sneaky))v+=2.8;
      if(g.has(c,i,CardKeyword.hunter))v+=1.1;
      if(g.has(c,i,CardKeyword.tough)&&!c.spent)v+=2.6;
    }
    return v;
  }
  return value(p)-value(1-p);
}
typedef PositionScore=double Function(Game,int);
double heuristicScore(Game g,int p){
  if(g.winner>=0)return g.winner==2?0:g.winner==p?1:-1;
  return (evaluate(g,p)/65).clamp(-.99,.99).toDouble();
}
