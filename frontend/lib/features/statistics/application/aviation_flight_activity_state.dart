import '../domain/aviation_flight_activity.dart';

enum AviationFlightActivityPhase { initial, loading, ready, failure }

class AviationFlightActivityState {
  const AviationFlightActivityState({
    this.phase = AviationFlightActivityPhase.initial,
    this.activity,
    this.errorMessage,
  });

  final AviationFlightActivityPhase phase;
  final AviationFlightActivity? activity;
  final String? errorMessage;

  bool get isLoading => phase == AviationFlightActivityPhase.loading;

  bool get hasData =>
      phase == AviationFlightActivityPhase.ready && activity != null;

  bool get hasError => phase == AviationFlightActivityPhase.failure;
}
