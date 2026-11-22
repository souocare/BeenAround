import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';

import '../domain/statistics_repository.dart';

import 'statistics_highlights_state.dart';

class StatisticsHighlightsCubit extends Cubit<StatisticsHighlightsState> {
  StatisticsHighlightsCubit({required StatisticsRepository repository})
    : _repository = repository,
      super(const StatisticsHighlightsState());

  final StatisticsRepository _repository;

  int _requestGeneration = 0;

  Future<void> load() async {
    if (isClosed) return;

    final generation = ++_requestGeneration;

    emit(
      StatisticsHighlightsState(
        phase: StatisticsHighlightsPhase.loading,
        highlights: state.highlights,
      ),
    );

    try {
      final highlights = await _repository.getHighlights();

      if (!_isCurrent(generation)) return;

      emit(
        StatisticsHighlightsState(
          phase: StatisticsHighlightsPhase.ready,
          highlights: highlights,
        ),
      );
    } on ApiException catch (error) {
      if (!_isCurrent(generation)) return;

      emit(
        StatisticsHighlightsState(
          phase: StatisticsHighlightsPhase.failure,
          highlights: state.highlights,
          errorMessage: error.message,
        ),
      );
    } catch (_) {
      if (!_isCurrent(generation)) return;

      emit(
        StatisticsHighlightsState(
          phase: StatisticsHighlightsPhase.failure,
          highlights: state.highlights,
          errorMessage: 'Unable to load travel highlights.',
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
