import 'package:beenaround/features/administration/domain/instance_settings.dart';
import 'package:beenaround/features/administration/domain/instance_settings_repository.dart';
import 'package:beenaround/features/administration/domain/instance_settings_update_request.dart';
import 'package:beenaround/features/auth/data/session_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/auth/domain/mobile_session.dart';

const adminUser = AuthenticatedUser(
  id: 'admin-1',
  username: 'admin',
  displayName: 'Administrator',
  isAdmin: true,
);

const regularUser = AuthenticatedUser(
  id: 'user-1',
  username: 'regularuser',
  displayName: 'Regular User',
  isAdmin: false,
);

const secondAdmin = AuthenticatedUser(
  id: 'admin-2',
  username: 'anotheradmin',
  displayName: 'Another Administrator',
  isAdmin: true,
);

const demotedAdmin = AuthenticatedUser(
  id: 'admin-1',
  username: 'admin',
  displayName: 'Administrator',
  isAdmin: false,
);

class FakeInstanceSettingsRepository implements InstanceSettingsRepository {
  Future<InstanceSettings> Function()? onGet;

  Future<InstanceSettings> Function(InstanceSettingsUpdateRequest request)?
  onUpdate;

  int getCalls = 0;

  final updateRequests = <InstanceSettingsUpdateRequest>[];

  int get updateCalls => updateRequests.length;

  @override
  Future<InstanceSettings> getSettings() {
    getCalls++;

    final handler = onGet;

    if (handler == null) {
      throw UnimplementedError('GET handler not configured.');
    }

    return handler();
  }

  @override
  Future<InstanceSettings> updateSettings(
    InstanceSettingsUpdateRequest request,
  ) {
    updateRequests.add(request);

    final handler = onUpdate;

    if (handler == null) {
      throw UnimplementedError('PATCH handler not configured.');
    }

    return handler(request);
  }
}

class FakeSessionRepository implements SessionRepository {
  AuthenticatedUser currentUser = adminUser;

  int getCurrentUserCalls = 0;
  int logoutCalls = 0;

  @override
  Future<AuthenticatedUser> getCurrentUser({String? accessToken}) async {
    getCurrentUserCalls++;

    return currentUser;
  }

  @override
  Future<MobileSession> refreshMobileSession(String refreshToken) {
    throw UnimplementedError();
  }

  @override
  Future<void> logout({String? refreshToken}) async {
    logoutCalls++;
  }
}

InstanceSettings createSettings({
  String instanceName = 'BeenAround',
  String? instanceDescription = 'Our travel history.',
  bool allowPublicRegistration = false,
  DateTime? updatedAt,
}) {
  return InstanceSettings(
    instanceName: instanceName,
    instanceDescription: instanceDescription,
    allowPublicRegistration: allowPublicRegistration,
    createdAt: DateTime.utc(2026, 11, 28),
    updatedAt: updatedAt ?? DateTime.utc(2026, 11, 29),
  );
}
