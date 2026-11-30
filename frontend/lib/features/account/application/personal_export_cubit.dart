import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../auth/application/auth_cubit.dart';
import '../../auth/application/auth_state.dart';
import '../domain/personal_export_delivery.dart';
import '../domain/personal_export_repository.dart';
import 'personal_export_state.dart';

class PersonalExportCubit extends Cubit<PersonalExportState> {
  PersonalExportCubit({
    required PersonalExportRepository repository,
    required PersonalExportDelivery delivery,
    required AuthCubit authCubit,
  }) : this._(repository, delivery, authCubit);

  PersonalExportCubit._(this._repository, this._delivery, this._authCubit)
    : _sessionGeneration = _authCubit.sessionGeneration,
      _userId = _authCubit.state.user?.id,
      super(const PersonalExportState()) {
    _authSubscription = _authCubit.stream.listen(
      _onAuthStateChanged,
      onDone: invalidate,
    );

    if (!_hasCurrentSession) {
      invalidate();
    }
  }

  final PersonalExportRepository _repository;
  final PersonalExportDelivery _delivery;
  final AuthCubit _authCubit;

  final int _sessionGeneration;
  final String? _userId;

  late final StreamSubscription<AuthState> _authSubscription;

  int _operationGeneration = 0;
  bool _isClosing = false;

  bool get _hasCurrentSession {
    if (isClosed ||
        _isClosing ||
        _authCubit.isClosed ||
        _userId == null ||
        _authCubit.sessionGeneration != _sessionGeneration) {
      return false;
    }

    final authState = _authCubit.state;

    return authState.isAuthenticated && authState.user?.id == _userId;
  }

  void _onAuthStateChanged(AuthState authState) {
    if (!_hasCurrentSession) {
      invalidate();
    }
  }

  bool _isCurrent(int operationGeneration) {
    return _hasCurrentSession &&
        !state.isInvalidated &&
        operationGeneration == _operationGeneration;
  }

  void invalidate() {
    if (isClosed || _isClosing || state.isInvalidated) {
      return;
    }

    ++_operationGeneration;

    emit(const PersonalExportState(phase: PersonalExportPhase.invalidated));
  }

  Future<void> exportPersonalData() async {
    if (isClosed || _isClosing || !state.canExport) {
      return;
    }

    if (!_hasCurrentSession) {
      invalidate();
      return;
    }

    final operationGeneration = ++_operationGeneration;

    emit(const PersonalExportState(phase: PersonalExportPhase.downloading));

    try {
      final file = await _repository.exportPersonalData();

      if (!_isCurrent(operationGeneration)) {
        return;
      }

      emit(const PersonalExportState(phase: PersonalExportPhase.delivering));

      if (!_isCurrent(operationGeneration)) {
        return;
      }

      final result = await _delivery.deliver(
        file,
        isSessionCurrent: () => _isCurrent(operationGeneration),
      );

      if (!_isCurrent(operationGeneration)) {
        return;
      }

      switch (result) {
        case PersonalExportDeliveryResult.completed:
          emit(const PersonalExportState(phase: PersonalExportPhase.completed));

        case PersonalExportDeliveryResult.dismissed:
          emit(const PersonalExportState());
      }
    } on PersonalExportException catch (error) {
      if (!_isCurrent(operationGeneration)) {
        return;
      }

      if (error.failure == PersonalExportFailure.unauthorized) {
        invalidate();
        return;
      }

      emit(
        PersonalExportState(
          phase: PersonalExportPhase.failure,
          failure: error.failure,
        ),
      );
    } catch (_) {
      if (!_isCurrent(operationGeneration)) {
        return;
      }

      final failure = state.isDelivering
          ? PersonalExportFailure.deliveryFailed
          : PersonalExportFailure.unexpected;

      emit(
        PersonalExportState(
          phase: PersonalExportPhase.failure,
          failure: failure,
        ),
      );
    }
  }

  @override
  Future<void> close() async {
    _isClosing = true;
    ++_operationGeneration;

    await _authSubscription.cancel();

    await super.close();
  }
}
