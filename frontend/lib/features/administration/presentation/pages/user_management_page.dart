import 'dart:async';

import 'package:beenaround/features/administration/presentation/navigation/open_add_user.dart';
import 'package:beenaround/features/administration/presentation/navigation/open_user_details.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/user_management_cubit.dart';
import '../../application/user_management_state.dart';
import '../../domain/admin_user.dart';
import '../../domain/administration_failure.dart';

/// Administrative listing of BeenAround user accounts.
///
/// The backend is authoritative for account visibility, filtering,
/// pagination and permissions.
///
/// This widget owns only presentation concerns such as search debounce.
class UserManagementPage extends StatefulWidget {
  const UserManagementPage({super.key});

  @override
  State<UserManagementPage> createState() => _UserManagementPageState();
}

class _UserManagementPageState extends State<UserManagementPage> {
  static const _searchDebounce = Duration(milliseconds: 350);

  late final TextEditingController _searchController;

  Timer? _searchTimer;

  @override
  void initState() {
    super.initState();

    _searchController = TextEditingController(
      text: context.read<UserManagementCubit>().state.search,
    );
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchController.dispose();

    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchTimer?.cancel();

    _searchTimer = Timer(_searchDebounce, () {
      if (!mounted) return;

      context.read<UserManagementCubit>().setSearch(value);
    });
  }

  void _clearSearch() {
    _searchTimer?.cancel();

    _searchController.clear();

    context.read<UserManagementCubit>().setSearch('');
  }

  Future<void> _openAddUser() async {
    final usersCubit = context.read<UserManagementCubit>();

    final createdUser = await openAddUser(context);

    if (!mounted || createdUser == null || usersCubit.isClosed) {
      return;
    }

    // The new account may not match the currently selected filters.
    //
    // Always ask the server for the first page using the existing
    // search and filters. Never insert an account manually.
    await usersCubit.loadFirstPage();
  }

  Future<void> _openUserDetails(AdminUser user) async {
    final usersCubit = context.read<UserManagementCubit>();

    final accountChanged = await openUserDetails(context, user: user);

    if (!mounted || !accountChanged || usersCubit.isClosed) {
      return;
    }

    // Refresh only after a confirmed account mutation.
    //
    // Preserve the current search, filters and pagination.
    await usersCubit.refresh();
  }

  void _clearFilters() {
    _searchTimer?.cancel();

    _searchController.clear();

    // Each filter currently triggers its own load. This is acceptable
    // for the first UI increment, but should be replaced with one
    // atomic filter update when we add the full filter reset action.
    final cubit = context.read<UserManagementCubit>();

    cubit.setSearch('');
    cubit.setActiveFilter(null);
    cubit.setAdminFilter(null);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('User Management'),
        actions: [
          BlocBuilder<UserManagementCubit, UserManagementState>(
            builder: (context, state) {
              return IconButton(
                tooltip: 'Refresh users',
                icon: const Icon(Icons.refresh_outlined),
                onPressed: state.isAccessDenied
                    ? null
                    : () => context.read<UserManagementCubit>().refresh(),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: BlocBuilder<UserManagementCubit, UserManagementState>(
              builder: (context, state) {
                if (state.isAccessDenied) {
                  return _AccessDeniedState(phase: state.phase);
                }

                return ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 24,
                  ),
                  children: [
                    _buildHeader(context),

                    const SizedBox(height: 24),

                    _buildSearchField(state),

                    const SizedBox(height: 16),

                    _buildFilters(context, state),

                    const SizedBox(height: 28),

                    _buildResults(context, state),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ACCOUNTS',
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.1,
          ),
        ),

        const SizedBox(height: 8),

        Text(
          'Manage registered users',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),

        const SizedBox(height: 6),

        Text(
          'Search and review accounts on this BeenAround instance.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),

        const SizedBox(height: 20),

        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            key: const Key('user-management-add-user'),
            onPressed: _openAddUser,
            icon: const Icon(Icons.person_add_alt_1_outlined),
            label: const Text('Add User'),
          ),
        ),
      ],
    );
  }

  Widget _buildSearchField(UserManagementState state) {
    return TextField(
      controller: _searchController,
      onChanged: _onSearchChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Search username or email',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: ValueListenableBuilder<TextEditingValue>(
          valueListenable: _searchController,
          builder: (context, value, _) {
            if (value.text.isEmpty) {
              return const SizedBox.shrink();
            }

            return IconButton(
              tooltip: 'Clear search',
              icon: const Icon(Icons.close),
              onPressed: _clearSearch,
            );
          },
        ),
        border: const OutlineInputBorder(),
      ),
    );
  }

  Widget _buildFilters(BuildContext context, UserManagementState state) {
    final cubit = context.read<UserManagementCubit>();

    return Row(
      children: [
        Expanded(
          child: _BooleanFilter(
            key: ValueKey('active-${state.isActiveFilter}'),
            label: 'Status',
            value: state.isActiveFilter,
            allLabel: 'All statuses',
            trueLabel: 'Active',
            falseLabel: 'Inactive',
            onChanged: cubit.setActiveFilter,
          ),
        ),

        const SizedBox(width: 12),

        Expanded(
          child: _BooleanFilter(
            key: ValueKey('admin-${state.isAdminFilter}'),
            label: 'Role',
            value: state.isAdminFilter,
            allLabel: 'All roles',
            trueLabel: 'Administrators',
            falseLabel: 'Users',
            onChanged: cubit.setAdminFilter,
          ),
        ),
      ],
    );
  }

  Widget _buildResults(BuildContext context, UserManagementState state) {
    switch (state.phase) {
      case UserManagementPhase.initial:
      case UserManagementPhase.loading:
        return const _LoadingState();

      case UserManagementPhase.failure:
        return _FailureState(
          failure: state.failure,
          onRetry: () {
            context.read<UserManagementCubit>().refresh();
          },
        );

      case UserManagementPhase.unauthorized:
      case UserManagementPhase.forbidden:
        return _AccessDeniedState(phase: state.phase);

      case UserManagementPhase.ready:
        final page = state.page;

        if (page == null) {
          return _FailureState(
            failure: AdministrationFailure.unexpected,
            onRetry: () {
              context.read<UserManagementCubit>().refresh();
            },
          );
        }

        if (page.items.isEmpty) {
          return _EmptyState(hasFilters: state.hasFilters);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${page.total} matching '
              '${page.total == 1 ? 'account' : 'accounts'}',
              style: Theme.of(context).textTheme.titleSmall,
            ),

            const SizedBox(height: 14),

            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var index = 0; index < page.items.length; index++) ...[
                    if (index > 0) const Divider(height: 1),

                    _UserRow(
                      user: page.items[index],
                      onTap: () => _openUserDetails(page.items[index]),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 24),

            _PaginationControls(state: state),
          ],
        );
    }
  }
}

