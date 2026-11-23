import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../domain/statistics_repository.dart';
import 'aviation_overview_state.dart';

class AviationOverviewCubit extends Cubit<AviationOverviewState> {
  AviationOverviewCubit({required StatisticsRepository repository})
    : _repository = repository,
      super(const AviationOverviewState());

  final StatisticsRepository _repository;

  int _requestGeneration = 0;

  Future<void> load() async {
    if (isClosed) return;

    final generation = ++_requestGeneration;

    emit(
      AviationOverviewState(
        phase: AviationOverviewPhase.loading,
        overview: state.overview,
      ),
    );

    try {
      final overview = await _repository.getAviationOverview();

      if (!_isCurrent(generation)) return;

      emit(
        AviationOverviewState(
          phase: AviationOverviewPhase.ready,
          overview: overview,
        ),
      );
    } on ApiException catch (error) {
      if (!_isCurrent(generation)) return;

      emit(
        AviationOverviewState(
          phase: AviationOverviewPhase.failure,
          overview: state.overview,
          errorMessage: error.message,
        ),
      );
    } catch (_) {
      if (!_isCurrent(generation)) return;

      emit(
        AviationOverviewState(
          phase: AviationOverviewPhase.failure,
          overview: state.overview,
          errorMessage: 'Unable to load aviation statistics.',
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
