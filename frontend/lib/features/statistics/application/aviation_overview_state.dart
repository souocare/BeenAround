import '../domain/aviation_overview.dart';

enum AviationOverviewPhase { initial, loading, ready, failure }

class AviationOverviewState {
  const AviationOverviewState({
    this.phase = AviationOverviewPhase.initial,
    this.overview,
    this.errorMessage,
  });

  final AviationOverviewPhase phase;
  final AviationOverview? overview;
  final String? errorMessage;

  bool get isLoading => phase == AviationOverviewPhase.loading;

  bool get hasData => phase == AviationOverviewPhase.ready && overview != null;

  bool get hasError => phase == AviationOverviewPhase.failure;
}
