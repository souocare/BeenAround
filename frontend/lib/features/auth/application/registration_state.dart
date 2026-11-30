import '../data/registration_repository.dart';
import '../domain/registration_result.dart';

enum RegistrationPhase { idle, submitting, success, failure }

class RegistrationState {
  const RegistrationState({
    this.phase = RegistrationPhase.idle,
    this.result,
    this.failure,
  });

  final RegistrationPhase phase;
  final RegistrationResult? result;
  final RegistrationFailure? failure;

  bool get isSubmitting => phase == RegistrationPhase.submitting;

  bool get isSuccess => phase == RegistrationPhase.success;

  bool get hasFailure => phase == RegistrationPhase.failure;

  bool get canSubmit => !isSubmitting && !isSuccess && !isRegistrationDisabled;

  bool get isRegistrationDisabled =>
      failure == RegistrationFailure.registrationDisabled;
}
