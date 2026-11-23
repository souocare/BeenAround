import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../domain/statistics_repository.dart';
import 'aviation_rankings_state.dart';

class AviationRankingsCubit extends Cubit<AviationRankingsState> {
  AviationRankingsCubit({required StatisticsRepository repository})
    : _repository = repository,
      super(const AviationRankingsState());

  final StatisticsRepository _repository;

  int _requestGeneration = 0;

  Future<void> load() async {
    if (isClosed) return;

    final generation = ++_requestGeneration;

    emit(
      AviationRankingsState(
        phase: AviationRankingsPhase.loading,
        rankings: state.rankings,
      ),
    );

    try {
      final rankings = await _repository.getAviationRankings();

      if (!_isCurrent(generation)) return;

      emit(
        AviationRankingsState(
          phase: AviationRankingsPhase.ready,
          rankings: rankings,
        ),
      );
    } on ApiException catch (error) {
      if (!_isCurrent(generation)) return;

      emit(
        AviationRankingsState(
          phase: AviationRankingsPhase.failure,
          rankings: state.rankings,
          errorMessage: error.message,
        ),
      );
    } catch (_) {
      if (!_isCurrent(generation)) return;

      emit(
        AviationRankingsState(
          phase: AviationRankingsPhase.failure,
          rankings: state.rankings,
          errorMessage: 'Unable to load aviation rankings.',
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
