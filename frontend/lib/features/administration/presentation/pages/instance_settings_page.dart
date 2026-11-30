import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/theme/app_tokens.dart';
import '../../../../app/widgets/adaptive_confirmation_dialog.dart';
import '../../application/instance_settings_cubit.dart';
import '../../application/instance_settings_state.dart';
import '../../domain/administration_failure.dart';
import '../../domain/instance_settings_failure.dart';
import '../widgets/instance_settings/instance_identity_section.dart';
import '../widgets/instance_settings/instance_registration_section.dart';
import '../widgets/instance_settings/instance_settings_actions.dart';
import '../widgets/instance_settings/instance_settings_metadata.dart';
import '../widgets/instance_settings/instance_settings_notice.dart';

/// Administrative editor for persistent instance configuration.
///
/// The Cubit owns the confirmed snapshot and editable draft.
/// This page owns presentation state and confirmation workflows.
class InstanceSettingsPage extends StatelessWidget {
  const InstanceSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<InstanceSettingsCubit, InstanceSettingsState>(
      builder: (context, state) {
        if (state.hasSettings && !state.isAccessDenied) {
          return ScaffoldMessenger(
            child: _InstanceSettingsEditor(state: state),
          );
        }

        return Scaffold(
          appBar: AppBar(title: const Text('Instance Settings')),
          body: SafeArea(child: _buildBody(context, state)),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context, InstanceSettingsState state) {
    switch (state.phase) {
      case InstanceSettingsPhase.initial:
      case InstanceSettingsPhase.loading:
        return const Center(
          child: CircularProgressIndicator(
            semanticsLabel: 'Loading instance settings',
          ),
        );

      case InstanceSettingsPhase.unauthorized:
        return const _InstanceSettingsUnavailable(
          icon: Icons.lock_outline,
          title: 'Session no longer authorized',
          message:
              'Your session is no longer authorized to '
              'access instance settings.',
        );

      case InstanceSettingsPhase.forbidden:
        return const _InstanceSettingsUnavailable(
          icon: Icons.admin_panel_settings_outlined,
          title: 'Access denied',
          message:
              'You no longer have permission to manage '
              'this instance.',
        );

      case InstanceSettingsPhase.loadFailure:
        return _InstanceSettingsUnavailable(
          title: 'Unable to load instance settings',
          message:
              state.administrationFailure == AdministrationFailure.unavailable
              ? 'Unable to connect to the server. Please try again.'
              : 'The instance configuration could not be retrieved.',
          onRetry: () {
            context.read<InstanceSettingsCubit>().loadSettings();
          },
        );

      case InstanceSettingsPhase.ready:
      case InstanceSettingsPhase.saving:
      case InstanceSettingsPhase.saveFailure:
        return const _InstanceSettingsUnavailable(
          title: 'Instance settings unavailable',
          message: 'The instance configuration is unavailable.',
        );
    }
  }
}

/// Owns the text controllers only while administrative data is available.
///
/// Removing the confirmed configuration also removes this editor,
/// preventing controllers from retaining data across sessions.
class _InstanceSettingsEditor extends StatefulWidget {
  const _InstanceSettingsEditor({required this.state});

  final InstanceSettingsState state;

  @override
  State<_InstanceSettingsEditor> createState() =>
      _InstanceSettingsEditorState();
}

class _InstanceSettingsEditorState extends State<_InstanceSettingsEditor> {
  static const _maximumContentWidth = 640.0;
  static const _horizontalPadding = 20.0;
  static const _minimumPinnedActionsHeight = 420.0;
  static const _minimumPinnedFailureActionsHeight = 540.0;

  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;

  final _confirmationController = AdaptiveConfirmationController();

  bool _confirmationInProgress = false;

  /// Temporarily permits navigation after explicit confirmation.
  bool _allowPop = false;

  @override
  void initState() {
    super.initState();

    final draft = widget.state.draft!;

    _nameController = TextEditingController(text: draft.instanceName);

    _descriptionController = TextEditingController(
      text: draft.instanceDescription,
    );
  }

  @override
  void didUpdateWidget(covariant _InstanceSettingsEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A confirmation belongs to the exact snapshot and draft
    // that were presented when the workflow started.
    //
    // If either changes externally, the confirmation is obsolete.
    if (_confirmationInProgress &&
        (!identical(oldWidget.state.settings, widget.state.settings) ||
            !identical(oldWidget.state.draft, widget.state.draft))) {
      _scheduleConfirmationDismissal();
    }

    final draft = widget.state.draft!;

    _synchronizeController(_nameController, draft.instanceName);

    _synchronizeController(_descriptionController, draft.instanceDescription);
  }

  /// Avoids replacing the editing value during ordinary user input.
  ///
  /// External changes, including confirmed saves and discarded drafts,
  /// replace the controller value and reset obsolete composition.
  void _synchronizeController(TextEditingController controller, String value) {
    if (controller.text == value) {
      return;
    }

    controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  void _scheduleConfirmationDismissal() {
    if (!_confirmationController.isOpen) {
      return;
    }

    final controller = _confirmationController;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      controller.dismiss();
    });
  }

  @override
  void dispose() {
    // Navigator mutations must not run while the widget tree
    // is being finalized.
    _scheduleConfirmationDismissal();

    _nameController.dispose();
    _descriptionController.dispose();

    super.dispose();
  }

  bool _isCurrentRoute() {
    return mounted && ModalRoute.of(context)?.isCurrent == true;
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String confirmLabel,
    required String cancelLabel,
    required String keyPrefix,
    bool isDestructive = false,
    CupertinoConfirmationStyle cupertinoStyle =
        CupertinoConfirmationStyle.standard,
  }) async {
    if (!mounted || _confirmationInProgress || _confirmationController.isOpen) {
      return false;
    }

    setState(() {
      _confirmationInProgress = true;
    });

    try {
      return await showAdaptiveConfirmationDialog(
        context,
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        isDestructive: isDestructive,
        cupertinoStyle: cupertinoStyle,
        dialogKey: Key('$keyPrefix-dialog'),
        confirmButtonKey: Key('$keyPrefix-confirm'),
        cancelButtonKey: Key('$keyPrefix-cancel'),
        controller: _confirmationController,
      );
    } finally {
      if (mounted) {
        setState(() {
          _confirmationInProgress = false;
        });
      }
    }
  }

