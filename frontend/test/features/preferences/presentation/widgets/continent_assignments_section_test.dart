import 'dart:async';

import 'package:beenaround/features/preferences/application/continent_assignments_cubit.dart';
import 'package:beenaround/features/preferences/application/continent_assignments_state.dart';
import 'package:beenaround/features/preferences/domain/continent_assignment.dart';
import 'package:beenaround/features/preferences/domain/continent_assignments_failure.dart';
import 'package:beenaround/features/preferences/presentation/widgets/continent_assignments_section.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

ContinentAssignment makeAssignment({
  String countryCode = 'TR',
  String countryName = 'Türkiye',
  String defaultContinent = 'Asia',
  String effectiveContinent = 'Asia',
}) {
  return ContinentAssignment(
    countryCode: countryCode,
    countryName: countryName,
    defaultContinent: defaultContinent,
    effectiveContinent: effectiveContinent,
    allowedContinents: const ['Asia', 'Europe'],
    isOverridden: effectiveContinent != defaultContinent,
  );
}

class TestContinentAssignmentsCubit extends Cubit<ContinentAssignmentsState>
    implements ContinentAssignmentsCubit {
  TestContinentAssignmentsCubit({ContinentAssignmentsState? initialState})
    : super(
        initialState ??
            ContinentAssignmentsState(
              phase: ContinentAssignmentsPhase.ready,
              assignments: [makeAssignment()],
            ),
      );

  int loadCalls = 0;
  int setCalls = 0;
  int resetCalls = 0;

  String? requestedCountryCode;
  String? requestedContinent;

  Completer<bool>? pendingSave;

  void setState(ContinentAssignmentsState value) {
    emit(value);
  }

  @override
  Future<void> loadAssignments() async {
    loadCalls++;

    emit(
      const ContinentAssignmentsState(phase: ContinentAssignmentsPhase.loading),
    );
  }

  @override
  Future<void> setAssignment({
    required String countryCode,
    required String continent,
  }) async {
    if (state.phase != ContinentAssignmentsPhase.ready || state.isSaving) {
      return;
    }

    final current = state.assignmentFor(countryCode);

    if (current == null || current.effectiveContinent == continent) {
      return;
    }

    setCalls++;
    requestedCountryCode = countryCode;
    requestedContinent = continent;

    await _save(countryCode: countryCode, continent: continent);
  }

  @override
  Future<void> resetAssignment({required String countryCode}) async {
    if (state.phase != ContinentAssignmentsPhase.ready || state.isSaving) {
      return;
    }

    final current = state.assignmentFor(countryCode);

    if (current == null || !current.isOverridden) {
      return;
    }

    resetCalls++;
    requestedCountryCode = countryCode;

    await _save(countryCode: countryCode, continent: current.defaultContinent);
  }

  Future<void> _save({
    required String countryCode,
    required String continent,
  }) async {
    final previousAssignments = state.assignments;

    emit(
      ContinentAssignmentsState(
        phase: ContinentAssignmentsPhase.ready,
        assignments: previousAssignments,
        isSaving: true,
        savingCountryCode: countryCode,
      ),
    );

    final pending = pendingSave;
    final success = pending == null ? true : await pending.future;

    if (isClosed) return;

    if (!success) {
      emit(
        ContinentAssignmentsState(
          phase: ContinentAssignmentsPhase.ready,
          assignments: previousAssignments,
          actionFailure: ContinentAssignmentsFailure.unavailable,
        ),
      );

      return;
    }

    final updatedAssignments = [
      for (final assignment in previousAssignments)
        if (assignment.countryCode == countryCode)
          makeAssignment(
            countryCode: assignment.countryCode,
            countryName: assignment.countryName,
            defaultContinent: assignment.defaultContinent,
            effectiveContinent: continent,
          )
        else
          assignment,
    ];

    emit(
      ContinentAssignmentsState(
        phase: ContinentAssignmentsPhase.ready,
        assignments: List.unmodifiable(updatedAssignments),
      ),
    );
  }

  @override
  void clear() {
    emit(const ContinentAssignmentsState());
  }
}

