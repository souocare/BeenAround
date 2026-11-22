import '../domain/statistics_highlights.dart';

enum StatisticsHighlightsPhase { initial, loading, ready, failure }

class StatisticsHighlightsState {
  const StatisticsHighlightsState({
    this.phase = StatisticsHighlightsPhase.initial,
    this.highlights,
    this.errorMessage,
  });

  final StatisticsHighlightsPhase phase;
  final StatisticsHighlights? highlights;
  final String? errorMessage;

  bool get isLoading => phase == StatisticsHighlightsPhase.loading;

  bool get hasData =>
      phase == StatisticsHighlightsPhase.ready && highlights != null;

  bool get hasError => phase == StatisticsHighlightsPhase.failure;
}
