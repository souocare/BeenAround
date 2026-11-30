import 'package:beenaround/features/administration/presentation/widgets/instance_settings/instance_registration_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const switchKey = Key('instance-settings-public-registration');

  Future<void> pumpSection(
    WidgetTester tester, {
    bool allowPublicRegistration = false,
    bool enabled = true,
    ValueChanged<bool>? onChanged,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: InstanceRegistrationSection(
              allowPublicRegistration: allowPublicRegistration,
              enabled: enabled,
              onChanged: onChanged ?? (_) {},
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('renders the account registration section', (tester) async {
    await pumpSection(tester);

    expect(find.text('ACCOUNT REGISTRATION'), findsOneWidget);

    expect(find.text('Allow public registration'), findsOneWidget);
  });

  for (final value in [false, true]) {
    testWidgets('renders registration policy $value', (tester) async {
      await pumpSection(tester, allowPublicRegistration: value);

      final tile = tester.widget<SwitchListTile>(find.byKey(switchKey));

      expect(tile.value, value);
    });

    testWidgets('forwards registration policy change from $value', (
      tester,
    ) async {
      bool? changedValue;

      await pumpSection(
        tester,
        allowPublicRegistration: value,
        onChanged: (updated) => changedValue = updated,
      );

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(changedValue, !value);
    });
  }

  testWidgets('disables the switch when editing is unavailable', (
    tester,
  ) async {
    var calls = 0;

    await pumpSection(tester, enabled: false, onChanged: (_) => calls++);

    final tile = tester.widget<SwitchListTile>(find.byKey(switchKey));

    expect(tile.onChanged, isNull);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(calls, 0);
  });

  testWidgets('explains public account privileges', (tester) async {
    await pumpSection(tester);

    expect(
      find.textContaining('do not receive administrator privileges'),
      findsOneWidget,
    );
  });

  testWidgets('explains that administrative creation remains available', (
    tester,
  ) async {
    await pumpSection(tester);

    expect(
      find.textContaining(
        'Administrators can always create accounts through User Management.',
      ),
      findsOneWidget,
    );
  });
}
