import 'package:beenaround/features/administration/presentation/widgets/instance_settings/instance_settings_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const saveKey = Key('instance-settings-save');
  const discardKey = Key('instance-settings-discard');

  Future<void> pumpActions(
    WidgetTester tester, {
    bool canSave = true,
    bool canDiscard = true,
    bool isSaving = false,
    double width = 400,
    double textScale = 1,
    VoidCallback? onSave,
    VoidCallback? onDiscard,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
              child: SizedBox(
                width: width,
                child: InstanceSettingsActions(
                  canSave: canSave,
                  canDiscard: canDiscard,
                  isSaving: isSaving,
                  onSave: onSave ?? () {},
                  onDiscard: onDiscard ?? () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('renders save and discard actions', (tester) async {
    await pumpActions(tester);

    expect(find.text('Save changes'), findsOneWidget);
    expect(find.text('Discard changes'), findsOneWidget);
  });

  for (final canSave in [false, true]) {
    for (final canDiscard in [false, true]) {
      testWidgets('respects canSave=$canSave and canDiscard=$canDiscard', (
        tester,
      ) async {
        await pumpActions(tester, canSave: canSave, canDiscard: canDiscard);

        final save = tester.widget<FilledButton>(find.byKey(saveKey));

        final discard = tester.widget<TextButton>(find.byKey(discardKey));

        expect(save.onPressed != null, canSave);
        expect(discard.onPressed != null, canDiscard);
      });
    }
  }

  testWidgets('forwards save actions to the parent', (tester) async {
    var calls = 0;

    await pumpActions(tester, onSave: () => calls++);

    await tester.tap(find.byKey(saveKey));

    expect(calls, 1);
  });

  testWidgets('forwards discard actions to the parent', (tester) async {
    var calls = 0;

    await pumpActions(tester, onDiscard: () => calls++);

    await tester.tap(find.byKey(discardKey));

    expect(calls, 1);
  });

  testWidgets('disables both actions while saving', (tester) async {
    await pumpActions(tester, isSaving: true);

    final save = tester.widget<FilledButton>(find.byKey(saveKey));

    final discard = tester.widget<TextButton>(find.byKey(discardKey));

    expect(save.onPressed, isNull);
    expect(discard.onPressed, isNull);
  });

  testWidgets('displays saving progress', (tester) async {
    await pumpActions(tester, isSaving: true);

    expect(find.text('Saving...'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    expect(find.text('Save changes'), findsNothing);
  });

  testWidgets('stacks actions even when horizontal space is available', (
    tester,
  ) async {
    await pumpActions(tester, width: 400);

    final save = tester.getCenter(find.byKey(saveKey));
    final discard = tester.getCenter(find.byKey(discardKey));

    expect(save.dy, lessThan(discard.dy));
    expect(save.dx, closeTo(discard.dx, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('stacks actions on narrow screens', (tester) async {
    await pumpActions(tester, width: 280);

    final save = tester.getCenter(find.byKey(saveKey));
    final discard = tester.getCenter(find.byKey(discardKey));

    expect(save.dy, lessThan(discard.dy));
    expect(save.dx, closeTo(discard.dx, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('stacks actions when accessibility text is enlarged', (
    tester,
  ) async {
    await pumpActions(tester, width: 400, textScale: 2);

    final save = tester.getCenter(find.byKey(saveKey));
    final discard = tester.getCenter(find.byKey(discardKey));

    expect(save.dy, lessThan(discard.dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('saving progress fits a narrow layout', (tester) async {
    await pumpActions(tester, width: 280, textScale: 2, isSaving: true);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    expect(tester.takeException(), isNull);
  });
}
