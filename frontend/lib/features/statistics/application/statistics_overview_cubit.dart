import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';

import '../domain/statistics_repository.dart';

import 'statistics_overview_state.dart';

class StatisticsOverviewCubit extends Cubit<StatisticsOverviewState> {
  StatisticsOverviewCubit({required StatisticsRepository repository})
    : _repository = repository,
      super(const StatisticsOverviewState());

  final StatisticsRepository _repository;

  int _requestGeneration = 0;

  Future<void> load() async {
    if (isClosed) return;

    final generation = ++_requestGeneration;

    emit(
      StatisticsOverviewState(
        phase: StatisticsOverviewPhase.loading,
        overview: state.overview,
      ),
    );

    try {
      final overview = await _repository.getOverview();

      if (!_isCurrent(generation)) return;

      emit(
        StatisticsOverviewState(
          phase: StatisticsOverviewPhase.ready,
          overview: overview,
        ),
      );
    } on ApiException catch (error) {
      if (!_isCurrent(generation)) return;

      emit(
        StatisticsOverviewState(
          phase: StatisticsOverviewPhase.failure,
          overview: state.overview,
          errorMessage: error.message,
        ),
      );
    } catch (_) {
      if (!_isCurrent(generation)) return;

      emit(
        StatisticsOverviewState(
          phase: StatisticsOverviewPhase.failure,
          overview: state.overview,
          errorMessage: 'Unable to load travel statistics.',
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
