import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../auth/application/auth_cubit.dart';
import '../../auth/application/auth_state.dart';

import '../domain/administration_failure.dart';
import '../domain/user_management_repository.dart';

import 'user_management_state.dart';

/// Manages server-side search, filters and pagination of user accounts.
///
/// Administrative data is scoped to the current authenticated session.
/// Results from older requests or authentication sessions are discarded.
class UserManagementCubit extends Cubit<UserManagementState> {
  UserManagementCubit({
    required UserManagementRepository repository,
    required AuthCubit authCubit,
  }) : _repository = repository,
       _authCubit = authCubit,
       _observedSessionGeneration = authCubit.sessionGeneration,
       super(const UserManagementState()) {
    _authSubscription = _authCubit.stream.listen(_onAuthStateChanged);
  }

  final UserManagementRepository _repository;
  final AuthCubit _authCubit;

  late final StreamSubscription<AuthState> _authSubscription;

  int _observedSessionGeneration;

  /// Each new request invalidates earlier responses.
  int _requestGeneration = 0;

  bool _operationInProgress = false;

  void _onAuthStateChanged(AuthState authState) {
    if (isClosed) return;

    final currentGeneration = _authCubit.sessionGeneration;

    if (currentGeneration != _observedSessionGeneration) {
      _observedSessionGeneration = currentGeneration;
      clear();
      return;
    }

    if (!authState.isAuthenticated ||
        authState.user == null ||
        !authState.user!.isAdmin) {
      clear();
    }
  }

  bool _hasValidAdministrationSession() {
    if (isClosed) return false;

    final authState = _authCubit.state;
    final currentGeneration = _authCubit.sessionGeneration;

    if (currentGeneration != _observedSessionGeneration ||
        !authState.isAuthenticated ||
        authState.user == null ||
        !authState.user!.isAdmin) {
      _observedSessionGeneration = currentGeneration;
      clear();
      return false;
    }

    return true;
  }

  bool _isCurrent({
    required int requestGeneration,
    required int sessionGeneration,
    required String userId,
  }) {
    if (isClosed || requestGeneration != _requestGeneration) {
      return false;
    }

    if (_authCubit.sessionGeneration != sessionGeneration) {
      return false;
    }

    final authState = _authCubit.state;
    final currentUser = authState.user;

    return authState.isAuthenticated &&
        currentUser != null &&
        currentUser.isAdmin &&
        currentUser.id == userId;
  }

  /// Removes all administrator-visible data and invalidates pending requests.
  void clear() {
    if (isClosed) return;

    ++_requestGeneration;
    _operationInProgress = false;

    emit(const UserManagementState());
  }

  /// Loads users using the currently selected search, filters and page.
  ///
  /// An explicitly requested refresh replaces an in-flight request.
  Future<void> loadUsers({bool force = false}) async {
    if (!_hasValidAdministrationSession()) return;

    if (state.isAccessDenied) return;

    if (_operationInProgress && !force) return;

    final userId = _authCubit.state.user!.id;
    final sessionGeneration = _authCubit.sessionGeneration;
    final requestGeneration = ++_requestGeneration;

    final search = state.search;
    final isActiveFilter = state.isActiveFilter;
    final isAdminFilter = state.isAdminFilter;
    final limit = state.limit;
    final offset = state.offset;

    _operationInProgress = true;

    // Never expose previously loaded administrative results while loading.
    emit(
      UserManagementState(
        phase: UserManagementPhase.loading,
        search: search,
        isActiveFilter: isActiveFilter,
        isAdminFilter: isAdminFilter,
        limit: limit,
        offset: offset,
      ),
    );

    try {
      final page = await _repository.getUsers(
        search: search.isEmpty ? null : search,
        isActive: isActiveFilter,
        isAdmin: isAdminFilter,
        limit: limit,
        offset: offset,
      );

      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(
        UserManagementState(
          phase: UserManagementPhase.ready,
          page: page,
          search: search,
          isActiveFilter: isActiveFilter,
          isAdminFilter: isAdminFilter,
          limit: limit,
          offset: offset,
        ),
      );
    } on AdministrationException catch (error) {
      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      switch (error.failure) {
        case AdministrationFailure.unauthorized:
          emit(
            UserManagementState(
              phase: UserManagementPhase.unauthorized,
              failure: error.failure,
              search: search,
              isActiveFilter: isActiveFilter,
              isAdminFilter: isAdminFilter,
              limit: limit,
              offset: offset,
            ),
          );

        case AdministrationFailure.forbidden:
          emit(
            UserManagementState(
              phase: UserManagementPhase.forbidden,
              failure: error.failure,
              search: search,
              isActiveFilter: isActiveFilter,
              isAdminFilter: isAdminFilter,
              limit: limit,
              offset: offset,
            ),
          );

        case AdministrationFailure.unavailable:
        case AdministrationFailure.unexpected:
          emit(
            UserManagementState(
              phase: UserManagementPhase.failure,
              failure: error.failure,
              search: search,
              isActiveFilter: isActiveFilter,
              isAdminFilter: isAdminFilter,
              limit: limit,
              offset: offset,
            ),
          );
      }
    } catch (_) {
      if (!_isCurrent(
        requestGeneration: requestGeneration,
        sessionGeneration: sessionGeneration,
        userId: userId,
      )) {
        return;
      }

      emit(
        UserManagementState(
          phase: UserManagementPhase.failure,
          failure: AdministrationFailure.unexpected,
          search: search,
          isActiveFilter: isActiveFilter,
          isAdminFilter: isAdminFilter,
          limit: limit,
          offset: offset,
        ),
      );
    } finally {
      if (requestGeneration == _requestGeneration) {
        _operationInProgress = false;
      }
    }
  }

