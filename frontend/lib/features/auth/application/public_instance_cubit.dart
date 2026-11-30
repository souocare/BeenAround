import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/public_instance_repository.dart';
import 'public_instance_state.dart';

class PublicInstanceCubit extends Cubit<PublicInstanceState> {
  PublicInstanceCubit({required PublicInstanceRepository repository})
    : _repository = repository,
      super(const PublicInstanceState());

  final PublicInstanceRepository _repository;

  int _requestGeneration = 0;

  Future<void> load() async {
    if (isClosed || state.isLoading) {
      return;
    }

    final generation = ++_requestGeneration;

    emit(
      PublicInstanceState(phase: PublicInstancePhase.loading, info: state.info),
    );

    try {
      final info = await _repository.getInfo();

      if (!_isCurrent(generation)) {
        return;
      }

      emit(PublicInstanceState(phase: PublicInstancePhase.ready, info: info));
    } on PublicInstanceException catch (error) {
      if (!_isCurrent(generation)) {
        return;
      }

      emit(
        PublicInstanceState(
          phase: PublicInstancePhase.failure,
          info: state.info,
          failure: error.failure,
        ),
      );
    } catch (_) {
      if (!_isCurrent(generation)) {
        return;
      }

      emit(
        PublicInstanceState(
          phase: PublicInstancePhase.failure,
          info: state.info,
          failure: PublicInstanceFailure.unexpected,
        ),
      );
    }
  }

  Future<void> refresh() => load();

  /// Invalidates previously confirmed registration availability.
  ///
  /// Used when the registration endpoint rejects account creation
  /// because public registration is no longer available.
  void invalidateRegistrationAvailability() {
    if (isClosed) {
      return;
    }

    ++_requestGeneration;

    emit(
      PublicInstanceState(phase: PublicInstancePhase.initial, info: state.info),
    );
  }

  bool _isCurrent(int generation) {
    return !isClosed && generation == _requestGeneration;
  }
}
