import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';

import '../domain/statistics_repository.dart';

import 'geography_milestones_state.dart';

class GeographyMilestonesCubit extends Cubit<GeographyMilestonesState> {
  GeographyMilestonesCubit({required StatisticsRepository repository})
    : _repository = repository,
      super(const GeographyMilestonesState());

  final StatisticsRepository _repository;

  int _requestGeneration = 0;

  Future<void> load() async {
    if (isClosed) return;

    final generation = ++_requestGeneration;

    emit(
      GeographyMilestonesState(
        phase: GeographyMilestonesPhase.loading,
        milestones: state.milestones,
      ),
    );

    try {
      final milestones = await _repository.getGeographyMilestones();

      if (!_isCurrent(generation)) return;

      emit(
        GeographyMilestonesState(
          phase: GeographyMilestonesPhase.ready,
          milestones: milestones,
        ),
      );
    } on ApiException catch (error) {
      if (!_isCurrent(generation)) return;

      emit(
        GeographyMilestonesState(
          phase: GeographyMilestonesPhase.failure,
          milestones: state.milestones,
          errorMessage: error.message,
        ),
      );
    } catch (_) {
      if (!_isCurrent(generation)) return;

      emit(
        GeographyMilestonesState(
          phase: GeographyMilestonesPhase.failure,
          milestones: state.milestones,
          errorMessage: 'Unable to load geographic milestones.',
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
