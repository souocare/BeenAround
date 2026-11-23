import '../domain/aviation_rankings.dart';

enum AviationRankingsPhase { initial, loading, ready, failure }

class AviationRankingsState {
  const AviationRankingsState({
    this.phase = AviationRankingsPhase.initial,
    this.rankings,
    this.errorMessage,
  });

  final AviationRankingsPhase phase;
  final AviationRankings? rankings;
  final String? errorMessage;

  bool get isLoading => phase == AviationRankingsPhase.loading;

  bool get hasData => phase == AviationRankingsPhase.ready && rankings != null;

  bool get hasError => phase == AviationRankingsPhase.failure;
}
