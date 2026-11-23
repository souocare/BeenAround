import '../domain/geography_personal_details.dart';

enum GeographyPersonalDetailsPhase { initial, loading, ready, failure }

class GeographyPersonalDetailsState {
  const GeographyPersonalDetailsState({
    this.phase = GeographyPersonalDetailsPhase.initial,
    this.details,
    this.errorMessage,
  });

  final GeographyPersonalDetailsPhase phase;
  final GeographyPersonalDetails? details;
  final String? errorMessage;

  bool get isLoading => phase == GeographyPersonalDetailsPhase.loading;

  bool get hasData =>
      phase == GeographyPersonalDetailsPhase.ready && details != null;

  bool get hasError => phase == GeographyPersonalDetailsPhase.failure;
}
