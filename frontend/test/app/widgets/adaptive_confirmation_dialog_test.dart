import 'package:beenaround/app/widgets/adaptive_confirmation_dialog.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const dialogKey = Key('testConfirmationDialog');
const confirmButtonKey = Key('testConfirmButton');
const cancelButtonKey = Key('testCancelButton');
const openButtonKey = Key('openConfirmation');
const unrelatedPageKey = Key('unrelatedPage');
const unrelatedDialogKey = Key('unrelatedDialog');

Widget buildTestApp(
  TargetPlatform platform, {
  AdaptiveConfirmationController? controller,
  ValueChanged<bool>? onResult,
  GlobalKey<NavigatorState>? navigatorKey,
  bool isDestructive = true,
}) {
  return MaterialApp(
    navigatorKey: navigatorKey,
    theme: ThemeData(platform: platform, useMaterial3: true),
    home: Scaffold(
      body: Builder(
        builder: (context) {
          return Center(
            child: FilledButton(
              key: openButtonKey,
              onPressed: () async {
                final result = await showAdaptiveConfirmationDialog(
                  context,
                  title: 'Remove association?',
                  message: 'The original record will remain available.',
                  confirmLabel: 'Remove',
                  cancelLabel: 'Cancel',
                  isDestructive: isDestructive,
                  dialogKey: dialogKey,
                  confirmButtonKey: confirmButtonKey,
                  cancelButtonKey: cancelButtonKey,
                  controller: controller,
                );

                onResult?.call(result);
              },
              child: const Text('Open confirmation'),
            ),
          );
        },
      ),
    ),
  );
}

