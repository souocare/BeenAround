import 'package:beenaround/features/administration/domain/instance_settings_draft.dart';
import 'package:beenaround/features/administration/presentation/widgets/instance_settings/instance_identity_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const nameKey = Key('instance-settings-name');
  const descriptionKey = Key('instance-settings-description');

  const defaultDraft = InstanceSettingsDraft(
    instanceName: 'BeenAround',
    instanceDescription: 'Our travel history.',
    allowPublicRegistration: false,
  );

  late TextEditingController nameController;
  late TextEditingController descriptionController;

  setUp(() {
    nameController = TextEditingController();
    descriptionController = TextEditingController();
  });

  tearDown(() {
    nameController.dispose();
    descriptionController.dispose();
  });

  Future<void> pumpSection(
    WidgetTester tester, {
    InstanceSettingsDraft draft = defaultDraft,
    bool enabled = true,
    ValueChanged<String>? onNameChanged,
    ValueChanged<String>? onDescriptionChanged,
  }) async {
    nameController.text = draft.instanceName;
    descriptionController.text = draft.instanceDescription;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: InstanceIdentitySection(
              draft: draft,
              nameController: nameController,
              descriptionController: descriptionController,
              enabled: enabled,
              onNameChanged: onNameChanged ?? (_) {},
              onDescriptionChanged: onDescriptionChanged ?? (_) {},
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('renders the current instance identity', (tester) async {
    await pumpSection(tester);

    expect(find.text('INSTANCE IDENTITY'), findsOneWidget);
    expect(find.text('Instance name *'), findsOneWidget);
    expect(find.text('Description (optional)'), findsOneWidget);

    final nameField = tester.widget<TextField>(find.byKey(nameKey));

    final descriptionField = tester.widget<TextField>(
      find.byKey(descriptionKey),
    );

    expect(nameField.controller!.text, 'BeenAround');
    expect(descriptionField.controller!.text, 'Our travel history.');
  });

  testWidgets('explains that instance identity is public', (tester) async {
    await pumpSection(tester);

    expect(find.textContaining('publicly visible'), findsOneWidget);
  });

  testWidgets('displays normalized character counts while editing', (
    tester,
  ) async {
    await pumpSection(
      tester,
      draft: defaultDraft.copyWith(
        instanceName: '  BeenAround  ',
        instanceDescription: '  Travel  ',
      ),
    );

    expect(find.text('10 / 100'), findsNothing);
    expect(find.text('6 / 500'), findsNothing);

    await tester.tap(find.byKey(nameKey));
    await tester.pumpAndSettle();

    expect(find.text('10 / 100'), findsOneWidget);
    expect(find.text('6 / 500'), findsNothing);

    await tester.tap(find.byKey(descriptionKey));
    await tester.pumpAndSettle();

    expect(find.text('10 / 100'), findsNothing);
    expect(find.text('6 / 500'), findsOneWidget);
  });

  testWidgets('counts Unicode code points instead of UTF-16 units', (
    tester,
  ) async {
    await pumpSection(
      tester,
      draft: defaultDraft.copyWith(
        instanceName: '🌍',
        instanceDescription: '🌍✈️',
      ),
    );

    await tester.tap(find.byKey(nameKey));
    await tester.pumpAndSettle();

    expect(find.text('1 / 100'), findsOneWidget);

    await tester.tap(find.byKey(descriptionKey));
    await tester.pumpAndSettle();

    expect(find.text('3 / 500'), findsOneWidget);
  });

  testWidgets('counts an absent description as zero', (tester) async {
    await pumpSection(
      tester,
      draft: defaultDraft.copyWith(instanceDescription: '   '),
    );

    await tester.tap(find.byKey(descriptionKey));
    await tester.pumpAndSettle();

    expect(find.text('0 / 500'), findsOneWidget);
  });

  testWidgets('displays the domain name validation error', (tester) async {
    final draft = defaultDraft.copyWith(instanceName: '');

    await pumpSection(tester, draft: draft);

    expect(find.text(draft.nameError!), findsOneWidget);
  });

  testWidgets('displays the domain description validation error', (
    tester,
  ) async {
    final draft = defaultDraft.copyWith(
      instanceDescription: List.filled(501, 'a').join(),
    );

    await pumpSection(tester, draft: draft);

    expect(find.text(draft.descriptionError!), findsOneWidget);
    expect(find.text('501 / 500'), findsOneWidget);
  });

  testWidgets('forwards name changes to the parent', (tester) async {
    String? changedName;

    await pumpSection(tester, onNameChanged: (value) => changedName = value);

    await tester.enterText(find.byKey(nameKey), 'Travel Together');

    expect(changedName, 'Travel Together');
  });

  testWidgets('forwards description changes to the parent', (tester) async {
    String? changedDescription;

    await pumpSection(
      tester,
      onDescriptionChanged: (value) {
        changedDescription = value;
      },
    );

    await tester.enterText(find.byKey(descriptionKey), 'A new description.');

    expect(changedDescription, 'A new description.');
  });

  testWidgets('disables both fields when editing is unavailable', (
    tester,
  ) async {
    await pumpSection(tester, enabled: false);

    final nameField = tester.widget<TextField>(find.byKey(nameKey));

    final descriptionField = tester.widget<TextField>(
      find.byKey(descriptionKey),
    );

    expect(nameField.enabled, isFalse);
    expect(descriptionField.enabled, isFalse);
  });

  testWidgets('does not impose a conflicting input length limit', (
    tester,
  ) async {
    await pumpSection(tester);

    final nameField = tester.widget<TextField>(find.byKey(nameKey));

    final descriptionField = tester.widget<TextField>(
      find.byKey(descriptionKey),
    );

    expect(nameField.maxLength, isNull);
    expect(descriptionField.maxLength, isNull);
  });

  testWidgets('uses a single-line name and multiline description', (
    tester,
  ) async {
    await pumpSection(tester);

    final nameField = tester.widget<TextField>(find.byKey(nameKey));

    final descriptionField = tester.widget<TextField>(
      find.byKey(descriptionKey),
    );

    expect(nameField.maxLines, 1);
    expect(descriptionField.minLines, 2);
    expect(descriptionField.maxLines, greaterThan(1));
  });
}
