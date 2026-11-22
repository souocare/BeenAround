import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';

import '../domain/statistics_repository.dart';

import 'geography_rankings_state.dart';

class GeographyRankingsCubit extends Cubit<GeographyRankingsState> {
  GeographyRankingsCubit({required StatisticsRepository repository})
    : _repository = repository,
      super(const GeographyRankingsState());

  final StatisticsRepository _repository;

  int _requestGeneration = 0;

  Future<void> load() async {
    if (isClosed) return;

    final generation = ++_requestGeneration;

    emit(
      GeographyRankingsState(
        phase: GeographyRankingsPhase.loading,
        rankings: state.rankings,
      ),
    );

    try {
      final rankings = await _repository.getGeographyRankings();

      if (!_isCurrent(generation)) return;

      emit(
        GeographyRankingsState(
          phase: GeographyRankingsPhase.ready,
          rankings: rankings,
        ),
      );
    } on ApiException catch (error) {
      if (!_isCurrent(generation)) return;

      emit(
        GeographyRankingsState(
          phase: GeographyRankingsPhase.failure,
          rankings: state.rankings,
          errorMessage: error.message,
        ),
      );
    } catch (_) {
      if (!_isCurrent(generation)) return;

      emit(
        GeographyRankingsState(
          phase: GeographyRankingsPhase.failure,
          rankings: state.rankings,
          errorMessage: 'Unable to load geographic rankings.',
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
