import 'package:flutter/material.dart';

import '../../../../../app/theme/app_tokens.dart';
import '../../../domain/instance_settings_draft.dart';
import '../../../domain/instance_settings_validator.dart';
import 'instance_settings_group.dart';
import 'instance_settings_section.dart';

/// Editable public identity of a BeenAround installation.
///
/// Controllers are owned by the parent page. Validation and normalized
/// character counts are derived from the current domain draft.
class InstanceIdentitySection extends StatelessWidget {
  const InstanceIdentitySection({
    super.key,
    required this.draft,
    required this.nameController,
    required this.descriptionController,
    required this.enabled,
    required this.onNameChanged,
    required this.onDescriptionChanged,
  });

  final InstanceSettingsDraft draft;

  final TextEditingController nameController;
  final TextEditingController descriptionController;

  final bool enabled;

  final ValueChanged<String> onNameChanged;
  final ValueChanged<String> onDescriptionChanged;

  @override
  Widget build(BuildContext context) {
    return InstanceSettingsSection(
      title: 'Instance identity',
      description:
          'The instance name and description are publicly visible, '
          'including to visitors who are not signed in.',
      child: InstanceSettingsGroup(
        children: [
          _IdentityField(
            fieldKey: const Key('instance-settings-name'),
            label: 'Instance name *',
            hint: 'BeenAround',
            controller: nameController,
            enabled: enabled,
            onChanged: onNameChanged,
            errorText: draft.nameError,
            characterCount: draft.normalizedName.runes.length,
            maximumLength: InstanceSettingsValidator.maxNameLength,
          ),

          _IdentityField(
            fieldKey: const Key('instance-settings-description'),
            label: 'Description (optional)',
            hint: 'Tell visitors about your instance.',
            controller: descriptionController,
            enabled: enabled,
            onChanged: onDescriptionChanged,
            errorText: draft.descriptionError,
            characterCount: draft.normalizedDescription?.runes.length ?? 0,
            maximumLength: InstanceSettingsValidator.maxDescriptionLength,
            multiline: true,
          ),
        ],
      ),
    );
  }
}

/// A borderless settings field with a persistent label.
///
/// Character counts are shown while editing, near the limit,
/// or when validation fails.
class _IdentityField extends StatefulWidget {
  const _IdentityField({
    required this.fieldKey,
    required this.label,
    required this.hint,
    required this.controller,
    required this.enabled,
    required this.onChanged,
    required this.errorText,
    required this.characterCount,
    required this.maximumLength,
    this.multiline = false,
  });

  final Key fieldKey;
  final String label;
  final String hint;

  final TextEditingController controller;

  final bool enabled;
  final ValueChanged<String> onChanged;

  final String? errorText;

  final int characterCount;
  final int maximumLength;

  final bool multiline;

  @override
  State<_IdentityField> createState() => _IdentityFieldState();
}

class _IdentityFieldState extends State<_IdentityField> {
  final _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();

    _focusNode.addListener(_handleFocusChanged);
  }

  void _handleFocusChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChanged);
    _focusNode.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final showCounter =
        _focusNode.hasFocus ||
        widget.characterCount >= widget.maximumLength * 0.9 ||
        widget.errorText != null;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: widget.fieldKey,
            controller: widget.controller,
            focusNode: _focusNode,
            enabled: widget.enabled,
            onChanged: widget.onChanged,
            keyboardType: widget.multiline
                ? TextInputType.multiline
                : TextInputType.text,
            textInputAction: widget.multiline
                ? TextInputAction.newline
                : TextInputAction.next,
            textCapitalization: TextCapitalization.sentences,
            minLines: widget.multiline ? 2 : 1,
            maxLines: widget.multiline ? 6 : 1,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: widget.enabled
                  ? colors.onSurface
                  : colors.onSurfaceVariant,
            ),
            decoration: InputDecoration(
              labelText: widget.label,
              floatingLabelBehavior: FloatingLabelBehavior.always,
              floatingLabelStyle: theme.textTheme.labelMedium?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
              hintText: widget.hint,
              hintStyle: theme.textTheme.bodyLarge?.copyWith(
                color: colors.onSurfaceVariant,
              ),
              alignLabelWithHint: true,
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                vertical: AppSpacing.sm,
              ),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              errorBorder: InputBorder.none,
              focusedErrorBorder: InputBorder.none,
              errorText: widget.errorText,
              errorMaxLines: 3,
            ),
          ),

          if (showCounter)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                '${widget.characterCount} / ${widget.maximumLength}',
                textAlign: TextAlign.end,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: widget.characterCount > widget.maximumLength
                      ? colors.error
                      : colors.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
