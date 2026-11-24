import '../domain/trip_insights.dart';

enum TripInsightsPhase { initial, loading, ready, failure }

class TripInsightsState {
  const TripInsightsState({
    this.phase = TripInsightsPhase.initial,
    this.insights,
    this.errorMessage,
  });

  final TripInsightsPhase phase;

  final TripInsights? insights;

  final String? errorMessage;

  bool get isLoading => phase == TripInsightsPhase.loading;

  bool get hasData => phase == TripInsightsPhase.ready && insights != null;

  bool get hasError => phase == TripInsightsPhase.failure;
}
