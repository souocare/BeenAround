import '../domain/geography_milestones.dart';

enum GeographyMilestonesPhase { initial, loading, ready, failure }

class GeographyMilestonesState {
  const GeographyMilestonesState({
    this.phase = GeographyMilestonesPhase.initial,
    this.milestones,
    this.errorMessage,
  });

  final GeographyMilestonesPhase phase;
  final GeographyMilestones? milestones;
  final String? errorMessage;

  bool get isLoading => phase == GeographyMilestonesPhase.loading;

  bool get hasData =>
      phase == GeographyMilestonesPhase.ready && milestones != null;

  bool get hasError => phase == GeographyMilestonesPhase.failure;
}