  Future<void> _save() async {
    if (_confirmationInProgress || !_isCurrentRoute()) {
      return;
    }

    final cubit = context.read<InstanceSettingsCubit>();
    final initialState = cubit.state;

    if (!initialState.canSave) {
      return;
    }

    FocusScope.of(context).unfocus();

    var confirmedRegistration = false;

    if (initialState.requiresRegistrationConfirmation) {
      confirmedRegistration = await _confirm(
        title: 'Enable public registration?',
        message:
            'Anyone who can access this instance will be able '
            'to create their own account. New accounts will not '
            'receive administrator privileges.',
        confirmLabel: 'Enable and save',
        cancelLabel: 'Cancel',
        keyPrefix: 'instance-settings-enable-registration',
        cupertinoStyle: CupertinoConfirmationStyle.neutralConfirmation,
      );

      if (!confirmedRegistration || !_isCurrentRoute()) {
        return;
      }

      // Confirmation applies only to the draft and snapshot that
      // were presented when the dialog was opened.
      if (cubit.isClosed ||
          !identical(cubit.state.settings, initialState.settings) ||
          !identical(cubit.state.draft, initialState.draft) ||
          !cubit.state.canSave) {
        return;
      }
    }

    final saved = await cubit.saveChanges(
      confirmPublicRegistration: confirmedRegistration,
    );

    if (!saved ||
        !_isCurrentRoute() ||
        cubit.isClosed ||
        !cubit.state.isReady ||
        !cubit.state.hasSettings) {
      return;
    }

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Instance settings saved.')));
  }

  Future<void> _discard() async {
    if (_confirmationInProgress || !_isCurrentRoute()) {
      return;
    }

    final cubit = context.read<InstanceSettingsCubit>();
    final initialState = cubit.state;

    if (!initialState.canDiscard) {
      return;
    }

    FocusScope.of(context).unfocus();

    final confirmed = await _confirmDiscard(leavingPage: false);

    if (!confirmed ||
        !_isCurrentRoute() ||
        cubit.isClosed ||
        !cubit.state.canDiscard ||
        !identical(cubit.state.settings, initialState.settings) ||
        !identical(cubit.state.draft, initialState.draft)) {
      return;
    }

    cubit.discardChanges();
  }

  Future<bool> _confirmDiscard({required bool leavingPage}) {
    return _confirm(
      title: 'Discard unsaved changes?',
      message: leavingPage
          ? 'Your unsaved changes will be lost if you leave this page.'
          : 'Your changes will be replaced by the last saved configuration.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
      keyPrefix: leavingPage
          ? 'instance-settings-leave'
          : 'instance-settings-discard',
      isDestructive: true,
    );
  }

  Future<void> _requestLeave() async {
    if (_confirmationInProgress || !_isCurrentRoute()) {
      return;
    }

    final cubit = context.read<InstanceSettingsCubit>();
    final initialState = cubit.state;

    if (initialState.isSaving) {
      return;
    }

    if (initialState.hasChanges) {
      FocusScope.of(context).unfocus();

      final confirmed = await _confirmDiscard(leavingPage: true);

      if (!confirmed ||
          !_isCurrentRoute() ||
          cubit.isClosed ||
          cubit.state.isSaving ||
          !identical(cubit.state.settings, initialState.settings) ||
          !identical(cubit.state.draft, initialState.draft)) {
        return;
      }
    }

    if (!_isCurrentRoute() || cubit.isClosed || cubit.state.isSaving) {
      return;
    }

    setState(() {
      _allowPop = true;
    });

    // PopScope must rebuild before the confirmed navigation.
    await WidgetsBinding.instance.endOfFrame;

    if (!_isCurrentRoute() || cubit.isClosed || cubit.state.isSaving) {
      if (mounted) {
        setState(() {
          _allowPop = false;
        });
      }

      return;
    }

    final popped = await Navigator.of(context).maybePop();

    if (mounted && !popped) {
      setState(() {
        _allowPop = false;
      });
    }
  }

