import '../domain/geography_rankings.dart';

enum GeographyRankingsPhase { initial, loading, ready, failure }

class GeographyRankingsState {
  const GeographyRankingsState({
    this.phase = GeographyRankingsPhase.initial,
    this.rankings,
    this.errorMessage,
  });

  final GeographyRankingsPhase phase;
  final GeographyRankings? rankings;
  final String? errorMessage;

  bool get isLoading => phase == GeographyRankingsPhase.loading;

  bool get hasData => phase == GeographyRankingsPhase.ready && rankings != null;

  bool get hasError => phase == GeographyRankingsPhase.failure;
}
