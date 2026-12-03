import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class AdaptiveSettingsOption<T> {
  const AdaptiveSettingsOption({required this.value, required this.label});

  final T value;
  final String label;
}

class AdaptiveSettingsDropdown<T> extends StatelessWidget {
  const AdaptiveSettingsDropdown({
    required this.value,
    required this.options,
    required this.onChanged,
    this.semanticLabel,
    super.key,
  });

  final T value;
  final List<AdaptiveSettingsOption<T>> options;
  final ValueChanged<T>? onChanged;
  final String? semanticLabel;

  bool get _useNativeControl =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Widget build(BuildContext context) {
    assert(options.isNotEmpty);

    assert(
      options.any((option) => option.value == value),
      'The selected value must exist in options.',
    );

    if (_useNativeControl) {
      return CNPopUpButton<T>(
        value: value,
        semanticLabel: semanticLabel,
        items: [
          for (final option in options)
            CNPopUpButtonItem<T>(value: option.value, label: option.label),
        ],
        onChanged: onChanged,
      );
    }

    return Semantics(
      label: semanticLabel,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isDense: true,
          borderRadius: BorderRadius.circular(12),
          items: [
            for (final option in options)
              DropdownMenuItem<T>(
                value: option.value,
                child: Text(option.label),
              ),
          ],
          onChanged: onChanged == null
              ? null
              : (selectedValue) {
                  if (selectedValue != null) {
                    onChanged?.call(selectedValue);
                  }
                },
        ),
      ),
    );
  }
}