void main() {
  final dialog = find.byKey(dialogKey);
  final confirmButton = find.byKey(confirmButtonKey);
  final cancelButton = find.byKey(cancelButtonKey);
  final openButton = find.byKey(openButtonKey);

  Future<void> openConfirmation(WidgetTester tester) async {
    await tester.tap(openButton);
    await tester.pumpAndSettle();

    expect(dialog, findsOneWidget);
  }

  group('Adaptive confirmation - Platform presentation', () {
    for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
      testWidgets('uses CupertinoAlertDialog on ${platform.name}', (
        tester,
      ) async {
        await tester.pumpWidget(buildTestApp(platform));

        await openConfirmation(tester);

        expect(find.byType(CupertinoAlertDialog), findsOneWidget);
        expect(find.byType(AlertDialog), findsNothing);

        expect(confirmButton, findsOneWidget);
        expect(cancelButton, findsOneWidget);
      });
    }

    for (final platform in [
      TargetPlatform.android,
      TargetPlatform.windows,
      TargetPlatform.linux,
      TargetPlatform.fuchsia,
    ]) {
      testWidgets('uses AlertDialog on ${platform.name}', (tester) async {
        await tester.pumpWidget(buildTestApp(platform));

        await openConfirmation(tester);

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.byType(CupertinoAlertDialog), findsNothing);

        expect(confirmButton, findsOneWidget);
        expect(cancelButton, findsOneWidget);
      });
    }

    testWidgets('preserves title, message and action labels', (tester) async {
      await tester.pumpWidget(buildTestApp(TargetPlatform.android));

      await openConfirmation(tester);

      expect(find.text('Remove association?'), findsOneWidget);

      expect(
        find.text('The original record will remain available.'),
        findsOneWidget,
      );

      expect(find.text('Remove'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
    });

    testWidgets('marks destructive Cupertino confirmation correctly', (
      tester,
    ) async {
      await tester.pumpWidget(buildTestApp(TargetPlatform.iOS));

      await openConfirmation(tester);

      expect(
        tester.widget<CupertinoDialogAction>(confirmButton).isDestructiveAction,
        isTrue,
      );

      expect(
        tester.widget<CupertinoDialogAction>(cancelButton).isDestructiveAction,
        isFalse,
      );
    });

    testWidgets('supports non-destructive Cupertino confirmation', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildTestApp(TargetPlatform.iOS, isDestructive: false),
      );

      await openConfirmation(tester);

      expect(
        tester.widget<CupertinoDialogAction>(confirmButton).isDestructiveAction,
        isFalse,
      );
    });

    testWidgets('shows warning icon for destructive Material dialog', (
      tester,
    ) async {
      await tester.pumpWidget(buildTestApp(TargetPlatform.android));

      await openConfirmation(tester);

      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    });

    testWidgets('omits warning icon for non-destructive Material dialog', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildTestApp(TargetPlatform.android, isDestructive: false),
      );

      await openConfirmation(tester);

      expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
    });
  });

  group('Adaptive confirmation - Results', () {
    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      testWidgets('confirmation returns true on ${platform.name}', (
        tester,
      ) async {
        final results = <bool>[];

        await tester.pumpWidget(buildTestApp(platform, onResult: results.add));

        await openConfirmation(tester);

        expect(results, isEmpty);

        await tester.tap(confirmButton);
        await tester.pumpAndSettle();

        expect(results, [true]);
        expect(dialog, findsNothing);
        expect(openButton, findsOneWidget);
      });

      testWidgets('cancellation returns false on ${platform.name}', (
        tester,
      ) async {
        final results = <bool>[];

        await tester.pumpWidget(buildTestApp(platform, onResult: results.add));

        await openConfirmation(tester);

        await tester.tap(cancelButton);
        await tester.pumpAndSettle();

        expect(results, [false]);
        expect(dialog, findsNothing);
      });

      testWidgets('system back returns false on ${platform.name}', (
        tester,
      ) async {
        final results = <bool>[];

        await tester.pumpWidget(buildTestApp(platform, onResult: results.add));

        await openConfirmation(tester);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(results, [false]);
        expect(dialog, findsNothing);
      });

      testWidgets('barrier dismissal returns false on ${platform.name}', (
        tester,
      ) async {
        final results = <bool>[];

        await tester.pumpWidget(buildTestApp(platform, onResult: results.add));

        await openConfirmation(tester);

        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        expect(results, [false]);
        expect(dialog, findsNothing);
      });
    }
  });

  group('Adaptive confirmation - Controller lifecycle', () {
    test('new controller does not own a dialog', () {
      final controller = AdaptiveConfirmationController();

      expect(controller.isOpen, isFalse);
    });

    test('dismissing unused controller is safe', () {
      final controller = AdaptiveConfirmationController();

      expect(controller.dismiss, returnsNormally);
      expect(controller.dismiss, returnsNormally);
      expect(controller.isOpen, isFalse);
    });

    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      testWidgets('tracks active confirmation on ${platform.name}', (
        tester,
      ) async {
        final controller = AdaptiveConfirmationController();

        await tester.pumpWidget(buildTestApp(platform, controller: controller));

        expect(controller.isOpen, isFalse);

        await openConfirmation(tester);

        expect(controller.isOpen, isTrue);

        await tester.tap(confirmButton);
        await tester.pumpAndSettle();

        expect(controller.isOpen, isFalse);
      });

      testWidgets('dismisses confirmation on ${platform.name}', (tester) async {
        final controller = AdaptiveConfirmationController();
        final results = <bool>[];

        await tester.pumpWidget(
          buildTestApp(platform, controller: controller, onResult: results.add),
        );

        await openConfirmation(tester);

        controller.dismiss();

        await tester.pumpAndSettle();

        expect(controller.isOpen, isFalse);
        expect(dialog, findsNothing);
        expect(openButton, findsOneWidget);
        expect(results, [false]);
      });

      testWidgets('repeated dismissal is safe on ${platform.name}', (
        tester,
      ) async {
        final controller = AdaptiveConfirmationController();
        final results = <bool>[];

        await tester.pumpWidget(
          buildTestApp(platform, controller: controller, onResult: results.add),
        );

        await openConfirmation(tester);

        controller.dismiss();
        controller.dismiss();
        controller.dismiss();

        await tester.pumpAndSettle();

        expect(results, [false]);
        expect(controller.isOpen, isFalse);
        expect(openButton, findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets(
        'can reuse controller after cancellation on ${platform.name}',
        (tester) async {
          final controller = AdaptiveConfirmationController();
          final results = <bool>[];

          await tester.pumpWidget(
            buildTestApp(
              platform,
              controller: controller,
              onResult: results.add,
            ),
          );

          await openConfirmation(tester);

          await tester.tap(cancelButton);
          await tester.pumpAndSettle();

          expect(controller.isOpen, isFalse);

          await openConfirmation(tester);

          expect(controller.isOpen, isTrue);

          await tester.tap(confirmButton);
          await tester.pumpAndSettle();

          expect(results, [false, true]);
          expect(controller.isOpen, isFalse);
        },
      );

      testWidgets('can reuse controller after dismissal on ${platform.name}', (
        tester,
      ) async {
        final controller = AdaptiveConfirmationController();
        final results = <bool>[];

        await tester.pumpWidget(
          buildTestApp(platform, controller: controller, onResult: results.add),
        );

        await openConfirmation(tester);

        controller.dismiss();
        await tester.pumpAndSettle();

        await openConfirmation(tester);

        expect(controller.isOpen, isTrue);

        await tester.tap(confirmButton);
        await tester.pumpAndSettle();

        expect(results, [false, true]);
        expect(controller.isOpen, isFalse);
      });
    }

    testWidgets('releases ownership after system back', (tester) async {
      final controller = AdaptiveConfirmationController();

      await tester.pumpWidget(
        buildTestApp(TargetPlatform.android, controller: controller),
      );

      await openConfirmation(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(controller.isOpen, isFalse);

      await openConfirmation(tester);

      expect(controller.isOpen, isTrue);
    });

    testWidgets('releases ownership after barrier dismissal', (tester) async {
      final controller = AdaptiveConfirmationController();

      await tester.pumpWidget(
        buildTestApp(TargetPlatform.android, controller: controller),
      );

      await openConfirmation(tester);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(controller.isOpen, isFalse);

      await openConfirmation(tester);

      expect(controller.isOpen, isTrue);
    });
  });

  group('Adaptive confirmation - Route ownership', () {
    testWidgets('dismissal preserves an unrelated page above the dialog', (
      tester,
    ) async {
      final controller = AdaptiveConfirmationController();
      final navigatorKey = GlobalKey<NavigatorState>();
      final results = <bool>[];

      await tester.pumpWidget(
        buildTestApp(
          TargetPlatform.android,
          controller: controller,
          navigatorKey: navigatorKey,
          onResult: results.add,
        ),
      );

      await openConfirmation(tester);

      navigatorKey.currentState!.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(
            key: unrelatedPageKey,
            body: Text('Unrelated page'),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.byKey(unrelatedPageKey), findsOneWidget);

      controller.dismiss();

      await tester.pumpAndSettle();

      expect(find.byKey(unrelatedPageKey), findsOneWidget);
      expect(controller.isOpen, isFalse);
      expect(results, [false]);

      navigatorKey.currentState!.pop();

      await tester.pumpAndSettle();

      expect(dialog, findsNothing);
      expect(openButton, findsOneWidget);
    });

    testWidgets('dismissal preserves an unrelated dialog above it', (
      tester,
    ) async {
      final controller = AdaptiveConfirmationController();
      final navigatorKey = GlobalKey<NavigatorState>();
      final results = <bool>[];

      await tester.pumpWidget(
        buildTestApp(
          TargetPlatform.android,
          controller: controller,
          navigatorKey: navigatorKey,
          onResult: results.add,
        ),
      );

      await openConfirmation(tester);

      showDialog<void>(
        context: tester.element(dialog),
        builder: (_) => const AlertDialog(
          key: unrelatedDialogKey,
          title: Text('Unrelated confirmation'),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.byKey(unrelatedDialogKey), findsOneWidget);

      controller.dismiss();

      await tester.pumpAndSettle();

      expect(find.byKey(unrelatedDialogKey), findsOneWidget);
      expect(dialog, findsNothing);
      expect(results, [false]);

      navigatorKey.currentState!.pop();

      await tester.pumpAndSettle();

      expect(openButton, findsOneWidget);
    });

    testWidgets('dismissal after confirmation preserves current page', (
      tester,
    ) async {
      final controller = AdaptiveConfirmationController();
      final navigatorKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        buildTestApp(
          TargetPlatform.android,
          controller: controller,
          navigatorKey: navigatorKey,
        ),
      );

      await openConfirmation(tester);

      await tester.tap(confirmButton);
      await tester.pumpAndSettle();

      navigatorKey.currentState!.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(key: unrelatedPageKey),
        ),
      );

      await tester.pumpAndSettle();

      controller.dismiss();

      await tester.pumpAndSettle();

      expect(find.byKey(unrelatedPageKey), findsOneWidget);
      expect(controller.isOpen, isFalse);
    });

    testWidgets('rejects concurrent ownership of two dialogs', (tester) async {
      final controller = AdaptiveConfirmationController();
      final results = <bool>[];

      await tester.pumpWidget(
        buildTestApp(
          TargetPlatform.android,
          controller: controller,
          onResult: results.add,
        ),
      );

      await openConfirmation(tester);

      await expectLater(
        showAdaptiveConfirmationDialog(
          tester.element(dialog),
          title: 'Second confirmation',
          message: 'Another operation.',
          confirmLabel: 'Confirm',
          cancelLabel: 'Cancel',
          controller: controller,
        ),
        throwsStateError,
      );

      expect(controller.isOpen, isTrue);
      expect(dialog, findsOneWidget);
      expect(find.text('Second confirmation'), findsNothing);

      controller.dismiss();
      await tester.pumpAndSettle();

      expect(results, [false]);
      expect(controller.isOpen, isFalse);
    });
  });

  group('Adaptive confirmation - Stale callbacks', () {
    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      for (final confirm in [false, true]) {
        final action = confirm ? 'confirm' : 'cancel';

        testWidgets('stale $action callback is ignored on ${platform.name}', (
          tester,
        ) async {
          final controller = AdaptiveConfirmationController();
          final navigatorKey = GlobalKey<NavigatorState>();
          final results = <bool>[];

          await tester.pumpWidget(
            buildTestApp(
              platform,
              controller: controller,
              navigatorKey: navigatorKey,
              onResult: results.add,
            ),
          );

          await openConfirmation(tester);

          final finder = confirm ? confirmButton : cancelButton;

          final VoidCallback callback;

          if (platform == TargetPlatform.iOS) {
            callback = tester.widget<CupertinoDialogAction>(finder).onPressed!;
          } else if (confirm) {
            callback = tester.widget<FilledButton>(finder).onPressed!;
          } else {
            callback = tester.widget<TextButton>(finder).onPressed!;
          }

          controller.dismiss();

          await tester.pumpAndSettle();

          navigatorKey.currentState!.push<void>(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(key: unrelatedPageKey),
            ),
          );

          await tester.pumpAndSettle();

          callback();
          callback();

          await tester.pumpAndSettle();

          expect(find.byKey(unrelatedPageKey), findsOneWidget);
          expect(results, [false]);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('old callback cannot confirm a newer dialog', (tester) async {
      final controller = AdaptiveConfirmationController();
      final results = <bool>[];

      await tester.pumpWidget(
        buildTestApp(
          TargetPlatform.android,
          controller: controller,
          onResult: results.add,
        ),
      );

      await openConfirmation(tester);

      final staleCallback = tester
          .widget<FilledButton>(confirmButton)
          .onPressed!;

      controller.dismiss();

      await tester.pumpAndSettle();

      await openConfirmation(tester);

      staleCallback();

      await tester.pumpAndSettle();

      expect(dialog, findsOneWidget);
      expect(controller.isOpen, isTrue);
      expect(results, [false]);

      await tester.tap(confirmButton);
      await tester.pumpAndSettle();

      expect(results, [false, true]);
    });

    testWidgets('callback cannot dismiss another route above its dialog', (
      tester,
    ) async {
      final controller = AdaptiveConfirmationController();
      final navigatorKey = GlobalKey<NavigatorState>();
      final results = <bool>[];

      await tester.pumpWidget(
        buildTestApp(
          TargetPlatform.android,
          controller: controller,
          navigatorKey: navigatorKey,
          onResult: results.add,
        ),
      );

      await openConfirmation(tester);

      final callback = tester.widget<FilledButton>(confirmButton).onPressed!;

      navigatorKey.currentState!.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(key: unrelatedPageKey),
        ),
      );

      await tester.pumpAndSettle();

      callback();

      await tester.pumpAndSettle();

      expect(find.byKey(unrelatedPageKey), findsOneWidget);
      expect(results, isEmpty);
      expect(controller.isOpen, isTrue);

      navigatorKey.currentState!.pop();

      await tester.pumpAndSettle();

      expect(dialog, findsOneWidget);

      await tester.tap(confirmButton);
      await tester.pumpAndSettle();

      expect(results, [true]);
    });
  });
}
