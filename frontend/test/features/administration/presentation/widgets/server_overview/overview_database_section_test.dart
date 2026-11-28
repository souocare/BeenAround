import 'package:beenaround/features/administration/domain/admin_overview.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_database_section.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_information_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../fixtures/admin_overview_fixture.dart';
import 'overview_section_test_helper.dart';

void main() {
  AdminDatabaseOverview createDatabase({
    String engine = 'sqlite',
    int? sizeBytes = 51650560,
    AdminMigrationStatus status = AdminMigrationStatus.upToDate,
    List<String>? currentRevisions = const ['b708dc362b9d'],
    List<String>? expectedRevisions = const ['b708dc362b9d'],
  }) {
    return AdminDatabaseOverview(
      engine: engine,
      sizeBytes: sizeBytes,
      migrations: AdminMigrationOverview(
        status: status,
        currentRevisions: currentRevisions,
        expectedRevisions: expectedRevisions,
      ),
    );
  }

  Future<void> pumpDatabase(
    WidgetTester tester, {
    AdminDatabaseOverview? database,
    double width = 600,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) {
    return pumpOverviewSection(
      tester,
      width: width,
      textScale: textScale,
      brightness: brightness,
      child: OverviewDatabaseSection(
        database: database ?? createAdminOverview().database,
      ),
    );
  }

  OverviewInformationRow readRow(WidgetTester tester, String label) {
    return tester.widget<OverviewInformationRow>(
      find.byWidgetPredicate(
        (widget) => widget is OverviewInformationRow && widget.label == label,
      ),
    );
  }

  testWidgets('renders database section and all information rows', (
    tester,
  ) async {
    await pumpDatabase(tester);

    expect(find.text('DATABASE'), findsOneWidget);
    expect(find.byType(OverviewInformationCard), findsOneWidget);
    expect(find.byType(OverviewInformationRow), findsNWidgets(4));

    expect(find.text('Database Engine'), findsOneWidget);
    expect(find.text('Database Size'), findsOneWidget);
    expect(find.text('Current Revisions'), findsOneWidget);
    expect(find.text('Expected Revisions'), findsOneWidget);
  });

  testWidgets('renders the SQLite engine name', (tester) async {
    await pumpDatabase(tester);

    expect(find.text('SQLite'), findsOneWidget);
  });

  testWidgets('formats database size using binary units', (tester) async {
    await pumpDatabase(tester);

    expect(find.text('49.26 MiB'), findsOneWidget);
  });

  testWidgets('explains the SQLite database size scope', (tester) async {
    await pumpDatabase(tester);

    expect(
      find.text(
        'Database size refers to the main SQLite file, '
        'excluding WAL and SHM files.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('preserves an unrecognized database engine', (tester) async {
    await pumpDatabase(tester, database: createDatabase(engine: 'postgresql'));

    expect(find.text('postgresql'), findsOneWidget);

    expect(
      find.text('Reported database storage and migration information.'),
      findsOneWidget,
    );

    expect(find.textContaining('WAL'), findsNothing);
  });

  testWidgets('renders an unknown database engine as unavailable', (
    tester,
  ) async {
    await pumpDatabase(tester, database: createDatabase(engine: 'unknown'));

    expect(readRow(tester, 'Database Engine').value, 'Unavailable');
  });

  testWidgets('preserves an unavailable database size', (tester) async {
    await pumpDatabase(tester, database: createDatabase(sizeBytes: null));

    expect(readRow(tester, 'Database Size').value, 'Unavailable');

    expect(find.text('0 B'), findsNothing);
  });

  testWidgets('preserves a valid zero database size', (tester) async {
    await pumpDatabase(tester, database: createDatabase(sizeBytes: 0));

    expect(find.text('0 B'), findsOneWidget);
    expect(find.text('Unavailable'), findsNothing);
  });

  testWidgets('renders both current and expected revisions', (tester) async {
    await pumpDatabase(
      tester,
      database: createDatabase(
        status: AdminMigrationStatus.behind,
        currentRevisions: const ['revision-a'],
        expectedRevisions: const ['revision-b'],
      ),
    );

    expect(readRow(tester, 'Current Revisions').value, 'revision-a');

    expect(readRow(tester, 'Expected Revisions').value, 'revision-b');

    expect(find.byType(SelectableText), findsNWidgets(2));
  });

  testWidgets('renders all revision identifiers without reordering', (
    tester,
  ) async {
    await pumpDatabase(
      tester,
      database: createDatabase(
        currentRevisions: const ['revision-c', 'revision-a', 'revision-b'],
        expectedRevisions: const ['revision-d', 'revision-e'],
      ),
    );

    expect(
      readRow(tester, 'Current Revisions').value,
      'revision-c\nrevision-a\nrevision-b',
    );

    expect(
      readRow(tester, 'Expected Revisions').value,
      'revision-d\nrevision-e',
    );

    final selectableValues = tester
        .widgetList<SelectableText>(find.byType(SelectableText))
        .map((widget) => widget.data);

    expect(
      selectableValues,
      containsAll([
        'revision-c\nrevision-a\nrevision-b',
        'revision-d\nrevision-e',
      ]),
    );
  });

  testWidgets('distinguishes empty and unavailable revision lists', (
    tester,
  ) async {
    await pumpDatabase(
      tester,
      database: createDatabase(
        status: AdminMigrationStatus.unknown,
        currentRevisions: const [],
        expectedRevisions: null,
      ),
    );

    expect(readRow(tester, 'Current Revisions').value, 'None');

    expect(readRow(tester, 'Expected Revisions').value, 'Unavailable');

    expect(find.byType(SelectableText), findsNothing);
  });

  testWidgets('renders both unavailable revision lists', (tester) async {
    await pumpDatabase(
      tester,
      database: createDatabase(
        status: AdminMigrationStatus.unknown,
        currentRevisions: null,
        expectedRevisions: null,
      ),
    );

    expect(find.text('Unavailable'), findsNWidgets(2));
    expect(find.text('None'), findsNothing);
    expect(find.byType(SelectableText), findsNothing);
  });

  testWidgets('renders both empty revision lists', (tester) async {
    await pumpDatabase(
      tester,
      database: createDatabase(
        status: AdminMigrationStatus.unknown,
        currentRevisions: const [],
        expectedRevisions: const [],
      ),
    );

    expect(find.text('None'), findsNWidgets(2));
    expect(find.text('Unavailable'), findsNothing);
    expect(find.byType(SelectableText), findsNothing);
  });

  testWidgets('only makes actual revision identifiers selectable', (
    tester,
  ) async {
    await pumpDatabase(
      tester,
      database: createDatabase(
        status: AdminMigrationStatus.unknown,
        currentRevisions: const ['revision-a'],
        expectedRevisions: null,
      ),
    );

    expect(readRow(tester, 'Current Revisions').selectable, isTrue);

    expect(readRow(tester, 'Expected Revisions').selectable, isFalse);

    expect(find.byType(SelectableText), findsOneWidget);
  });

  testWidgets('always uses stacked layouts for revision identifiers', (
    tester,
  ) async {
    await pumpDatabase(tester, width: 1000);

    expect(readRow(tester, 'Current Revisions').stacked, isTrue);

    expect(readRow(tester, 'Expected Revisions').stacked, isTrue);
  });

  testWidgets('supports long revision identifiers on narrow layouts', (
    tester,
  ) async {
    const revision =
        '0123456789abcdef0123456789abcdef'
        '0123456789abcdef0123456789abcdef';

    await pumpDatabase(
      tester,
      width: 240,
      database: createDatabase(
        currentRevisions: const [revision],
        expectedRevisions: const [revision],
      ),
    );

    final selectableValues = tester
        .widgetList<SelectableText>(find.byType(SelectableText))
        .map((widget) => widget.data);

    expect(selectableValues, everyElement(revision));
    expect(find.byType(SelectableText), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('supports narrow layouts with increased text scale', (
    tester,
  ) async {
    await pumpDatabase(
      tester,
      width: 280,
      textScale: 2,
      database: createDatabase(
        currentRevisions: const ['revision-a', 'revision-b'],
        expectedRevisions: const ['revision-c', 'revision-d'],
      ),
    );

    await tester.ensureVisible(find.text('Expected Revisions'));
    await tester.pumpAndSettle();

    expect(find.byType(SelectableText), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets('renders correctly in $brightness mode', (tester) async {
      await pumpDatabase(tester, brightness: brightness);

      expect(find.text('SQLite'), findsOneWidget);
      expect(find.text('49.26 MiB'), findsOneWidget);
      expect(find.byType(SelectableText), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });
  }
}