void main() {
  late TestContinentAssignmentsCubit cubit;

  setUp(() {
    cubit = TestContinentAssignmentsCubit();
  });

  tearDown(() async {
    await cubit.close();
  });

  Future<void> pumpSection(WidgetTester tester) async {
    await tester.pumpWidget(
      BlocProvider<ContinentAssignmentsCubit>.value(
        value: cubit,
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: ContinentAssignmentsSection(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> selectContinent(
    WidgetTester tester, {
    required String countryCode,
    required String continent,
  }) async {
    final dropdown = find.byKey(ValueKey('continent-$countryCode'));

    await Scrollable.ensureVisible(tester.element(dropdown), alignment: 0.5);

    await tester.pumpAndSettle();

    await tester.tap(dropdown);
    await tester.pumpAndSettle();

    await tester.tap(find.text(continent).last);
    await tester.pump();
  }

  testWidgets('shows loading state', (tester) async {
    cubit.setState(
      const ContinentAssignmentsState(phase: ContinentAssignmentsPhase.loading),
    );

    await pumpSection(tester);

    expect(find.text('Loading continent assignments...'), findsOneWidget);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('shows retry after loading failure', (tester) async {
    cubit.setState(
      const ContinentAssignmentsState(
        phase: ContinentAssignmentsPhase.failure,
        failure: ContinentAssignmentsFailure.unavailable,
      ),
    );

    await pumpSection(tester);

    expect(find.text('Unable to load continent assignments.'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();

    expect(cubit.loadCalls, 1);

    expect(cubit.state.phase, ContinentAssignmentsPhase.loading);
  });

  testWidgets('shows confirmed assignments', (tester) async {
    await pumpSection(tester);

    expect(find.text('Türkiye'), findsOneWidget);

    final dropdown = tester.widget<DropdownButton<String>>(
      find.byKey(const ValueKey('continent-TR')),
    );

    expect(dropdown.value, 'Asia');
    expect(dropdown.onChanged, isNotNull);

    expect(find.text('Customized'), findsNothing);
    expect(find.text('Reset'), findsNothing);
  });

  testWidgets('shows only allowed continents', (tester) async {
    await pumpSection(tester);

    final dropdown = tester.widget<DropdownButton<String>>(
      find.byKey(const ValueKey('continent-TR')),
    );

    expect(dropdown.items!.map((item) => item.value).toList(), [
      'Asia',
      'Europe',
    ]);
  });

  testWidgets('selecting another continent requests update', (tester) async {
    await pumpSection(tester);

    await selectContinent(tester, countryCode: 'TR', continent: 'Europe');

    expect(cubit.setCalls, 1);
    expect(cubit.requestedCountryCode, 'TR');
    expect(cubit.requestedContinent, 'Europe');

    expect(cubit.state.assignmentFor('TR')?.effectiveContinent, 'Europe');

    await tester.pump();

    expect(find.text('Customized'), findsOneWidget);
    expect(find.text('Reset'), findsOneWidget);
  });

  testWidgets('keeps confirmed continent while saving', (tester) async {
    cubit.pendingSave = Completer<bool>();

    await pumpSection(tester);

    await selectContinent(tester, countryCode: 'TR', continent: 'Europe');

    expect(cubit.state.isSaving, isTrue);
    expect(cubit.state.savingCountryCode, 'TR');

    final dropdown = tester.widget<DropdownButton<String>>(
      find.byKey(const ValueKey('continent-TR')),
    );

    expect(dropdown.value, 'Asia');
    expect(dropdown.onChanged, isNull);

    expect(cubit.state.assignmentFor('TR')?.effectiveContinent, 'Asia');

    cubit.pendingSave!.complete(true);

    await tester.pump();
    await tester.pump();

    expect(cubit.state.isSaving, isFalse);

    expect(cubit.state.assignmentFor('TR')?.effectiveContinent, 'Europe');
  });

  testWidgets('disables all dropdowns while saving', (tester) async {
    cubit = TestContinentAssignmentsCubit(
      initialState: ContinentAssignmentsState(
        phase: ContinentAssignmentsPhase.ready,
        assignments: [
          makeAssignment(),
          makeAssignment(
            countryCode: 'RU',
            countryName: 'Russia',
            defaultContinent: 'Europe',
            effectiveContinent: 'Europe',
          ),
        ],
      ),
    );

    cubit.pendingSave = Completer<bool>();

    await pumpSection(tester);

    await selectContinent(tester, countryCode: 'TR', continent: 'Europe');

    expect(cubit.state.isSaving, isTrue);

    final turkeyDropdown = tester.widget<DropdownButton<String>>(
      find.byKey(const ValueKey('continent-TR')),
    );

    final russiaDropdown = tester.widget<DropdownButton<String>>(
      find.byKey(const ValueKey('continent-RU')),
    );

    expect(turkeyDropdown.onChanged, isNull);
    expect(russiaDropdown.onChanged, isNull);

    expect(cubit.setCalls, 1);

    cubit.pendingSave!.complete(true);

    await tester.pump();
  });

  testWidgets('shows customized state and resets assignment', (tester) async {
    cubit = TestContinentAssignmentsCubit(
      initialState: ContinentAssignmentsState(
        phase: ContinentAssignmentsPhase.ready,
        assignments: [makeAssignment(effectiveContinent: 'Europe')],
      ),
    );

    await pumpSection(tester);

    expect(find.text('Customized'), findsOneWidget);

    expect(find.byKey(const ValueKey('reset-TR')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reset-TR')));

    await tester.pump();

    expect(cubit.resetCalls, 1);
    expect(cubit.requestedCountryCode, 'TR');

    expect(cubit.state.assignmentFor('TR')?.effectiveContinent, 'Asia');

    expect(cubit.state.assignmentFor('TR')?.isOverridden, isFalse);

    expect(find.text('Customized'), findsNothing);
    expect(find.text('Reset'), findsNothing);
  });

  testWidgets('failed update preserves confirmed assignment', (tester) async {
    cubit.pendingSave = Completer<bool>();

    await pumpSection(tester);

    await selectContinent(tester, countryCode: 'TR', continent: 'Europe');

    cubit.pendingSave!.complete(false);

    await tester.pump();
    await tester.pump();

    expect(cubit.state.assignmentFor('TR')?.effectiveContinent, 'Asia');

    expect(cubit.state.actionFailure, ContinentAssignmentsFailure.unavailable);

    expect(
      find.textContaining('Unable to save the continent assignment.'),
      findsOneWidget,
    );
  });

  testWidgets('failed reset preserves customized assignment', (tester) async {
    cubit = TestContinentAssignmentsCubit(
      initialState: ContinentAssignmentsState(
        phase: ContinentAssignmentsPhase.ready,
        assignments: [makeAssignment(effectiveContinent: 'Europe')],
      ),
    );

    cubit.pendingSave = Completer<bool>();

    await pumpSection(tester);

    await tester.tap(find.byKey(const ValueKey('reset-TR')));
    await tester.pump();

    expect(cubit.state.isSaving, isTrue);

    expect(cubit.state.assignmentFor('TR')?.effectiveContinent, 'Europe');

    cubit.pendingSave!.complete(false);

    await tester.pump();
    await tester.pump();

    expect(cubit.resetCalls, 1);

    expect(cubit.state.assignmentFor('TR')?.effectiveContinent, 'Europe');

    expect(cubit.state.assignmentFor('TR')?.isOverridden, isTrue);

    expect(find.text('Customized'), findsOneWidget);

    expect(
      find.textContaining('Unable to save the continent assignment.'),
      findsOneWidget,
    );
  });

  testWidgets('shows empty state', (tester) async {
    cubit.setState(
      const ContinentAssignmentsState(
        phase: ContinentAssignmentsPhase.ready,
        assignments: [],
      ),
    );

    await pumpSection(tester);

    expect(
      find.text('No configurable continent assignments available.'),
      findsOneWidget,
    );
  });
}
