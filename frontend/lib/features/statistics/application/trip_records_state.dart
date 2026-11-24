import '../domain/trip_records.dart';

enum TripRecordsPhase { initial, loading, ready, failure }

class TripRecordsState {
  const TripRecordsState({
    this.phase = TripRecordsPhase.initial,
    this.records,
    this.errorMessage,
  });

  final TripRecordsPhase phase;

  final TripRecords? records;

  final String? errorMessage;

  bool get isLoading => phase == TripRecordsPhase.loading;

  bool get hasData => phase == TripRecordsPhase.ready && records != null;

  bool get hasError => phase == TripRecordsPhase.failure;
}