  /// Loads the first page with the current filters.
  Future<void> loadFirstPage() async {
    if (!_hasValidAdministrationSession() || state.isAccessDenied) return;

    emit(
      UserManagementState(
        search: state.search,
        isActiveFilter: state.isActiveFilter,
        isAdminFilter: state.isAdminFilter,
        limit: state.limit,
        offset: 0,
      ),
    );

    await loadUsers(force: true);
  }

  /// Changes the search term and requests the first matching page.
  Future<void> setSearch(String value) async {
    if (!_hasValidAdministrationSession() || state.isAccessDenied) return;

    final normalized = value.trim();

    if (normalized == state.search) return;

    emit(
      UserManagementState(
        search: normalized,
        isActiveFilter: state.isActiveFilter,
        isAdminFilter: state.isAdminFilter,
        limit: state.limit,
        offset: 0,
      ),
    );

    await loadUsers(force: true);
  }

  /// Filters accounts by active/inactive status.
  Future<void> setActiveFilter(bool? value) async {
    if (!_hasValidAdministrationSession() || state.isAccessDenied) return;

    if (value == state.isActiveFilter) return;

    emit(
      UserManagementState(
        search: state.search,
        isActiveFilter: value,
        isAdminFilter: state.isAdminFilter,
        limit: state.limit,
        offset: 0,
      ),
    );

    await loadUsers(force: true);
  }

  /// Filters administrator accounts.
  Future<void> setAdminFilter(bool? value) async {
    if (!_hasValidAdministrationSession() || state.isAccessDenied) return;

    if (value == state.isAdminFilter) return;

    emit(
      UserManagementState(
        search: state.search,
        isActiveFilter: state.isActiveFilter,
        isAdminFilter: value,
        limit: state.limit,
        offset: 0,
      ),
    );

    await loadUsers(force: true);
  }

  /// Advances to the next server-confirmed page.
  Future<void> nextPage() async {
    if (!_hasValidAdministrationSession() ||
        !state.isReady ||
        !state.hasNextPage) {
      return;
    }

    final nextOffset = state.offset + state.limit;

    emit(
      UserManagementState(
        search: state.search,
        isActiveFilter: state.isActiveFilter,
        isAdminFilter: state.isAdminFilter,
        limit: state.limit,
        offset: nextOffset,
      ),
    );

    await loadUsers(force: true);
  }

  /// Returns to the previous server-confirmed page.
  Future<void> previousPage() async {
    if (!_hasValidAdministrationSession() ||
        !state.isReady ||
        !state.hasPreviousPage) {
      return;
    }

    final previousOffset = (state.offset - state.limit)
        .clamp(0, state.offset)
        .toInt();

    emit(
      UserManagementState(
        search: state.search,
        isActiveFilter: state.isActiveFilter,
        isAdminFilter: state.isAdminFilter,
        limit: state.limit,
        offset: previousOffset,
      ),
    );

    await loadUsers(force: true);
  }

  /// Refreshes the currently selected page.
  Future<void> refresh() => loadUsers(force: true);

  @override
  Future<void> close() async {
    ++_requestGeneration;

    final subscriptionCancellation = _authSubscription.cancel();

    await super.close();
    await subscriptionCancellation;
  }
}
