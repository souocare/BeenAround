import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpSection(WidgetTester tester, {String? description}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OverviewSection(
            title: 'System Health',
            description: description,
            child: const Text('Section content'),
          ),
        ),
      ),
    );
  }

  testWidgets('renders section heading and content', (tester) async {
    await pumpSection(tester);

    expect(find.text('SYSTEM HEALTH'), findsOneWidget);
    expect(find.text('Section content'), findsOneWidget);
  });

  testWidgets('renders optional section description', (tester) async {
    await pumpSection(tester, description: 'Current server health indicators.');

    expect(find.text('Current server health indicators.'), findsOneWidget);
  });

  testWidgets('marks the section title as a semantic header', (tester) async {
    await pumpSection(tester);

    final heading = find.ancestor(
      of: find.text('SYSTEM HEALTH'),
      matching: find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.header == true,
      ),
    );

    expect(heading, findsOneWidget);
  });
}
