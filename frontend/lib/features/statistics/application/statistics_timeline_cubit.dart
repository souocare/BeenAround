import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';

import '../domain/statistics_repository.dart';

import 'statistics_timeline_state.dart';

class StatisticsTimelineCubit extends Cubit<StatisticsTimelineState> {
  StatisticsTimelineCubit({required StatisticsRepository repository})
    : _repository = repository,
      super(const StatisticsTimelineState());

  final StatisticsRepository _repository;

  int _requestGeneration = 0;

  Future<void> load() async {
    if (isClosed) return;

    final generation = ++_requestGeneration;

    emit(
      StatisticsTimelineState(
        phase: StatisticsTimelinePhase.loading,
        timeline: state.timeline,
      ),
    );

    try {
      final timeline = await _repository.getTimeline();

      if (!_isCurrent(generation)) return;

      emit(
        StatisticsTimelineState(
          phase: StatisticsTimelinePhase.ready,
          timeline: timeline,
        ),
      );
    } on ApiException catch (error) {
      if (!_isCurrent(generation)) return;

      emit(
        StatisticsTimelineState(
          phase: StatisticsTimelinePhase.failure,
          timeline: state.timeline,
          errorMessage: error.message,
        ),
      );
    } catch (_) {
      if (!_isCurrent(generation)) return;

      emit(
        StatisticsTimelineState(
          phase: StatisticsTimelinePhase.failure,
          timeline: state.timeline,
          errorMessage: 'Unable to load travel activity.',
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