  String _saveFailureMessage(InstanceSettingsState state) {
    if (state.settingsFailure == InstanceSettingsFailure.validation) {
      return 'The server rejected the submitted configuration. '
          'Please review your changes.';
    }

    if (state.administrationFailure == AdministrationFailure.unavailable) {
      return 'Unable to confirm the update with the server. '
          'Your edits have been preserved.';
    }

    return 'The update could not be confirmed. '
        'Your edits have been preserved.';
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;

    final cubit = context.read<InstanceSettingsCubit>();

    final canEdit = state.canEdit && !_confirmationInProgress && !_allowPop;

    final canNavigateBack =
        !state.isSaving &&
        !_confirmationInProgress &&
        (_allowPop || !state.hasChanges);

    return PopScope<void>(
      canPop: canNavigateBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_allowPop) {
          _requestLeave();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Instance Settings'),
          leading: IconButton(
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            icon: const BackButtonIcon(),
            onPressed: state.isSaving || _confirmationInProgress || _allowPop
                ? null
                : _requestLeave,
          ),
          automaticallyImplyLeading: false,
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;

              final minimumHeight = state.hasSaveFailure
                  ? _minimumPinnedFailureActionsHeight
                  : _minimumPinnedActionsHeight;

              final usePinnedActions =
                  constraints.maxHeight >= minimumHeight * textScale;

              final form = _buildForm(
                state: state,
                cubit: cubit,
                canEdit: canEdit,
              );

              final actions = _buildActionArea(
                context,
                state,
                constrainNotice: usePinnedActions,
              );

              return Column(
                children: [
                  Expanded(
                    child: ListView(
                      key: const Key('instance-settings-scroll-area'),
                      children: [form, if (!usePinnedActions) actions],
                    ),
                  ),
                  if (usePinnedActions) actions,
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildForm({
    required InstanceSettingsState state,
    required InstanceSettingsCubit cubit,
    required bool canEdit,
  }) {
    final settings = state.settings!;
    final draft = state.draft!;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: _horizontalPadding,
        vertical: AppSpacing.xl,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _maximumContentWidth),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InstanceIdentitySection(
                  draft: draft,
                  nameController: _nameController,
                  descriptionController: _descriptionController,
                  enabled: canEdit,
                  onNameChanged: cubit.updateName,
                  onDescriptionChanged: cubit.updateDescription,
                ),

                const SizedBox(height: AppSpacing.xl),

                InstanceRegistrationSection(
                  allowPublicRegistration: draft.allowPublicRegistration,
                  enabled: canEdit,
                  onChanged: cubit.updatePublicRegistration,
                ),

                const SizedBox(height: AppSpacing.xl),

                InstanceSettingsMetadata(settings: settings),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionArea(
    BuildContext context,
    InstanceSettingsState state, {
    required bool constrainNotice,
  }) {
    final theme = Theme.of(context);

    final actionsEnabled = !_confirmationInProgress && !_allowPop;

    final notice = InstanceSettingsNotice(
      key: const Key('instance-settings-save-failure'),
      title: 'Unable to save changes',
      message: _saveFailureMessage(state),
    );

    return Material(
      color: theme.scaffoldBackgroundColor,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: _horizontalPadding,
              vertical: AppSpacing.md,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: _maximumContentWidth,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (state.hasSaveFailure) ...[
                      if (constrainNotice)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 120),
                          child: SingleChildScrollView(
                            primary: false,
                            child: notice,
                          ),
                        )
                      else
                        notice,

                      const SizedBox(height: AppSpacing.md),
                    ],

                    InstanceSettingsActions(
                      canSave: state.canSave && actionsEnabled,
                      canDiscard: state.canDiscard && actionsEnabled,
                      isSaving: state.isSaving,
                      onSave: _save,
                      onDiscard: _discard,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-page loading failure or access denial.
///
/// No editable administrative configuration is retained here.
class _InstanceSettingsUnavailable extends StatelessWidget {
  const _InstanceSettingsUnavailable({
    required this.title,
    required this.message,
    this.icon = Icons.error_outline,
    this.onRetry,
  });

  final String title;
  final String message;
  final IconData icon;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 512),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 40, color: colors.onSurfaceVariant),

              const SizedBox(height: AppSpacing.lg),

              Semantics(
                header: true,
                child: Text(
                  title,
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
              ),

              const SizedBox(height: AppSpacing.sm),

              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),

              if (onRetry != null) ...[
                const SizedBox(height: AppSpacing.xl),

                FilledButton.tonal(
                  key: const Key('instance-settings-retry'),
                  onPressed: onRetry,
                  child: const Text('Retry'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
