import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_exception.dart';
import '../domain/statistics_repository.dart';
import 'geography_personal_details_state.dart';

class GeographyPersonalDetailsCubit
    extends Cubit<GeographyPersonalDetailsState> {
  GeographyPersonalDetailsCubit({required StatisticsRepository repository})
    : _repository = repository,
      super(const GeographyPersonalDetailsState());

  final StatisticsRepository _repository;

  int _requestGeneration = 0;

  Future<void> load() async {
    if (isClosed) return;

    final generation = ++_requestGeneration;

    emit(
      GeographyPersonalDetailsState(
        phase: GeographyPersonalDetailsPhase.loading,
        details: state.details,
      ),
    );

    try {
      final details = await _repository.getGeographyPersonalDetails();

      if (!_isCurrent(generation)) return;

      emit(
        GeographyPersonalDetailsState(
          phase: GeographyPersonalDetailsPhase.ready,
          details: details,
        ),
      );
    } on ApiException catch (error) {
      if (!_isCurrent(generation)) return;

      emit(
        GeographyPersonalDetailsState(
          phase: GeographyPersonalDetailsPhase.failure,
          details: state.details,
          errorMessage: error.message,
        ),
      );
    } catch (_) {
      if (!_isCurrent(generation)) return;

      emit(
        GeographyPersonalDetailsState(
          phase: GeographyPersonalDetailsPhase.failure,
          details: state.details,
          errorMessage: 'Unable to load geographic personal details.',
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
