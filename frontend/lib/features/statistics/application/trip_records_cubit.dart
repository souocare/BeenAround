import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../domain/statistics_repository.dart';
import 'trip_records_state.dart';

class TripRecordsCubit extends Cubit<TripRecordsState> {
  TripRecordsCubit({required StatisticsRepository repository})
    : _repository = repository,
      super(const TripRecordsState());

  final StatisticsRepository _repository;

  int _requestGeneration = 0;

  Future<void> load() async {
    if (isClosed) return;

    final generation = ++_requestGeneration;

    emit(
      TripRecordsState(phase: TripRecordsPhase.loading, records: state.records),
    );

    try {
      final records = await _repository.getTripRecords();

      if (!_isCurrent(generation)) return;

      emit(TripRecordsState(phase: TripRecordsPhase.ready, records: records));
    } on ApiException catch (error) {
      if (!_isCurrent(generation)) return;

      emit(
        TripRecordsState(
          phase: TripRecordsPhase.failure,
          records: state.records,
          errorMessage: error.message,
        ),
      );
    } catch (_) {
      if (!_isCurrent(generation)) return;

      emit(
        TripRecordsState(
          phase: TripRecordsPhase.failure,
          records: state.records,
          errorMessage: 'Unable to load Trip records.',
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
