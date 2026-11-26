import 'package:beenaround/core/presentation/widgets/adaptive_settings_dropdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders a settings dropdown', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdaptiveSettingsDropdown<String>(
            value: 'Asia',
            options: const [
              AdaptiveSettingsOption(value: 'Asia', label: 'Asia'),
              AdaptiveSettingsOption(value: 'Europe', label: 'Europe'),
            ],
            onChanged: (_) {},
          ),
        ),
      ),
    );

    expect(find.byType(AdaptiveSettingsDropdown<String>), findsOneWidget);
  });

  testWidgets('supports disabled state', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AdaptiveSettingsDropdown<String>(
            value: 'Asia',
            options: [
              AdaptiveSettingsOption(value: 'Asia', label: 'Asia'),
              AdaptiveSettingsOption(value: 'Europe', label: 'Europe'),
            ],
            onChanged: null,
          ),
        ),
      ),
    );

    expect(find.byType(AdaptiveSettingsDropdown<String>), findsOneWidget);
  });
}
