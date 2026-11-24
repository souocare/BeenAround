import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../domain/statistics_repository.dart';
import 'trip_statistics_overview_state.dart';

class TripStatisticsOverviewCubit extends Cubit<TripStatisticsOverviewState> {
  TripStatisticsOverviewCubit({required StatisticsRepository repository})
    : _repository = repository,
      super(const TripStatisticsOverviewState());

  final StatisticsRepository _repository;

  int _requestGeneration = 0;

  Future<void> load() async {
    if (isClosed) return;

    final generation = ++_requestGeneration;

    emit(
      TripStatisticsOverviewState(
        phase: TripStatisticsOverviewPhase.loading,
        overview: state.overview,
      ),
    );

    try {
      final overview = await _repository.getTripStatisticsOverview();

      if (!_isCurrent(generation)) return;

      emit(
        TripStatisticsOverviewState(
          phase: TripStatisticsOverviewPhase.ready,
          overview: overview,
        ),
      );
    } on ApiException catch (error) {
      if (!_isCurrent(generation)) return;

      emit(
        TripStatisticsOverviewState(
          phase: TripStatisticsOverviewPhase.failure,
          overview: state.overview,
          errorMessage: error.message,
        ),
      );
    } catch (_) {
      if (!_isCurrent(generation)) return;

      emit(
        TripStatisticsOverviewState(
          phase: TripStatisticsOverviewPhase.failure,
          overview: state.overview,
          errorMessage: 'Unable to load Trip statistics.',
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
