import 'package:beenaround/features/preferences/presentation/pages/country_count_page.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows Country Count page sections', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: CountryCountPage()));

    expect(find.text('Country Count'), findsOneWidget);

    expect(find.text('COUNTRY COUNTING SYSTEM'), findsOneWidget);

    expect(find.text('CONTINENT ASSIGNMENTS'), findsOneWidget);

    expect(find.text('Country counting system'), findsOneWidget);

    expect(find.text('Continent assignments'), findsOneWidget);
  });

  testWidgets('shows future integration notice', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: CountryCountPage()));

    expect(
      find.textContaining('Their effect on travel statistics and maps'),
      findsOneWidget,
    );
  });

  testWidgets('shows back navigation when pushed', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return Center(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const CountryCountPage(),
                      ),
                    );
                  },
                  child: const Text('Open Country Count'),
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Country Count'));
    await tester.pumpAndSettle();

    expect(find.text('Country Count'), findsOneWidget);

    expect(find.byTooltip('Back'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.text('Open Country Count'), findsOneWidget);
    expect(find.text('Country Count'), findsNothing);
  });
}
