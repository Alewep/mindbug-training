part of '../search.dart';

enum AiMode { local, minimax, hidden, sampled, random }
class SearchRequest {
  final Game? full;
  final GameObservation? observation;
  final int player, depth, seed;
  final int? millis;
  final NeuralModel? model;
  final bool sampled,quiescence;
  SearchRequest.full(this.full,{required this.player,required this.depth,required this.millis,this.seed=0,this.model,this.quiescence=true}):observation=null,sampled=false;
  SearchRequest.hidden(this.observation,{required this.player,required this.depth,required this.millis,this.seed=0,this.model,this.sampled=false,this.quiescence=true}):full=null;
}
class SearchResult {
  final Move move;
  final double score;
  final int nodes,depth,quiescenceNodes;
  final String method;
  const SearchResult(this.move,this.score,this.nodes,this.depth,this.method,{this.quiescenceNodes=0});
}

class _Timeout implements Exception{}
class _Entry{
  final int depth,flag;
  final double score;
  final Move? best;
  const _Entry(this.depth,this.score,this.flag,this.best);
}
