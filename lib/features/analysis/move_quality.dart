import '../../ai/search.dart';
import '../../engine/game_engine.dart';

enum MoveQuality { brilliant, best, good, mistake, blunder }

/// All thresholds are in estimated win-percentage points (or heuristic index
/// points). The brilliant label is deliberately conservative, not a proof of
/// a forced tactic. It requires a deeper discovery missed at depth one.
MoveQuality? classifyMove(PositionAnalysis? analysis,Move chosen){
  if(analysis==null||analysis.actions.length<2)return null;
  final played=analysis.forMove(chosen);
  if(played==null)return null;
  final loss=analysis.best.percent-played.percent;
  if(loss>=20)return MoveQuality.blunder;
  if(loss>=5)return MoveQuality.mistake;
  if(loss>0.5)return MoveQuality.good;
  final alternatives=analysis.actions.where((a)=>a.move!=chosen).toList();
  final shallow=played.shallowPercent;
  if(analysis.neural&&analysis.depth>=3&&analysis.worlds>=4&&shallow!=null&&
      alternatives.every((a)=>a.shallowPercent!=null)&&
      analysis.baselinePercent<=85&&played.percent-analysis.baselinePercent>=8&&
      alternatives.every((a)=>played.percent-a.percent>=10)&&
      alternatives.any((a)=>a.shallowPercent!-shallow>=5)){
    return MoveQuality.brilliant;
  }
  return MoveQuality.best;
}
