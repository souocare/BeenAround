import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/registration_repository.dart';
import '../domain/registration_request.dart';
import '../domain/registration_validator.dart';
import 'registration_state.dart';

class RegistrationCubit extends Cubit<RegistrationState> {
  RegistrationCubit({required RegistrationRepository repository})
    : _repository = repository,
      super(const RegistrationState());

  final RegistrationRepository _repository;

  Future<void> submit({
    required String username,
    required String password,
    required String confirmPassword,
    String? email,
    String? displayName,
  }) async {
    if (isClosed || !state.canSubmit) {
      return;
    }

    if (RegistrationValidator.validateUsername(username) != null ||
        RegistrationValidator.validateEmail(email) != null ||
        RegistrationValidator.validateDisplayName(displayName) != null ||
        RegistrationValidator.validatePassword(password) != null ||
        RegistrationValidator.validatePasswordConfirmation(
              confirmPassword,
              password: password,
            ) !=
            null) {
      emit(
        const RegistrationState(
          phase: RegistrationPhase.failure,
          failure: RegistrationFailure.validation,
        ),
      );

      return;
    }

    final request = RegistrationRequest(
      username: RegistrationValidator.normalizeUsername(username),
      email: RegistrationValidator.normalizeEmail(email),
      displayName: RegistrationValidator.normalizeDisplayName(displayName),
      password: password,
    );

    emit(const RegistrationState(phase: RegistrationPhase.submitting));

    try {
      final result = await _repository.register(request);

      if (isClosed) {
        return;
      }

      emit(RegistrationState(phase: RegistrationPhase.success, result: result));
    } on RegistrationException catch (error) {
      if (isClosed) {
        return;
      }

      emit(
        RegistrationState(
          phase: RegistrationPhase.failure,
          failure: error.failure,
        ),
      );
    } catch (_) {
      if (isClosed) {
        return;
      }

      emit(
        const RegistrationState(
          phase: RegistrationPhase.failure,
          failure: RegistrationFailure.unexpected,
        ),
      );
    }
  }
}
