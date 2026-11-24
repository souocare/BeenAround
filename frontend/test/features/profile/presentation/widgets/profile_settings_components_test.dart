import 'package:beenaround/features/profile/presentation/widgets/profile_settings_group.dart';
import 'package:beenaround/features/profile/presentation/widgets/profile_settings_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget buildSubject({required List<Widget> children}) {
    return MaterialApp(
      home: Scaffold(
        body: ProfileSettingsGroup(title: 'Account', children: children),
      ),
    );
  }

  testWidgets('renders group title and children', (tester) async {
    await tester.pumpWidget(
      buildSubject(
        children: const [
          ProfileSettingsTile(
            icon: Icons.person_outline,
            title: 'Personal Information',
          ),
          ProfileSettingsTile(
            icon: Icons.security_outlined,
            title: 'Security & Sessions',
          ),
        ],
      ),
    );

    expect(find.text('ACCOUNT'), findsOneWidget);
    expect(find.text('Personal Information'), findsOneWidget);
    expect(find.text('Security & Sessions'), findsOneWidget);
    expect(find.byType(Divider), findsOneWidget);
  });

  testWidgets('invokes callback for enabled tile', (tester) async {
    var tapped = false;

    await tester.pumpWidget(
      buildSubject(
        children: [
          ProfileSettingsTile(
            icon: Icons.person_outline,
            title: 'Personal Information',
            onTap: () => tapped = true,
          ),
        ],
      ),
    );

    await tester.tap(find.text('Personal Information'));

    expect(tapped, isTrue);
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);
  });

  testWidgets('disabled tile has no navigation indicator', (tester) async {
    await tester.pumpWidget(
      buildSubject(
        children: const [
          ProfileSettingsTile(
            icon: Icons.language_outlined,
            title: 'Language',
            subtitle: 'Coming later',
          ),
        ],
      ),
    );

    expect(find.text('Language'), findsOneWidget);
    expect(find.text('Coming later'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right), findsNothing);
  });

  testWidgets('renders destructive tile', (tester) async {
    await tester.pumpWidget(
      buildSubject(
        children: [
          ProfileSettingsTile(
            icon: Icons.delete_outline,
            title: 'Delete Account',
            isDestructive: true,
            onTap: () {},
          ),
        ],
      ),
    );

    expect(find.text('Delete Account'), findsOneWidget);
  });
}
