import '../data/public_instance_repository.dart';
import '../domain/public_instance_info.dart';

enum PublicInstancePhase { initial, loading, ready, failure }

class PublicInstanceState {
  const PublicInstanceState({
    this.phase = PublicInstancePhase.initial,
    this.info,
    this.failure,
  });

  final PublicInstancePhase phase;
  final PublicInstanceInfo? info;
  final PublicInstanceFailure? failure;

  bool get isLoading => phase == PublicInstancePhase.loading;

  bool get isReady => phase == PublicInstancePhase.ready;

  bool get hasFailure => phase == PublicInstancePhase.failure;

  String get instanceName => info?.instanceName ?? 'BeenAround';

  String? get instanceDescription => info?.instanceDescription;

  bool get registrationEnabled => isReady && info?.registrationEnabled == true;
}
