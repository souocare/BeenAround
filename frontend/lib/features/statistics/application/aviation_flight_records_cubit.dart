import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../domain/statistics_repository.dart';
import 'aviation_flight_records_state.dart';

class AviationFlightRecordsCubit extends Cubit<AviationFlightRecordsState> {
  AviationFlightRecordsCubit({required StatisticsRepository repository})
    : _repository = repository,
      super(const AviationFlightRecordsState());

  final StatisticsRepository _repository;

  int _requestGeneration = 0;

  Future<void> load() async {
    if (isClosed) return;

    final generation = ++_requestGeneration;

    emit(
      AviationFlightRecordsState(
        phase: AviationFlightRecordsPhase.loading,
        records: state.records,
      ),
    );

    try {
      final records = await _repository.getAviationFlightRecords();

      if (!_isCurrent(generation)) return;

      emit(
        AviationFlightRecordsState(
          phase: AviationFlightRecordsPhase.ready,
          records: records,
        ),
      );
    } on ApiException catch (error) {
      if (!_isCurrent(generation)) return;

      emit(
        AviationFlightRecordsState(
          phase: AviationFlightRecordsPhase.failure,
          records: state.records,
          errorMessage: error.message,
        ),
      );
    } catch (_) {
      if (!_isCurrent(generation)) return;

      emit(
        AviationFlightRecordsState(
          phase: AviationFlightRecordsPhase.failure,
          records: state.records,
          errorMessage: 'Unable to load flight records.',
        ),
      );
    }
  }

  Future<void> refresh() => load();

  bool _isCurrent(int generation) {
    return !isClosed && generation == _requestGeneration;
  }

  @override
  Future<void> close() {
    ++_requestGeneration;

    return super.close();
  }
}
