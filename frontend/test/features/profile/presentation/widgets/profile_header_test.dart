import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/profile/presentation/widgets/profile_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget buildSubject({
    required String username,
    required String? displayName,
    bool isAdmin = false,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: ProfileHeader(
          user: AuthenticatedUser(
            id: 'user-id',
            username: username,
            displayName: displayName,
            isAdmin: isAdmin,
          ),
        ),
      ),
    );
  }

  testWidgets('shows display name and username', (tester) async {
    await tester.pumpWidget(
      buildSubject(username: 'goncalo', displayName: 'Gonçalo Fonseca'),
    );

    expect(find.text('Gonçalo Fonseca'), findsOneWidget);
    expect(find.text('@goncalo'), findsOneWidget);
    expect(find.text('GF'), findsOneWidget);
  });

  testWidgets('falls back to username when display name is empty', (
    tester,
  ) async {
    await tester.pumpWidget(buildSubject(username: 'goncalo', displayName: ''));

    expect(find.text('goncalo'), findsOneWidget);
    expect(find.text('@goncalo'), findsOneWidget);
    expect(find.text('G'), findsOneWidget);
  });

  testWidgets('shows administrator badge only for administrators', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildSubject(
        username: 'admin',
        displayName: 'Administrator',
        isAdmin: true,
      ),
    );

    expect(find.text('ADMINISTRATOR'), findsOneWidget);

    await tester.pumpWidget(
      buildSubject(username: 'user', displayName: 'Regular User'),
    );

    expect(find.text('ADMINISTRATOR'), findsNothing);
  });

  testWidgets('uses first and last words for initials', (tester) async {
    await tester.pumpWidget(
      buildSubject(username: 'maria', displayName: 'Maria Silva Costa'),
    );

    expect(find.text('MC'), findsOneWidget);
  });
  testWidgets('falls back to username when display name is null', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildSubject(username: 'goncalo', displayName: null),
    );

    expect(find.text('goncalo'), findsOneWidget);
    expect(find.text('@goncalo'), findsOneWidget);
    expect(find.text('G'), findsOneWidget);
  });
  testWidgets('falls back to username for whitespace-only display name', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildSubject(username: 'souocare', displayName: '   '),
    );

    expect(find.text('souocare'), findsOneWidget);
    expect(find.text('@souocare'), findsOneWidget);
    expect(find.text('S'), findsOneWidget);
  });
}
