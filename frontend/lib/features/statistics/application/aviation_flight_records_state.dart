import '../domain/aviation_flight_records.dart';

enum AviationFlightRecordsPhase { initial, loading, ready, failure }

class AviationFlightRecordsState {
  const AviationFlightRecordsState({
    this.phase = AviationFlightRecordsPhase.initial,
    this.records,
    this.errorMessage,
  });

  final AviationFlightRecordsPhase phase;

  final AviationFlightRecords? records;

  final String? errorMessage;

  bool get isLoading => phase == AviationFlightRecordsPhase.loading;

  bool get hasData =>
      phase == AviationFlightRecordsPhase.ready && records != null;

  bool get hasError => phase == AviationFlightRecordsPhase.failure;
}
