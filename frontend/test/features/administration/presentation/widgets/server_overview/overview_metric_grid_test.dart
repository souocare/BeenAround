import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_metric_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpGrid(
    WidgetTester tester, {
    required double width,
    int count = 4,
    int maxColumns = 4,
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 1000);

    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: OverviewMetricGrid(
                  maxColumns: maxColumns,
                  children: [
                    for (var index = 0; index < count; index++)
                      SizedBox(
                        key: ValueKey('metric-$index'),
                        height: 100,
                        child: Text('Metric $index'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  int firstRowCount(WidgetTester tester, int count) {
    if (count == 0) return 0;

    final first = tester.getTopLeft(find.byKey(const ValueKey('metric-0')));

    var result = 0;

    for (var index = 0; index < count; index++) {
      final position = tester.getTopLeft(find.byKey(ValueKey('metric-$index')));

      if ((position.dy - first.dy).abs() < 0.1) {
        result++;
      }
    }

    return result;
  }

  final breakpoints = <double, int>{
    240: 1,
    319: 1,
    320: 2,
    400: 2,
    599: 2,
    600: 3,
    750: 3,
    899: 3,
    900: 4,
    1100: 4,
  };

  for (final entry in breakpoints.entries) {
    testWidgets('uses ${entry.value} columns at ${entry.key} logical pixels', (
      tester,
    ) async {
      await pumpGrid(tester, width: entry.key);

      expect(firstRowCount(tester, 4), entry.value);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('respects the maximum column count', (tester) async {
    await pumpGrid(tester, width: 1000, maxColumns: 2);

    expect(firstRowCount(tester, 4), 2);
  });

  testWidgets('does not reserve columns for missing cards', (tester) async {
    await pumpGrid(tester, width: 1000, count: 2);

    expect(firstRowCount(tester, 2), 2);

    final first = tester.getSize(find.byKey(const ValueKey('metric-0')));

    expect(first.width, closeTo(494, 0.01));
  });

  testWidgets('single card occupies the available width', (tester) async {
    await pumpGrid(tester, width: 1000, count: 1);

    final card = tester.getSize(find.byKey(const ValueKey('metric-0')));

    expect(card.width, 1000);
  });

  testWidgets('reduces column count for larger text scales', (tester) async {
    await pumpGrid(tester, width: 960, textScale: 2);

    expect(firstRowCount(tester, 4), 2);
  });

  testWidgets('uses one column on narrow large-text layouts', (tester) async {
    await pumpGrid(tester, width: 360, textScale: 2);

    expect(firstRowCount(tester, 4), 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('preserves horizontal and vertical spacing', (tester) async {
    await pumpGrid(tester, width: 400);

    final first = tester.getRect(find.byKey(const ValueKey('metric-0')));

    final second = tester.getRect(find.byKey(const ValueKey('metric-1')));

    final third = tester.getRect(find.byKey(const ValueKey('metric-2')));

    expect(second.left - first.right, closeTo(12, 0.01));
    expect(third.top - first.bottom, closeTo(12, 0.01));
  });

  testWidgets('renders an empty grid safely', (tester) async {
    await pumpGrid(tester, width: 400, count: 0);

    expect(find.byType(Wrap), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