class _BooleanFilter extends StatelessWidget {
  const _BooleanFilter({
    super.key,
    required this.label,
    required this.value,
    required this.allLabel,
    required this.trueLabel,
    required this.falseLabel,
    required this.onChanged,
  });

  final String label;
  final bool? value;

  final String allLabel;
  final String trueLabel;
  final String falseLabel;

  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<bool?>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
      ),
      items: [
        DropdownMenuItem<bool?>(value: null, child: Text(allLabel)),
        DropdownMenuItem<bool?>(value: true, child: Text(trueLabel)),
        DropdownMenuItem<bool?>(value: false, child: Text(falseLabel)),
      ],
      onChanged: onChanged,
    );
  }
}

class _UserRow extends StatelessWidget {
  const _UserRow({required this.user, required this.onTap});

  final AdminUser user;
  final VoidCallback onTap;

  String get _initials {
    final words = user.preferredName
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();

    if (words.isEmpty) return '?';

    if (words.length == 1) {
      final word = words.first;

      return word.substring(0, word.length >= 2 ? 2 : 1).toUpperCase();
    }

    return '${words.first[0]}${words.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final statusColor = user.isActive
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;

    return InkWell(
      key: Key('user-management-user-${user.id}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 23,
              backgroundColor: theme.colorScheme.primaryContainer,
              foregroundColor: theme.colorScheme.onPrimaryContainer,
              child: Text(
                _initials,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
            ),

            const SizedBox(width: 14),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.preferredName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),

                  const SizedBox(height: 2),

                  Text(
                    '@${user.username}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),

                  const SizedBox(height: 10),

                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Icon(
                        user.isActive
                            ? Icons.check_circle_outline
                            : Icons.remove_circle_outline,
                        size: 15,
                        color: statusColor,
                      ),

                      Text(
                        user.isActive ? 'Active' : 'Inactive',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: statusColor,
                        ),
                      ),

                      Text('·', style: theme.textTheme.labelMedium),

                      Text(
                        user.isAdmin ? 'Administrator' : 'User',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaginationControls extends StatelessWidget {
  const _PaginationControls({required this.state});

  final UserManagementState state;

  @override
  Widget build(BuildContext context) {
    final page = state.page!;

    final first = page.offset + 1;
    final last = page.offset + page.items.length;

    final cubit = context.read<UserManagementCubit>();

    return Column(
      children: [
        Text(
          'Showing $first–$last of ${page.total}',
          style: Theme.of(context).textTheme.bodySmall,
        ),

        const SizedBox(height: 12),

        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: state.hasPreviousPage ? cubit.previousPage : null,
              icon: const Icon(Icons.chevron_left),
              label: const Text('Previous'),
            ),

            const SizedBox(width: 12),

            OutlinedButton.icon(
              onPressed: state.hasNextPage ? cubit.nextPage : null,
              icon: const Icon(Icons.chevron_right),
              label: const Text('Next'),
            ),
          ],
        ),
      ],
    );
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 64),
      child: Center(child: CircularProgressIndicator()),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.hasFilters});

  final bool hasFilters;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 56),
      child: Column(
        children: [
          Icon(
            Icons.people_outline,
            size: 48,
            color: theme.colorScheme.onSurfaceVariant,
          ),

          const SizedBox(height: 16),

          Text(
            hasFilters ? 'No matching users' : 'No users found',
            style: theme.textTheme.titleMedium,
          ),

          const SizedBox(height: 8),

          Text(
            hasFilters
                ? 'Try adjusting your search or filters.'
                : 'No user accounts were returned by the server.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _FailureState extends StatelessWidget {
  const _FailureState({required this.failure, required this.onRetry});

  final AdministrationFailure? failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final message = switch (failure) {
      AdministrationFailure.unavailable => 'Unable to connect to the server.',
      _ => 'Unable to load user accounts.',
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 56),
      child: Column(
        children: [
          const Icon(Icons.error_outline, size: 42),

          const SizedBox(height: 16),

          Text(message, textAlign: TextAlign.center),

          const SizedBox(height: 16),

          FilledButton.tonal(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _AccessDeniedState extends StatelessWidget {
  const _AccessDeniedState({required this.phase});

  final UserManagementPhase phase;

  @override
  Widget build(BuildContext context) {
    final message = phase == UserManagementPhase.unauthorized
        ? 'Your session is no longer authorized to access user management.'
        : 'You no longer have permission to manage users.';

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.admin_panel_settings_outlined, size: 44),

            const SizedBox(height: 16),

            Text(message, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
