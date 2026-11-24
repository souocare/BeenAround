import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../domain/statistics_repository.dart';
import 'aviation_flight_activity_state.dart';

class AviationFlightActivityCubit extends Cubit<AviationFlightActivityState> {
  AviationFlightActivityCubit({required StatisticsRepository repository})
    : _repository = repository,
      super(const AviationFlightActivityState());

  final StatisticsRepository _repository;

  int _requestGeneration = 0;

  Future<void> load() async {
    if (isClosed) return;

    final generation = ++_requestGeneration;

    emit(
      AviationFlightActivityState(
        phase: AviationFlightActivityPhase.loading,
        activity: state.activity,
      ),
    );

    try {
      final activity = await _repository.getAviationFlightActivity();

      if (!_isCurrent(generation)) return;

      emit(
        AviationFlightActivityState(
          phase: AviationFlightActivityPhase.ready,
          activity: activity,
        ),
      );
    } on ApiException catch (error) {
      if (!_isCurrent(generation)) return;

      emit(
        AviationFlightActivityState(
          phase: AviationFlightActivityPhase.failure,
          activity: state.activity,
          errorMessage: error.message,
        ),
      );
    } catch (_) {
      if (!_isCurrent(generation)) return;

      emit(
        AviationFlightActivityState(
          phase: AviationFlightActivityPhase.failure,
          activity: state.activity,
          errorMessage: 'Unable to load flight activity.',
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
