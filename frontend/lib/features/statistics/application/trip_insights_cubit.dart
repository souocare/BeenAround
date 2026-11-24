import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../domain/statistics_repository.dart';
import 'trip_insights_state.dart';

class TripInsightsCubit extends Cubit<TripInsightsState> {
  TripInsightsCubit({required StatisticsRepository repository})
    : _repository = repository,
      super(const TripInsightsState());

  final StatisticsRepository _repository;

  int _requestGeneration = 0;

  Future<void> load() async {
    if (isClosed) return;

    final generation = ++_requestGeneration;

    emit(
      TripInsightsState(
        phase: TripInsightsPhase.loading,
        insights: state.insights,
      ),
    );

    try {
      final insights = await _repository.getTripInsights();

      if (!_isCurrent(generation)) return;

      emit(
        TripInsightsState(phase: TripInsightsPhase.ready, insights: insights),
      );
    } on ApiException catch (error) {
      if (!_isCurrent(generation)) return;

      emit(
        TripInsightsState(
          phase: TripInsightsPhase.failure,
          insights: state.insights,
          errorMessage: error.message,
        ),
      );
    } catch (_) {
      if (!_isCurrent(generation)) return;

      emit(
        TripInsightsState(
          phase: TripInsightsPhase.failure,
          insights: state.insights,
          errorMessage: 'Unable to load Trip insights.',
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
